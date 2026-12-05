import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ridge/main.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/features/today/today_page.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/ui/campus_landscape.dart';
import 'package:ridge/ui/ridge_navigation.dart';
import 'package:ridge/theme/ridge_theme.dart';

import 'support/campus_snapshots.dart';

class _ShellTestStore extends CampusStore {
  _ShellTestStore(super.preferences)
    : super(
        client: MockClient((_) async => http.Response('', 503)),
        portal: StudentPortal(
          client: MockClient((_) async => http.Response('', 503)),
          cookieReader: () async => '',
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
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({'ridgeWelcomed': welcomed});
  final store = _ShellTestStore(await SharedPreferences.getInstance());
  await tester.runAsync(store.load);
  await tester.pumpWidget(RidgeApp(store: store));
  await tester.pumpAndSettle();
  return store;
}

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
    for (final font in ['Geist', 'GeistMono', 'Fraunces']) {
      final loader = FontLoader(font)
        ..addFont(rootBundle.load('assets/fonts/$font.ttf'));
      await loader.load();
    }
  });

  testWidgets('Returning users can open Today during session restore', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'ridgeWelcomed': true});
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
    expect(cookiePaths, ['/campusm/sso/state']);
    expect(cookies.isCompleted, isFalse);

    cookies.complete('');
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    store!.dispose();
    await tester.pumpAndSettle();
  });

  testWidgets('Welcome opens visitor mode and stays dismissed', (tester) async {
    final store = await start(tester, const Size(390, 844), welcomed: false);
    expect(find.text('Look around as a visitor'), findsOneWidget);
    await snapshot(tester, 'welcome');
    await tester.tap(find.text('Look around as a visitor'));
    await tester.pumpAndSettle();
    expect(store.welcomed, isTrue);
    expect(find.byType(RidgeDock), findsOneWidget);
    expect(find.text('Make yourself at home.'), findsOneWidget);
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
      await tester.tap(find.text('Jammie').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Claremont');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Claremont').last);
      await tester.pumpAndSettle();
      expect(find.text('Departure board'), findsOneWidget);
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
                  of: find.text('Everything else, in its place.'),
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
      await tester.tap(find.text('Today').last);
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
    await tester.tap(find.text('Where do you need to go?'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Menzies');
    await tester.pumpAndSettle();
    expect(find.textContaining('Menzies Building'), findsWidgets);
    await tester.enterText(
      find.byType(TextField).last,
      'no-such-campus-building',
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Try a shorter name, another category or All campuses.'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Close place search'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Today').last);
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
    await tester.tap(find.bySemanticsLabel('Show navigation, Today selected'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hub').last);
    await tester.pumpAndSettle();
    expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).compact, isFalse);
    expect(find.text('Everything else, in its place.'), findsOneWidget);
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
    final greeting = find.textContaining('Upper Campus.');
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
    expect(find.text('Refreshing Today'), findsOneWidget);
    expect(find.byType(RidgeLoader), findsOneWidget);
    final indicator = find.byKey(const ValueKey('ridge-refresh-indicator'));
    expect(
      tester.getRect(indicator).bottom,
      lessThan(tester.getRect(find.text('Make yourself at home.')).top),
    );
    final content = find.byKey(const ValueKey('refresh-page-content'));
    expect(tester.widget(content), isA<KeyedSubtree>());
    for (final label in ['The Jammie', 'Your learning space', 'From UCT']) {
      expect(
        find.ancestor(of: find.text(label), matching: content),
        findsOneWidget,
      );
    }
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Refreshing Today'), findsOneWidget);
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
    expect(find.text('A day that’s yours.'), findsOneWidget);
    await snapshot(tester, 'schedule');
    await tester.tap(find.text('Today').last);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('You').first);
    await tester.pumpAndSettle();
    await snapshot(tester, 'profile');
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
    final compactTitle = find.byWidgetPredicate(
      (widget) =>
          widget is Text &&
          widget.data == 'You' &&
          widget.style?.fontSize == 17,
    );
    expect(tester.getCenter(compactTitle).dx, closeTo(195, 1));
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
      for (final tab in ['Schedule', 'Campus', 'Hub', 'Today']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$tab at $size');
      }
      await tester.pumpWidget(const SizedBox());
      store.dispose();
    }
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
    final indicatorStart = tester.getTopLeft(indicator).dx;
    final step = tester.getSize(indicator).width - 4;
    final cancelled = await tester.startGesture(const Offset(320, 420));
    await cancelled.moveBy(const Offset(-45, 0));
    await tester.pump();
    expect(tester.getTopLeft(today).dx, lessThan(restingX));
    expect(
      tester.getTopLeft(indicator).dx,
      closeTo(indicatorStart + step * 45 / 390, 1),
    );
    await cancelled.cancel();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(today).dx, restingX);
    expect(tester.getTopLeft(indicator).dx, closeTo(indicatorStart, 1));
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
      tester.getTopLeft(indicator).dx,
      closeTo(indicatorStart + step * 170 / 390, 1),
    );
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(selected(), 1);
    expect(tester.getTopLeft(schedule).dx, closeTo(restingX, 1));
    expect(tester.getTopLeft(indicator).dx, closeTo(indicatorStart + step, 1));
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
    final compactDock = find.bySemanticsLabel(
      'Show navigation, Campus selected',
    );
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
