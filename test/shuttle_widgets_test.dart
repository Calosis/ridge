import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/features/shuttles/journeys/shuttle_journey_page.dart';
import 'package:ridge/features/shuttles/shuttles_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/campus_landscape.dart';
import 'package:ridge/ui/ridge_select.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shuttle_departures_test.dart' show fixture;

import 'support/campus_snapshots.dart';

class ShuttleTestStore extends CampusStore {
  ShuttleTestStore(super.preferences)
    : super(
        portal: StudentPortal(
          cookieReader: () async => '',
          client: MockClient((_) async => http.Response('{}', 503)),
        ),
      );

  int refreshes = 0;
  bool fail = false;
  Completer<void>? pendingRefresh;

  void publishRoutes(List<ShuttleRoute> updated) {
    routes = updated;
    notifyListeners();
  }

  @override
  Future<void> refreshShuttleCatalogue() async {}

  @override
  Future<void> syncShuttles({bool force = false}) async {
    refreshes++;
    await pendingRefresh?.future;
  }

  @override
  Future<ShuttleRoute> refreshRoute(
    ShuttleRoute route, {
    bool discoverTabs = false,
  }) async {
    refreshes++;
    await pendingRefresh?.future;
    if (fail) throw const FormatException('Offline');

    return route;
  }
}

const screenshot = bool.fromEnvironment('RIDGE_SCREENSHOTS');
final captureKey = GlobalKey();

