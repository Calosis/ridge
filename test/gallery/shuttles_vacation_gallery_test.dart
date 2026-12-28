import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/shuttles/place_search.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/shuttles/shuttle_departures.dart';
import 'package:ridge/data/shuttles/shuttle_places.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/features/shuttles/journeys/shuttle_journey_page.dart';
import 'package:ridge/features/shuttles/shuttles_page.dart';
import 'package:ridge/features/shuttles/stop_day_page.dart';

import '../support/shuttle_pdf.dart';
import '../support/shuttle_vacation.dart';
import '../support/uct_vacation.dart';
import 'gallery.dart';

/// What the clocks at UCT show.
final wednesday = DateTime.utc(2026, 12, 23, 10, 40);
final christmas = DateTime.utc(2026, 12, 25, 9, 5);
final thursday = DateTime.utc(2026, 12, 24, 10, 40);
final saturday = DateTime.utc(2026, 12, 26, 9, 5);
final sunday = DateTime.utc(2026, 12, 27, 9, 5);
final after = DateTime.utc(2027, 1, 11, 9, 5);

JourneyPlace _stop(String id) => JourneyPlace(
  id: 'stop:$id',
  name: shuttleStopName(id),
  detail: 'Jammie stop',
  stopId: id,
);

Future<VacationStore> _open(
  WidgetTester tester,
  Widget Function(VacationStore store) page, {
  required DateTime at,
  required Brightness brightness,
  String stop = 'TUGWELL',
  VacationUct? uct,
  List<ShuttleRoute>? sheets,
  Size size = phone,
  double textScale = 1,
}) async {
  final instant = at.subtract(const Duration(hours: 2));
  final store = (await tester.runAsync(() async {
    final store = await VacationStore.open(
      uct ?? VacationUct(),
      now: () => instant,
      sheets: sheets,
      saved: {
        if (stop.isNotEmpty) 'jammieStops': [stop],
      },
    );
    await store.syncShuttles();
    return store;
  }))!;
  final clock = (await tester.runAsync(() async => CampusClock()))!..value = at;
  await pumpGallery(
    tester,
    KeyedSubtree(key: UniqueKey(), child: page(store)),
    brightness: brightness,
    size: size,
    textScale: textScale,
    builder: (context, child) => ClockScope(clock: clock, child: child!),
  );
  // The page asks again when it opens, and is answered.
  for (var round = 0; round < 3; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pumpAndSettle();
  }
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    clock.dispose();
    store.dispose();
  });
  return store;
}

Widget _home(VacationStore store) => ShuttlesPage(store: store);

Widget _planner(VacationStore store) => ShuttleJourneyPage(
  store: store,
  mappedStops: const [],
  initialOriginStop: 'UC NORTH',
  initialDestination: _stop('CLAREMONT'),
  placeSearch: ShuttlePlaceSearch(
    client: MockClient((_) async => http.Response('', 503)),
  ),
);

