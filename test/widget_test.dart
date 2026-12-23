import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ridge/main.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/app/ridge_links.dart';
import 'package:ridge/data/live/live_data.dart';
import 'package:ridge/data/live/live_storage.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/features/today/today_header.dart';
import 'package:ridge/features/today/today_page.dart';
import 'package:ridge/features/hub/hub_page.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/features/schedule/schedule_week_strip.dart';
import 'package:ridge/features/shuttles/shuttles_page.dart';
import 'package:ridge/features/student/student_login_page.dart';
import 'package:ridge/ui/campus_landscape.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_navigation.dart';
import 'package:ridge/theme/ridge_theme.dart';

import 'gallery/mail_web_view_fake.dart';
import 'support/campus_snapshots.dart';

class _ShellTestStore extends CampusStore {
  _ShellTestStore(super.preferences, {StudentPortal? portal})
    : super(
        client: MockClient((_) async => http.Response('', 503)),
        portal:
            portal ??
            StudentPortal(
              client: MockClient((_) async => http.Response('', 503)),
              cookieReader: () async => '',
            ),
        live: LiveData(
          client: MockClient((_) async => http.Response('', 503)),
          storage: LiveStorage.memory(),
        ),
      );

  @override
  Future<void> refreshShuttleCatalogue() async {}
}