Future<void> capture(WidgetTester tester, String name) async {
  if (!screenshot) return;

  await tester.runAsync(() async {
    final image =
        await (captureKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('/tmp/jammie-$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

Future<({ShuttleTestStore store, CampusClock clock})> openBoard(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double scale = 1,
  bool dark = false,
  bool overview = false,
  bool bundledRoutes = false,
  DateTime? now,
  String notice = '',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({
    'shuttleStop:test': 'TUGWELL',
    if (bundledRoutes) ...{
      'shuttleStop:0': 'UC SOUTH',
      'shuttleStop:1': 'KRAMER',
    },
  });
  final store = ShuttleTestStore(await SharedPreferences.getInstance());
  await tester.runAsync(store.load);
  if (!bundledRoutes) store.routes = [fixture(notice: notice)];
  final clock = (await tester.runAsync(() async => CampusClock()))!
    ..value = now ?? DateTime.utc(2026, 11, 16, 18, 30);
  await tester.pumpWidget(
    ClockScope(
      clock: clock,
      child: MaterialApp(
        theme: ridgeTheme(Brightness.light),
        darkTheme: ridgeTheme(Brightness.dark),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: RepaintBoundary(key: captureKey, child: child!),
        ),
        home: overview
            ? Scaffold(
                appBar: AppBar(title: const Text('Jammie')),
                body: ShuttlesPage(store: store),
              )
            : TimetablePage(route: store.routes.single, store: store),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    clock.dispose();
    store.dispose();
  });
  return (store: store, clock: clock);
}

void main() {
  useCampusSnapshots();
  String? copiedTrip;
  setUp(() {
    copiedTrip = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedTrip = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
  });
  setUpAll(() async {
    if (!screenshot) return;
    for (final font in ['Geist', 'GeistMono', 'Fraunces']) {
      final loader = FontLoader(font)
        ..addFont(rootBundle.load('assets/fonts/$font.ttf'));
      await loader.load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  for (final overview in [true, false]) {
    testWidgets(
      '${overview ? 'route list' : 'departure board'} uses the mountain for button and pull refresh',
      (tester) async {
        final state = await openBoard(tester, overview: overview);
        state.store.pendingRefresh = Completer<void>();
        final before = state.store.refreshes;
        await tester.tap(find.byTooltip('Refresh timetable'));
        await tester.pump();
        expect(find.byType(RidgeLoader), findsOneWidget);
        expect(find.text('Refreshing Jammie'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(state.store.refreshes, before + 1);
        state.store.pendingRefresh!.complete();
        await tester.pumpAndSettle();
        expect(find.byType(RidgeLoader), findsNothing);

        state.store.pendingRefresh = Completer<void>();
        await tester.drag(find.byType(ListView).first, const Offset(0, 250));
        await tester.pump();
        expect(state.store.refreshes, before + 2);
        expect(find.byType(RidgeLoader), findsOneWidget);
        expect(find.text('Refreshing Jammie'), findsOneWidget);
        state.store.pendingRefresh!.complete();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.byType(RidgeLoader), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Jammie opens the place-based journey planner', (tester) async {
    await tester.runAsync(
      () => rootBundle.loadString('assets/data/shuttle_stops.json'),
    );
    await openBoard(tester, overview: true);
    await tester.tap(find.text('Where do you want to go?'));
    await tester.pumpAndSettle();
    expect(find.byType(ShuttleJourneyPage), findsOneWidget);
    expect(find.byKey(const ValueKey('journey-origin')), findsOneWidget);
    expect(find.byKey(const ValueKey('journey-destination')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'shows next bus across route patterns and retains stop on refresh',
    (tester) async {
      final state = await openBoard(tester);
      expect(find.text('19:20'), findsWidgets);
      expect(find.text('In 50 min'), findsOneWidget);
      expect(find.text('Be at your stop by 19:10'), findsOneWidget);
      expect(find.text('06:50'), findsNothing);
      await capture(tester, 'board');
      await tester.tap(find.byType(RidgeSelect<String>).first);
      await tester.pumpAndSettle();
      await capture(tester, 'boarding-picker');
      await tester.tap(find.text('Roscommon House').last);
      await tester.pumpAndSettle();
      expect(state.store.boardingStop('test'), 'ROSCOMMON HOUSE');
      expect(find.text('18:55'), findsWidgets);
      final refreshes = state.store.refreshes;
      await tester.tap(find.byTooltip('Refresh timetable'));
      await tester.pumpAndSettle();
      expect(state.store.refreshes, refreshes + 1);
      expect(find.text('From Roscommon House'), findsOneWidget);
    },
  );

  testWidgets('failed refresh leaves departure board readable with retry', (
    tester,
  ) async {
    final state = await openBoard(tester);
    state.store.fail = true;
    await tester.tap(find.byTooltip('Refresh timetable'));
    await tester.pumpAndSettle();
    expect(
      find.text('Couldn’t connect. Showing the saved timetable.'),
      findsOneWidget,
    );
    expect(find.text('19:20'), findsWidgets);
    state.store.fail = false;
    await tester.tap(find.byTooltip('Refresh timetable'));
    await tester.pumpAndSettle();
    expect(
      find.text('Couldn’t connect. Showing the saved timetable.'),
      findsNothing,
    );
  });

  testWidgets(
    'an open board refreshes automatically and pauses in the background',
    (tester) async {
      final state = await openBoard(tester);
      final before = state.store.refreshes;
      await tester.pump(const Duration(minutes: 5));
      await tester.pumpAndSettle();
      expect(state.store.refreshes, before + 1);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump(const Duration(minutes: 5));
      await tester.pumpAndSettle();
      expect(state.store.refreshes, before + 1);
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(state.store.refreshes, before + 2);
    },
  );

  testWidgets(
    'expired service period suppresses a next-bus promise after refresh',
    (tester) async {
      await openBoard(
        tester,
        notice: '26 OCTOBER - 20 NOVEMBER 2026',
        now: DateTime.utc(2026, 11, 23, 18, 30),
      );
      expect(find.text('Check the current service dates'), findsOneWidget);
      expect(find.text('Next scheduled'), findsNothing);
      expect(
        find.textContaining('Outside the published service period'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'no weekend trips from a weekday stop and manual timetable remains accessible',
    (tester) async {
      await openBoard(tester, now: DateTime.utc(2026, 11, 15, 9));
      expect(find.text('No departures from this stop'), findsOneWidget);
      expect(find.text('Next scheduled'), findsNothing);
      await tester.ensureVisible(find.text('Service notes & timetable'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Service notes & timetable'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Timetable selection'), 180);
      expect(find.text('Automatic for travel date'), findsOneWidget);
    },
  );

  testWidgets(
    'route search includes later route patterns and saved filter works',
    (tester) async {
      final state = await openBoard(tester, overview: true);
      await tester.enterText(find.byType(TextField), 'Roscommon');
      await tester.pumpAndSettle();
      expect(find.text('Claremont'), findsOneWidget);
      await tester.tap(find.byTooltip('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saved'));
      await tester.pumpAndSettle();
      expect(state.store.isFavorite('route:test'), isTrue);
      expect(find.text('Claremont'), findsOneWidget);
      await capture(tester, 'routes');
    },
  );

  testWidgets('date planning uses the selected service day', (tester) async {
    await openBoard(tester);
    await tester.tap(find.text('Today · Monday'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('21').last);
    await tester.tap(find.text('Set date'));
    await tester.pumpAndSettle();
    expect(find.text('No departures from this stop'), findsOneWidget);
    expect(find.text('Back to today'), findsOneWidget);
    await tester.tap(find.text('Back to today'));
    await tester.pumpAndSettle();
    expect(find.text('In 50 min'), findsOneWidget);
  });

  testWidgets('route results stay stable as timetables arrive mid-refresh', (
    tester,
  ) async {
    final state = await openBoard(tester, overview: true);
    state.store.pendingRefresh = Completer<void>();
    await tester.tap(find.byTooltip('Refresh timetable'));
    await tester.pump();
    final title = find.text('Claremont');
    final original = tester.widget(title);
    final route = state.store.routes.single;
    state.store.publishRoutes([
      ShuttleRoute(
        id: route.id,
        number: route.number,
        name: 'Claremont via Campus',
        notice: route.notice,
        sourceUrl: route.sourceUrl,
        tabs: route.tabs,
      ),
    ]);
    await tester.pump();
    expect(tester.widget(title), same(original));
    state.store.pendingRefresh!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Claremont via Campus'), findsOneWidget);
  });

  for (final (name, size, scale, dark) in [
    ('overview', const Size(390, 844), 1.0, false),
    ('overview-narrow-night', const Size(320, 740), 1.5, true),
  ]) {
    testWidgets('$name keeps the route list usable during refresh', (
      tester,
    ) async {
      final state = await openBoard(
        tester,
        overview: true,
        bundledRoutes: true,
        size: size,
        scale: scale,
        dark: dark,
      );
      expect(find.text('Overnight library'), findsNothing);
      expect(tester.takeException(), isNull);
      await capture(tester, name);
      if (screenshot) {
        await tester.ensureVisible(find.text('15 routes'));
        await tester.pumpAndSettle();
        await capture(tester, '$name-list');
        await tester.drag(find.byType(ListView), const Offset(0, 350));
        await tester.pumpAndSettle();
      }
      state.store.pendingRefresh = Completer<void>();
      await tester.tap(find.byTooltip('Refresh timetable'));
      await tester.pump();
      expect(find.text('Refreshing Jammie'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('ridge-refresh-indicator')),
        findsNothing,
      );
      final lastRoute = find.text('Overnight library');
      await tester.scrollUntilVisible(
        lastRoute.hitTestable(),
        220,
        scrollable: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      );
      await tester.pumpAndSettle();
      expect(lastRoute.hitTestable(), findsOneWidget);
      state.store.pendingRefresh!.complete();
      await tester.pump();
      expect(lastRoute.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (name, size, scale, dark) in [
    ('narrow', const Size(320, 740), 1.5, false),
    ('night', const Size(390, 844), 1.0, true),
    ('tablet', const Size(1024, 900), 1.5, false),
  ]) {
    testWidgets('$name departure board remains usable', (tester) async {
      await openBoard(tester, size: size, scale: scale, dark: dark);
      expect(tester.takeException(), isNull);
      await capture(tester, name);
      await tester.ensureVisible(find.text('Copy trip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy trip'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(copiedTrip, contains('19:20 SAST'));
      expect(
        find.text('Trip copied. Ready to paste into a message.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Service notes & timetable'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Service notes & timetable'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.textContaining('Full table ·').first);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Full table ·').first);
      await tester.pumpAndSettle();
      expect(find.text('UC SOUTH'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}