void main() {
  setUpAll(loadGalleryFonts);

  galleryTest('jammie in the vacation', (tester, brightness, look) async {
    for (final (name, at) in [
      ('wednesday', wednesday),
      ('thursday', thursday),
      ('christmas', christmas),
      ('saturday', saturday),
      ('sunday', sunday),
      ('after', after),
    ]) {
      await _open(tester, _home, at: at, brightness: brightness);
      await shoot(tester, 'vacation-home-$name-$look');
      await _open(
        tester,
        (store) => StopDayPage(
          store: store,
          stopId: 'TUGWELL',
          day: shuttleDay(at),
          onOpen: (_, _) {},
        ),
        at: at,
        brightness: brightness,
      );
      await shoot(tester, 'vacation-day-$name-$look');
      await _open(tester, _planner, at: at, brightness: brightness);
      await shoot(tester, 'vacation-planner-$name-$look');
    }
  });

  galleryTest('jammie on a holiday that UCT leaves open', (
    tester,
    brightness,
    look,
  ) async {
    await _open(
      tester,
      _home,
      at: saturday,
      brightness: brightness,
      stop: 'KRAMER',
    );
    await shoot(tester, 'vacation-unsaid-home-$look');
    await _open(
      tester,
      (store) => TimetablePage(
        route: store.routes.firstWhere((route) => route.id == '6'),
        store: store,
      ),
      at: saturday,
      brightness: brightness,
      stop: 'KRAMER',
    );
    await shoot(tester, 'vacation-unsaid-route-$look');
  });

  galleryTest('jammie after the last stop of UCT’s tables', (
    tester,
    brightness,
    look,
  ) async {
    final noon = DateTime.utc(2026, 12, 24, 12, 5);
    final morning = DateTime.utc(2026, 12, 24, 9, 38);
    final loops = DateTime.utc(2026, 12, 27, 9, 12);
    Widget plan(VacationStore store, String from, String? to) =>
        ShuttleJourneyPage(
          store: store,
          mappedStops: const [],
          initialOriginStop: from,
          initialDestination: to == null ? null : _stop(to),
          placeSearch: ShuttlePlaceSearch(
            client: MockClient((_) async => http.Response('', 503)),
          ),
        );
    Widget day(VacationStore store, String stop, DateTime at) => StopDayPage(
      store: store,
      stopId: stop,
      day: shuttleDay(at),
      onOpen: (_, _) {},
    );
    for (final (name, at, stop, size, scale, page) in [
      ('home', noon, 'TUGWELL', phone, 1.0, _home),
      ('home-360', noon, 'TUGWELL', const Size(360, 760), 1.0, _home),
      ('home-large-text', noon, 'TUGWELL', const Size(360, 760), 2.0, _home),
      ('home-tablet', noon, 'TUGWELL', tablet, 1.0, _home),
      ('home-loops', loops, 'TUGWELL', phone, 1.0, _home),
      ('home-shared', morning, 'UC NORTH', phone, 1.0, _home),
      (
        'day',
        noon,
        'TUGWELL',
        phone,
        1.0,
        (VacationStore store) => day(store, 'TUGWELL', noon),
      ),
      (
        'day-shared',
        morning,
        'UC NORTH',
        phone,
        1.0,
        (VacationStore store) => day(store, 'UC NORTH', morning),
      ),
      (
        'route',
        noon,
        'TUGWELL',
        phone,
        1.0,
        (VacationStore store) =>
            TimetablePage(route: store.routes[1], store: store),
      ),
      (
        'reach',
        noon,
        'TUGWELL',
        phone,
        1.0,
        (VacationStore store) => plan(store, 'TUGWELL', null),
      ),
      (
        'planner-large-text',
        noon,
        'TUGWELL',
        const Size(360, 760),
        2.0,
        (VacationStore store) => plan(store, 'TUGWELL', 'UC NORTH'),
      ),
      (
        'planner',
        noon,
        'TUGWELL',
        phone,
        1.0,
        (VacationStore store) => plan(store, 'TUGWELL', 'UC NORTH'),
      ),
    ]) {
      await _open(
        tester,
        page,
        at: at,
        brightness: brightness,
        stop: stop,
        uct: VacationUct()..page = vacationPage(const {}),
        sheets: uctVacation,
        size: size,
        textScale: scale,
      );
      await shoot(tester, 'vacation-onward-$name-$look');
    }
    await tester.tap(find.text('12:20'));
    await tester.pumpAndSettle();
    await shoot(tester, 'vacation-onward-planner-open-$look');
  });

  galleryTest('jammie from the other end of Upper Campus', (
    tester,
    brightness,
    look,
  ) async {
    // At a weekend everything leaves from the North.
    await _open(
      tester,
      _home,
      at: sunday,
      brightness: brightness,
      stop: 'UC SOUTH',
      size: const Size(360, 760),
    );
    await shoot(tester, 'vacation-beside-home-$look');
    await _open(
      tester,
      _planner,
      at: thursday,
      brightness: brightness,
      size: const Size(360, 760),
      textScale: 2,
    );
    await shoot(tester, 'vacation-beside-large-text-$look');
  });

  galleryTest('jammie route from a PDF', (tester, brightness, look) async {
    await _open(
      tester,
      (store) => TimetablePage(route: store.routes.first, store: store),
      at: wednesday,
      brightness: brightness,
    );
    expect(find.text('Next day'), findsNothing);
    await shoot(tester, 'vacation-route-$look');
    await tester.scrollUntilVisible(
      find.text('UCT’s PDF'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(
      find.text('These times are from it, for 21 December to 10 January'),
      findsOneWidget,
    );
    await shoot(tester, 'vacation-route-source-$look');
  });

  galleryTest('jammie route once an hour', (tester, brightness, look) async {
    await _open(
      tester,
      (store) => TimetablePage(route: store.routes.first, store: store),
      at: DateTime.utc(2026, 12, 28, 17, 26),
      brightness: brightness,
      stop: 'CLAREMONT',
      uct: VacationUct()..page = vacationPage(const {}),
      sheets: uctVacation,
      size: const Size(384, 832),
    );
    await shoot(tester, 'vacation-times-gone-$look');
    await tester.tap(find.text('See tomorrow'));
    await tester.pumpAndSettle();
    await shoot(tester, 'vacation-times-tomorrow-$look');
    await tester.scrollUntilVisible(
      find.text('17:00'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('14:05'));
    await tester.pumpAndSettle();
    await shoot(tester, 'vacation-times-touched-$look');
  });

  galleryTest('jammie with a PDF that was refused', (
    tester,
    brightness,
    look,
  ) async {
    VacationUct uct() => VacationUct()..files['11'] = pdfFile('q Q');
    await _open(
      tester,
      _home,
      at: wednesday,
      brightness: brightness,
      uct: uct(),
    );
    expect(find.text('Open the times for Route 11'), findsOneWidget);
    await shoot(tester, 'vacation-refused-home-$look');

    await _open(
      tester,
      _home,
      at: wednesday,
      brightness: brightness,
      stop: 'OBZ SQUARE',
      uct: uct(),
    );
    expect(find.textContaining('No times from here'), findsNothing);
    await shoot(tester, 'vacation-refused-stop-$look');

    await _open(
      tester,
      (store) => TimetablePage(route: store.routes[1], store: store),
      at: wednesday,
      brightness: brightness,
      uct: uct(),
    );
    expect(find.text('Open the PDF'), findsOneWidget);
    await shoot(tester, 'vacation-refused-route-$look');
  });

  galleryTest('jammie for a visitor in the vacation', (
    tester,
    brightness,
    look,
  ) async {
    await _open(
      tester,
      _home,
      at: wednesday,
      brightness: brightness,
      sheets: [],
      stop: '',
    );
    await shoot(tester, 'vacation-visitor-$look');
    // Nothing that Ridge can read is left, so the page leads to UCT's.
    await _open(
      tester,
      _home,
      at: wednesday,
      brightness: brightness,
      sheets: [],
      stop: '',
      uct: VacationUct()..files.updateAll((name, file) => pdfFile('q Q')),
    );
    await shoot(tester, 'vacation-visitor-refused-$look');
  });

  galleryTest('jammie sizes in the vacation', (tester, brightness, look) async {
    VacationUct uct() => VacationUct()..files['11'] = pdfFile('q Q');
    for (final (name, size, scale) in [
      ('360', const Size(360, 760), 1.0),
      ('large-text', const Size(360, 760), 2.0),
      ('tablet', tablet, 1.0),
    ]) {
      await _open(
        tester,
        _home,
        at: christmas,
        brightness: brightness,
        size: size,
        textScale: scale,
        uct: uct(),
      );
      await shoot(tester, 'vacation-size-$name-$look');
    }
    await tester.tap(find.textContaining('From UCT’s PDF').first);
    await tester.pumpAndSettle();
    await shoot(tester, 'vacation-size-source-$look');
  });
}