Future<CampusStore> start(
  WidgetTester tester,
  Size size, {
  bool welcomed = true,
  double scale = 1,
  bool signedIn = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({'ridgeWelcomed': welcomed});
  FlutterSecureStorage.setMockInitialValues({});
  final store = _ShellTestStore(await SharedPreferences.getInstance());
  await tester.runAsync(store.load);
  if (signedIn) store.studentPortal.authenticated = true;
  await tester.pumpWidget(RidgeApp(store: store));
  await tester.pumpAndSettle();
  return store;
}

/// The store loads in real time, so whoever waits for something it began there
/// goes on in real time too.
Future<void> realTime(WidgetTester tester) => tester.runAsync(
  () => Future<void>.delayed(const Duration(milliseconds: 5)),
);

Future<void> snapshot(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('RIDGE_SCREENSHOTS')) return;

  await tester.runAsync(() async {
    final boundary = tester.firstRenderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary),
    );
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('/tmp/ridge-$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

class _PendingBriefing extends CampusBriefing {
  _PendingBriefing(super.portal);

  final pending = Completer<void>();
  int refreshes = 0;

  @override
  Future<void> refresh() {
    refreshes++;
    return pending.future;
  }
}

void main() {
  useCampusSnapshots();
  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => '/tmp/ridge-widget-map-cache',
        );
    if (!const bool.fromEnvironment('RIDGE_SCREENSHOTS')) return;
    for (final style in ['Regular', 'Fill', 'Duotone']) {
      final loader = FontLoader('packages/phosphor_icons/Phosphor$style')
        ..addFont(
          rootBundle.load(
            'packages/phosphor_icons/lib/fonts/${style == 'Regular' ? 'Phosphor' : 'Phosphor-$style'}.ttf',
          ),
        );
      await loader.load();
    }
    for (final font in ['HankenGrotesk', 'Literata']) {
      final loader = FontLoader(font)
        ..addFont(rootBundle.load('assets/fonts/$font.ttf'));
      await loader.load();
    }
  });

  testWidgets('Returning users can open Today during session restore', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'ridgeWelcomed': true});
    FlutterSecureStorage.setMockInitialValues({});
    final cookies = Completer<String>();
    final cookiePaths = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const session = MethodChannel('ridge/session');
    messenger.setMockMethodCallHandler(session, (call) async {
      if (call.method == 'portalCookies') {
        final path = (call.arguments as Map)['path'] as String;
        cookiePaths.add(path);
        if (path == '/campusm/sso/state') return cookies.future;
        return '';
      }
      return null;
    });
    addTearDown(() {
      if (!cookies.isCompleted) cookies.complete('');
      messenger.setMockMethodCallHandler(session, null);
    });

    final store = await tester.runAsync(() async {
      await tester.pumpWidget(const CampusBootstrap());
      final builder = tester.widget<FutureBuilder<CampusStore>>(
        find.byType(FutureBuilder<CampusStore>),
      );
      return builder.future!.timeout(const Duration(seconds: 5));
    });
    expect(store, isNotNull);
    await tester.pump();
    expect(find.byType(TodayPage), findsOneWidget);
    await realTime(tester);
    expect(cookiePaths, ['/campusm/sso/state']);
    expect(cookies.isCompleted, isFalse);

    cookies.complete('');
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    store!.dispose();
    await tester.pumpAndSettle();
  });

  testWidgets('An unanswered session is asked for again, only in front', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'ridgeWelcomed': true});
    FlutterSecureStorage.setMockInitialValues({
      'uct.account.v1': '{"id":"1234567","first":"Test"}',
    });
    var asked = 0;
    Future<void> answer() async {
      await tester.pump();
      await realTime(tester);
      await tester.pumpAndSettle();
    }

    final store = _ShellTestStore(
      await SharedPreferences.getInstance(),
      portal: StudentPortal(
        client: MockClient((request) async {
          if (request.url.path == '/campusm/sso/state') asked++;
          return http.Response('', 503);
        }),
        cookieReader: () async => 'session=test',
      ),
    );
    await tester.runAsync(store.load);
    expect(store.studentPortal.session, StudentSession.unconfirmed);
    await tester.pumpWidget(RidgeApp(store: store));
    await answer();
    expect(find.text('Couldn’t load your classes'), findsOneWidget);
    expect(find.text('Sign in with UCT'), findsNothing);

    final first = asked;
    expect(first, greaterThan(0));
    await tester.pump(const Duration(seconds: 15));
    await answer();
    expect(asked, first + 1);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(const Duration(minutes: 5));
    await realTime(tester);
    expect(asked, first + 1, reason: 'nobody is looking');

    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await answer();
    expect(asked, first + 2, reason: 'at once when Ridge is opened again');

    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });

  testWidgets('A locked student gets back in through UCT', (tester) async {
    FakeMailWebView.install();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const session = MethodChannel('ridge/session');
    messenger.setMockMethodCallHandler(
      session,
      (call) async => call.method == 'portalCookies' ? '' : null,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(session, null));
    final store = await start(tester, const Size(390, 844), signedIn: true);
    await store.preferences.setBool('biometricUnlock', true);
    store.security.lock();
    await tester.pump();
    expect(find.byType(TodayPage), findsNothing);

    await tester.tap(find.text('Sign in with UCT instead'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(tester.takeException(), isNull);
    expect(store.studentPortal.session, StudentSession.visitor);
    expect(store.security.enabled, isFalse);
    expect(find.byType(StudentLoginPage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('Welcome opens visitor mode and stays dismissed', (tester) async {
    final store = await start(tester, const Size(390, 844), welcomed: false);
    expect(find.text('Look around without signing in'), findsOneWidget);
    await snapshot(tester, 'welcome');
    await tester.tap(find.text('Look around without signing in'));
    await tester.pumpAndSettle();
    expect(store.welcomed, isTrue);
    expect(find.byType(RidgeDock), findsOneWidget);
    expect(find.text('See your next class here'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
  testWidgets(
    'Phone route selection and saving work with the local route catalogue',
    (tester) async {
      final store = await start(tester, const Size(390, 844));
      await snapshot(tester, 'today');
      await tester.tap(find.text('Hub').last);
      await tester.pumpAndSettle();
      await snapshot(tester, 'hub');
      // Jammie lives on Today and Campus. Coming back also shows that the tab
      // it opens from is still there.
      await tester.tap(find.text('Home').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Jammie').first);
      await tester.pumpAndSettle();
      final search = find.bySemanticsLabel('Search routes and stops');
      await tester.scrollUntilVisible(
        search,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(search);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Claremont');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Claremont').last);
      await tester.pumpAndSettle();
      expect(find.byType(TimetablePage), findsOneWidget);
      await tester.tap(find.byTooltip('Save').first);
      await tester.pumpAndSettle();
      expect(store.isFavorite('route:0'), isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      store.dispose();
    },
  );
  testWidgets(
    'The real kept-alive Hub reveals content on first entry and return',
    (tester) async {
      final store = await start(tester, const Size(390, 844));
      await tester.pump(const Duration(seconds: 3));
      double shown() => tester
          .widget<Opacity>(
            find
                .ancestor(
                  of: find.text('How do I'),
                  matching: find.byType(Opacity),
                )
                .first,
          )
          .opacity;
      await tester.tap(find.text('Hub').last);
      await tester.pump();
      expect(shown(), 0);
      await tester.pump(const Duration(milliseconds: 150));
      expect(shown(), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(shown(), 1);
      await tester.tap(find.text('Home').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hub').last);
      await tester.pump();
      expect(shown(), 0);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      store.dispose();
    },
  );
  testWidgets('Campus overview, directory and global search work', (
    tester,
  ) async {
    final store = await start(tester, const Size(390, 844));
    await tester.tap(find.text('Campus').last);
    await tester.pumpAndSettle();
    await snapshot(tester, 'campus');
    expect(find.text('Where do you need to go?'), findsOneWidget);
    await tester.tap(find.byType(TextField).last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Menzies');
    await tester.pumpAndSettle();
    expect(find.textContaining('Menzies Building'), findsWidgets);
    await tester.enterText(
      find.byType(TextField).last,
      'no-such-campus-building',
    );
    await tester.pumpAndSettle();
    expect(find.text('No place called that'), findsOneWidget);
    await tester.tap(find.byTooltip('Leave search'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Home').last);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Search').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Claremont');
    await tester.pumpAndSettle();
    expect(find.text('Jammie routes'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
  testWidgets('The shell dock shrinks while reading and expands on tap', (
    tester,
  ) async {
    final store = await start(tester, const Size(390, 844));
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).compact, isTrue);
    await snapshot(tester, 'today-collapsed');
    await tester.tap(find.bySemanticsLabel('Show menu, Home selected'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hub').last);
    await tester.pumpAndSettle();
    expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).compact, isFalse);
    expect(find.text('How do I'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
  testWidgets('Today keeps its cards at full brightness during refresh', (
    tester,
  ) async {
    final store = await start(tester, const Size(390, 844));
    final briefing = _PendingBriefing(store.studentPortal);
    final controller = ScrollController();
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(
          body: TodayPage(
            store: store,
            briefing: briefing,
            scrollController: controller,
            onNavigate: (_) {},
            onProfile: () {},
            onSafety: () {},
            onSignIn: () {},
            onShuttle: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Whatever the hour is: at night it greets with "Still up".
    final greeting = find.textContaining(RegExp(r'^(Good .*|Still up)\.$'));
    final greetingContent = tester.widget<Text>(greeting);
    final gesture = await tester.startGesture(const Offset(195, 400));
    await gesture.moveBy(const Offset(0, 20));
    await tester.pump();
    await gesture.moveBy(const Offset(0, 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Release to refresh'), findsOneWidget);
    expect(tester.widget<Text>(greeting), same(greetingContent));
    expect(briefing.refreshes, 0);
    final landscape = find.byType(CampusLandscape);
    final sky = find
        .descendant(of: landscape, matching: find.byType(RepaintBoundary))
        .first;
    expect(controller.offset, lessThan(-90));
    expect(tester.getTopLeft(sky).dy, closeTo(0, .1));
    expect(
      tester.getBottomLeft(sky).dy,
      closeTo(tester.getBottomLeft(landscape).dy, .1),
    );
    await snapshot(tester, 'today-pull-stretch');
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Refreshing'), findsOneWidget);
    expect(find.byType(RidgeLoader), findsOneWidget);
    final indicator = find.byKey(const ValueKey('ridge-refresh-indicator'));
    expect(
      tester.getRect(indicator).bottom,
      lessThan(tester.getRect(find.text('See your next class here')).top),
    );
    final content = find.byKey(const ValueKey('refresh-page-content'));
    expect(tester.widget(content), isA<KeyedSubtree>());
    for (final label in ['Your pins', 'Find a place', 'UCT services']) {
      expect(
        find.ancestor(of: find.text(label), matching: content),
        findsOneWidget,
      );
    }
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Refreshing'), findsOneWidget);
    await snapshot(tester, 'today-refreshing');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 300));
    await tester.pump();
    expect(briefing.refreshes, 1);
    briefing.pending.complete();
    await tester.pumpAndSettle();
    expect(find.byType(RidgeLoader), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    briefing.dispose();
    store.dispose();
  });
  testWidgets('Profile shares Ridge through the native share sheet', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('ridge/session');
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await start(tester, const Size(390, 844));
    await tester.tap(find.bySemanticsLabel('You').first);
    await tester.pumpAndSettle();
    final share = find.text('Share Ridge');
    await tester.scrollUntilVisible(
      share,
      220,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(share.hitTestable());
    await tester.pumpAndSettle();

    final call = calls.singleWhere((call) => call.method == 'shareRidge');
    expect(call.arguments, startsWith('Ridge'));
    expect(call.arguments, contains('https://github.com/Calosis/ridge'));
  });

  testWidgets('Schedule, appearance persistence and motion preferences', (
    tester,
  ) async {
    final store = await start(tester, const Size(390, 844));
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    await store.toggleFavorite('route:0');
    await tester.pump();
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)), same(app));
    await tester.tap(find.text('Schedule').last);
    await tester.pumpAndSettle();
    // A visitor has a week of their own, with the offer to sign in above it.
    final offer = find.text('Your classes and exams');
    expect(offer, findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ScheduleWeekStrip),
        matching: find.text('Mon'),
      ),
      findsWidgets,
    );
    expect(
      tester.getTopLeft(find.text('Nothing planned').last).dy,
      greaterThan(tester.getBottomLeft(offer).dy),
    );
    FakeMailWebView.install();
    final signIn = find.descendant(
      of: find.byType(SchedulePage),
      matching: find.text('Sign in with UCT'),
    );
    await tester.tap(signIn);
    await tester.pumpAndSettle();
    expect(find.byType(StudentLoginPage), findsOneWidget);
    Navigator.of(tester.element(find.byType(StudentLoginPage))).pop();
    await tester.pumpAndSettle();
    expect(signIn, findsOneWidget);
    await snapshot(tester, 'schedule');
    await tester.tap(find.text('Home').last);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('You').first);
    await tester.pumpAndSettle();
    await snapshot(tester, 'profile');
    await tester.ensureVisible(find.text('Night'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Night'));
    await tester.pumpAndSettle();
    expect(store.themeMode, ThemeMode.dark);
    expect(
      Theme.of(tester.element(find.text('Appearance')))
          .extension<RidgeColors>()!
          .canvas,
      RidgeColors.night.canvas,
    );
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(store.campusLight, isFalse);
    expect(find.text('UCT MOBILE · MADE FOR YOUR DAY'), findsNothing);
    final profileScroll = find.byType(CustomScrollView).last;
    await tester.fling(profileScroll, const Offset(0, -350), 2500);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.fling(profileScroll, const Offset(0, 190), 2000);
    await tester.pumpAndSettle();
    final scrollable = tester.state<ScrollableState>(
      find
          .descendant(of: profileScroll, matching: find.byType(Scrollable))
          .first,
    );
    scrollable.position.jumpTo(128);
    await tester.pump();
    // The large title has folded into the bar, level with the back button.
    expect(
      tester.getCenter(find.text('You').last).dy,
      closeTo(tester.getCenter(find.bySemanticsLabel('Back').last).dy, 2),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
  testWidgets('Phone, landscape and tablet layouts support large text', (
    tester,
  ) async {
    for (final size in [
      const Size(320, 568),
      const Size(844, 390),
      const Size(1280, 800),
    ]) {
      final store = await start(tester, size);
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(1.5),
              disableAnimations: true,
            ),
            child: CampusShell(store: store),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final tab in ['Schedule', 'Campus', 'Hub', 'Home']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$tab at $size');
      }
      // The small title over the scrolled page has the name of its tab.
      tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byKey(const PageStorageKey('today')),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position
          .jumpTo(400);
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(TodayHeader),
          matching: find.text('Home'),
        ),
        findsOneWidget,
      );
      expect(find.text('Today'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      store.dispose();
    }
  });

  testWidgets('Tab, scroll position and open pages survive a turned screen', (
    tester,
  ) async {
    const upright = Size(390, 844), side = Size(844, 390);
    final store = await start(tester, upright);
    int selected() => tester.widget<RidgeDock>(find.byType(RidgeDock)).index;
    final hubScroll = find
        .descendant(of: find.byType(HubPage), matching: find.byType(Scrollable))
        .first;
    double offset() => tester.state<ScrollableState>(hubScroll).position.pixels;
    Future<void> turn(Size size) async {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size');
    }

    await tester.tap(find.text('Hub').last);
    await tester.pumpAndSettle();
    tester.state<ScrollableState>(hubScroll).position.jumpTo(120);
    await tester.pumpAndSettle();
    await turn(side);
    expect(selected(), 3);
    expect(offset(), 120);
    // The dock stays in the middle of the screen.
    final dock = find.byType(RidgeDockLayout);
    expect(tester.getSize(dock).width, side.width);

    // A page opened while turned is still open when turned back.
    await tester.tap(find.bySemanticsLabel('Search').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Menzies');
    await tester.pumpAndSettle();
    await turn(upright);
    expect(
      tester
          .widget<EditableText>(find.byType(EditableText).last)
          .controller
          .text,
      'Menzies',
    );
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
  testWidgets('Dragging the week strip turns the week and not the tab', (
    tester,
  ) async {
    final store = await start(tester, const Size(390, 844), signedIn: true);
    await tester.tap(find.text('Schedule').last);
    await tester.pumpAndSettle();
    final strip = find.byType(ScheduleWeekStrip);
    expect(strip, findsOneWidget);
    final x = tester.getTopLeft(find.byType(SchedulePage)).dx;
    final gesture = await tester.startGesture(tester.getCenter(strip));
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump();
      expect(tester.getTopLeft(find.byType(SchedulePage)).dx, x);
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).index, 1);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
  testWidgets('Links from widgets and notifications open their place', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      RidgeLinks.channel,
      (call) async =>
          call.method == 'initialLink' ? 'ridge://open/schedule' : null,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(RidgeLinks.channel, null),
    );
    final store = await start(tester, const Size(390, 844), signedIn: true);
    int selected() => tester.widget<RidgeDock>(find.byType(RidgeDock)).index;
    Future<void> tap(String link) async {
      await messenger.handlePlatformMessage(
        RidgeLinks.channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('openLink', link),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
    }

    // The link that started the app.
    expect(selected(), 1);
    await tap('ridge://open/jammie');
    await tap('ridge://open/jammie?id=UC%20SOUTH');
    expect(
      find.byType(ShuttlesPage, skipOffstage: false),
      findsOneWidget,
      reason: 'a second tap does not stack a second page',
    );
    // A tab closes what was open above it.
    await tap('ridge://open/hub');
    expect(find.byType(ShuttlesPage), findsNothing);
    expect(selected(), 3);
    await tap('ridge://open/schedule?date=2027-03-10');
    expect(selected(), 1);
    expect(find.bySemanticsLabel(RegExp('March 2027')), findsWidgets);
    await tap('ridge://open/hub');
    await tap('https://open/today');
    await tap('ridge://open/somewhere');
    expect(selected(), 3);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
  testWidgets('A tapped tab turns in from its side of the dock', (
    tester,
  ) async {
    final store = await start(tester, const Size(390, 844));
    final today = find.byType(TodayPage, skipOffstage: false);
    final schedule = find.byType(SchedulePage, skipOffstage: false);
    double x(Finder page) => tester.getTopLeft(page).dx;

    await tester.tap(find.text('Schedule').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    // Schedule sits to the right of Today, so it arrives from the right while
    // Today is still there underneath it.
    expect(x(schedule), inExclusiveRange(0, 28));
    expect(x(today), inExclusiveRange(-14, 0));
    expect(find.byType(TodayPage), findsOneWidget);

    // The dock and the new page take taps before the turn has finished.
    await tester.tap(find.text('Home').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).index, 0);
    expect(x(today), inExclusiveRange(-28, 0));
    await tester.pumpAndSettle();
    expect(x(today), 0);
    expect(find.byType(SchedulePage), findsNothing);

    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
  testWidgets('horizontal swipes move through the dock in both directions', (
    tester,
  ) async {
    final store = await start(tester, const Size(390, 844));
    final dock = find.byType(RidgeDock);
    int selected() => tester.widget<RidgeDock>(dock).index;
    Future<void> swipe(Offset start, double dx) async {
      await tester.dragFrom(start, Offset(dx, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 350));
    }

    expect(selected(), 0);
    final today = find.byType(TodayPage);
    final schedule = find.byType(SchedulePage);
    final restingX = tester.getTopLeft(today).dx;
    final indicator = find.descendant(
      of: dock,
      matching: find.byType(AnimatedPositioned),
    );
    // Its left edge stops at the end of the dock. The right one always follows,
    // as far as the next tab is wide.
    final indicatorStart = tester.getTopRight(indicator).dx;
    final step = tester
        .getSize(
          find.ancestor(
            of: find.descendant(of: dock, matching: find.text('Schedule')),
            matching: find.byType(RidgePress),
          ),
        )
        .width;
    final cancelled = await tester.startGesture(const Offset(320, 420));
    await cancelled.moveBy(const Offset(-45, 0));
    await tester.pump();
    expect(tester.getTopLeft(today).dx, lessThan(restingX));
    expect(
      tester.getTopRight(indicator).dx,
      closeTo(indicatorStart + step * 45 / 390, 1),
    );
    await cancelled.cancel();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(today).dx, restingX);
    expect(tester.getTopRight(indicator).dx, closeTo(indicatorStart, 1));
    expect(selected(), 0);
    final gesture = await tester.startGesture(const Offset(320, 420));
    await gesture.moveBy(const Offset(-130, 0));
    await tester.pump();
    expect(tester.getTopLeft(today).dx, lessThan(restingX));
    expect(tester.getTopLeft(schedule).dx, inExclusiveRange(0, 390));
    expect(selected(), 0);
    final previewX = tester.getTopLeft(schedule).dx;
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump();
    expect(tester.getTopLeft(schedule).dx, closeTo(previewX - 40, 1));
    expect(
      tester.getTopRight(indicator).dx,
      closeTo(indicatorStart + step * 170 / 390, 1),
    );
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(selected(), 1);
    expect(tester.getTopLeft(schedule).dx, closeTo(restingX, 1));
    expect(tester.getTopRight(indicator).dx, closeTo(indicatorStart + step, 1));
    await swipe(const Offset(70, 420), 240);
    expect(selected(), 0);
    await swipe(const Offset(70, 420), 240);
    expect(selected(), 0);
    await swipe(const Offset(320, 420), -240);
    await swipe(const Offset(320, 420), -240);
    expect(selected(), 4);
    await swipe(tester.getCenter(find.text('Campus').last), -180);
    expect(selected(), 3);
    await swipe(tester.getCenter(find.text('Campus').last), -180);
    expect(selected(), 2);

    // A swipe on the map stays in Campus, while its dock can navigate away.
    final map = tester
        .widget<FlutterMap>(find.byType(FlutterMap))
        .mapController!;
    final center = map.camera.center;
    await swipe(const Offset(320, 420), -180);
    expect(selected(), 2);
    expect(map.camera.center, isNot(center));
    final compactDock = find.bySemanticsLabel('Show menu, Campus selected');
    await swipe(tester.getCenter(compactDock), -150);
    expect(selected(), 2);
    await swipe(tester.getCenter(compactDock), 150);
    expect(selected(), 3);
    await swipe(tester.getCenter(find.text('Schedule').last), 180);
    expect(selected(), 4);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
}
