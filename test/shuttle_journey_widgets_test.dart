import 'dart:async';
import 'dart:convert';

import 'package:ridge/api/shuttles/place_search.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/campus/uct_content_models.dart';
import 'package:ridge/data/shuttles/shuttle_journeys.dart';
import 'package:ridge/data/shuttles/shuttle_places.dart';
import 'package:ridge/features/shuttles/journeys/shuttle_journey_page.dart';
import 'package:ridge/features/shuttles/timetables/timetable_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shuttle_journeys_test.dart' show route;
import 'shuttle_places_test.dart' show feature;
import 'shuttle_widgets_test.dart' show ShuttleTestStore, reveal;

import 'support/campus_snapshots.dart';

final fixtures = [
  route('1', [
    ['UC SOUTH', 'CLAREMONT', 'TUGWELL'],
    ['07:10', '07:30', '07:40'],
    ['08:10', '08:30', '08:40'],
  ]),
  route('4', [
    ['TUGWELL', 'UC NORTH'],
    ['07:50', '08:00'],
    ['08:50', '09:00'],
  ]),
];
const mapped = [
  JourneyStop(
    id: 'CLAREMONT',
    name: 'Claremont',
    point: ShuttlePoint(-33.9789759, 18.4655701),
  ),
  JourneyStop(
    id: 'UC SOUTH',
    name: 'Upper Campus South',
    point: ShuttlePoint(-33.9607173, 18.4602565),
  ),
];

Future<ShuttleTestStore> start(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double scale = 1,
  bool dark = false,
  JourneyPlace? destination,
  http.Client? client,
  DateTime? now,
  List<JourneyStop> stops = mapped,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({});
  final store = ShuttleTestStore(await SharedPreferences.getInstance());
  await tester.runAsync(store.load);
  store.routes = fixtures;
  final search = ShuttlePlaceSearch(
    client:
        client ??
        MockClient(
          (_) async => http.Response(
            jsonEncode({
              'features': [feature()],
            }),
            200,
          ),
        ),
  );
  final clock = (await tester.runAsync(() async => CampusClock()))!
    ..value = now ?? DateTime.utc(2026, 11, 16, 7);
  await tester.pumpWidget(
    ClockScope(
      clock: clock,
      child: MaterialApp(
        theme: ridgeTheme(Brightness.light),
        darkTheme: ridgeTheme(Brightness.dark),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: ShuttleJourneyPage(
          store: store,
          mappedStops: stops,
          placeSearch: search,
          initialDestination: destination,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    clock.dispose();
    store.dispose();
    search.dispose();
  });
  return store;
}

Future<void> choose(
  WidgetTester tester,
  String field,
  String query,
  String result,
) async {
  await reveal(tester, find.byKey(ValueKey('journey-$field')));
  await tester.tap(find.byKey(ValueKey('journey-$field')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).last, query);
  await tester.pumpAndSettle();
  await tester.tap(find.text(result).last);
  await tester.pumpAndSettle();
}

void main() {
  useCampusSnapshots();
  String? copied;
  setUp(() {
    copied = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        });
  });
  testWidgets(
    'plans direct and transfer journeys, exposes steps, and copies actual times',
    (tester) async {
      final store = await start(tester);
      await choose(tester, 'origin', 'Claremont', 'Claremont');
      await choose(
        tester,
        'destination',
        'Upper Campus North',
        'Upper Campus North',
      );
      expect(find.text('07:30 → 08:00'), findsOneWidget);
      expect(find.textContaining('1 change · 30 min'), findsWidgets);
      await reveal(tester, find.text('07:30 → 08:00'));
      await tester.tap(find.text('07:30 → 08:00'));
      await tester.pumpAndSettle();
      expect(
        find.text('Change at Tugwell · 10 min between buses'),
        findsOneWidget,
      );
      expect(find.text('Board at Claremont'), findsOneWidget);
      expect(find.text('Get off at Upper Campus North'), findsOneWidget);
      await reveal(tester, find.text('Copy trip').first);
      await tester.tap(find.text('Copy trip').first);
      await tester.pumpAndSettle();
      expect(copied, contains('Route 1: Claremont 07:30'));
      expect(copied, contains('Upper Campus North 16 Nov 2026 08:00'));
      expect(store.preferences.getString('journeyOriginStop'), 'CLAREMONT');

      // The timetable is Ridge's own, at the bus the journey takes.
      await reveal(tester, find.text('Route 1 timetable').first);
      await tester.tap(find.text('Route 1 timetable').first);
      await tester.pumpAndSettle();
      final page = tester.widget<TimetablePage>(find.byType(TimetablePage));
      expect(page.route.number, '1');
      expect(page.stopId, 'CLAREMONT');
      expect(page.at, DateTime.utc(2026, 11, 16, 7, 30));
    },
  );

  testWidgets('online destination search returns a final walking leg', (
    tester,
  ) async {
    var calls = 0;
    await start(
      tester,
      client: MockClient((_) async {
        calls++;
        return http.Response(
          jsonEncode({
            'features': [feature()],
          }),
          200,
        );
      }),
    );
    await choose(tester, 'origin', 'Upper Campus South', 'Upper Campus South');
    await tester.tap(find.byKey(const ValueKey('journey-destination')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Cavendish Square');
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.tap(find.text('Search Cape Town online'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    await tester.tap(find.text('Cavendish Square').last);
    await tester.pumpAndSettle();
    expect(find.text('07:10 → 07:30'), findsOneWidget);
    await reveal(tester, find.text('07:10 → 07:30'));
    await tester.tap(find.text('07:10 → 07:30'));
    await tester.pumpAndSettle();
    expect(find.text('Walk to Cavendish Square'), findsOneWidget);
    expect(find.text('Walking directions'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed online search keeps local search usable', (tester) async {
    await start(
      tester,
      client: MockClient((_) async => http.Response('Unavailable', 503)),
    );
    await tester.tap(find.byKey(const ValueKey('journey-destination')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Cavendish');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search Cape Town online'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Place search isn’t answering'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Tugwell');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tugwell').last);
    await tester.pumpAndSettle();
    expect(find.text('Tugwell'), findsOneWidget);
  });

  testWidgets('late online replies cannot replace a changed place query', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    await start(tester, client: MockClient((_) => pending.future));
    await tester.tap(find.byKey(const ValueKey('journey-destination')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Cavendish');
    await tester.pump();
    await tester.tap(find.text('Search Cape Town online'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, 'Tugwell');
    await tester.pump();
    pending.complete(
      http.Response(
        jsonEncode({
          'features': [feature()],
        }),
        200,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cavendish Square'), findsNothing);
    expect(find.text('Tugwell'), findsWidgets);
    await tester.tap(find.text('Tugwell').last);
    await tester.pumpAndSettle();
  });

  testWidgets('no service day never produces a weekday journey', (
    tester,
  ) async {
    await start(tester, now: DateTime.utc(2026, 11, 15, 7));
    await choose(tester, 'origin', 'Upper Campus South', 'Upper Campus South');
    await choose(tester, 'destination', 'Claremont', 'Claremont');
    expect(find.text('No bus found after 07:00'), findsOneWidget);
    expect(find.text('07:10 → 07:30'), findsNothing);
  });

  for (final (name, size, scale, dark) in [
    ('narrow', const Size(320, 740), 1.5, false),
    ('night', const Size(390, 844), 1.0, true),
    ('tablet', const Size(1024, 900), 1.5, false),
  ]) {
    testWidgets('$name planner and place picker remain usable', (tester) async {
      await start(tester, size: size, scale: scale, dark: dark);
      await choose(
        tester,
        'origin',
        'Upper Campus South',
        'Upper Campus South',
      );
      await choose(tester, 'destination', 'Claremont', 'Claremont');
      expect(tester.takeException(), isNull);
      await reveal(tester, find.text('07:10 → 07:30'));
      await tester.tap(find.text('07:10 → 07:30'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Copy trip').first);
      await tester.tap(find.text('Copy trip').first);
      await tester.pumpAndSettle();
      expect(copied, contains('Claremont'));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('without the places of stops it plans from stop to stop', (
    tester,
  ) async {
    final store = await start(tester, stops: const []);
    store.content.positions = {
      'hall': CampusPosition.fromJson('hall', {
        'desc': 'Sample Hall',
        'latitude': '-33.957',
        'longitude': '18.46',
      }),
    };
    await tester.tap(find.byKey(const ValueKey('journey-origin')));
    await tester.pumpAndSettle();
    // Nothing on offer that could only end without an answer.
    expect(find.text('Use my location'), findsNothing);
    expect(find.text('Sample Hall'), findsNothing);
    expect(
      find.textContaining('You can only search for Jammie stops here.'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField).last, 'Sample Hall');
    await tester.pumpAndSettle();
    expect(find.text('No Jammie stop by that name.'), findsOneWidget);
    expect(find.text('Search Cape Town online'), findsNothing);
    await tester.enterText(find.byType(TextField).last, 'Upper Campus South');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upper Campus South').last);
    await tester.pumpAndSettle();

    await choose(tester, 'destination', 'Claremont', 'Claremont');
    expect(find.text('07:10 → 07:30'), findsOneWidget);
    expect(find.textContaining('Get off near'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('asks for a stop when a place cannot be matched to one', (
    tester,
  ) async {
    await start(
      tester,
      stops: const [],
      destination: const JourneyPlace(
        id: 'campus:hall',
        name: 'Sample Hall',
        detail: 'Buildings',
        point: ShuttlePoint(-33.957, 18.46),
      ),
    );
    await choose(tester, 'origin', 'Upper Campus South', 'Upper Campus South');
    expect(find.text('Which stop do you want?'), findsOneWidget);
    expect(find.textContaining('to a stop within 1 km'), findsNothing);
    await reveal(tester, find.text('Choose a stop'));
    await tester.tap(find.text('Choose a stop'));
    await tester.pumpAndSettle();
    expect(find.text('Where to?'), findsOneWidget);
    await tester.tap(find.text('Claremont').last);
    await tester.pumpAndSettle();
    expect(find.text('07:10 → 07:30'), findsOneWidget);
  });
}
