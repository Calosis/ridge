import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/campus_info/campus_events.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/campus_info/usual_hours.dart';
import 'package:ridge/features/campus_info/academic_dates_page.dart';
import 'package:ridge/features/campus_info/campus_event_page.dart';
import 'package:ridge/features/campus_info/campus_events_page.dart';
import 'package:ridge/features/campus_info/campus_info_page.dart';
import 'package:ridge/features/campus_info/computer_labs_page.dart';
import 'package:ridge/features/campus_info/library_hours_page.dart';
import 'package:ridge/features/campus_info/uct_files_page.dart';
import 'package:ridge/features/campus_info/wellness_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/campus_info_fixtures.dart';
import 'gallery.dart';

late CampusStore _store;

Widget _at(Widget page) => ClockScope(clock: StoppedClock(), child: page);

List<CampusEvent> get _events => _store.live.events.value.valueOrNull!.events;
LabGroup get _labs => _store.live.feed(labsSource).value.valueOrNull!.first;

final _pages = <String, Widget Function()>{
  'info': () => CampusInfoPage(store: _store),
  'hours': () => LibraryHoursPage(store: _store),
  'week': () => LibraryWeekPage(store: _store, id: 1, name: 'Main Library'),
  'events': () => CampusEventsPage(store: _store),
  'event': () => CampusEventPage(store: _store, event: _events[1]),
  'event-course': () => CampusEventPage(store: _store, event: _events[2]),
  'dates': () => AcademicDatesPage(store: _store),
  'labs': () => ComputerLabsPage(store: _store),
  'lab': () => ComputerLabPage(store: _store, group: _labs),
  'lab-mixed': () => ComputerLabPage(
    store: _store,
    group: _store.live.feed(labsSource).value.valueOrNull!.last,
  ),
  'wellness': () => WellnessPage(store: _store),
  'maps': () => UctFilesPage.maps(store: _store),
  'handbooks': () => UctFilesPage.handbooks(store: _store),
};

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadGalleryFonts();
    SharedPreferences.setMockInitialValues({});
    _store = CampusStore(
      await SharedPreferences.getInstance(),
      live: campusInfoLive(
        instead: {
          '/events/contracts-for-engineers': () => http.Response.bytes(
            utf8.encode(
              eventPage(
                title: 'Contracts for engineers',
                sessions: [('Mon, 5 Apr 27 - Fri, 9 Apr 27', 'All day')],
                practical:
                    '<p>Applications close: <strong>Friday 26 March 2027.'
                    '</strong></p><p>Cost: R450</p>',
                body: longEventBody,
              ),
            ),
            200,
          ),
        },
      ),
    );
    final live = _store.live;
    await readCampusInfo(live);
    await live.feed(eventSource(_events[1])).open();
    await live.feed(eventSource(_events[2])).open();
    for (final group in live.feed(labsSource).value.valueOrNull!) {
      await live.feed(labSource(group)).open();
    }
  });
  tearDownAll(() => _store.dispose());

  for (final MapEntry(key: name, value: page) in _pages.entries) {
    galleryDeviceTest('campus-info-$name', () => _at(page()));
  }

  // The page of the libraries at other moments, on the phone it was judged on.
  for (final (:name, :places, :at) in [
    (name: 'evening', places: vacationPlaces(), at: vacationEvening),
    (name: 'rooms', places: roomsEveningPlaces(), at: roomsEvening),
    (
      name: 'rooms-midnight',
      places: roomsEveningPlaces(),
      at: DateTime.utc(2026, 12, 24, 0, 8),
    ),
    (
      name: 'rooms-all-night',
      places: examPlaces().take(8).toList(),
      at: DateTime.utc(2027, 5, 14, 2, 30),
    ),
    (name: 'exams', places: examPlaces(), at: examAfternoon),
    (
      name: 'sunday',
      places: examPlaces(),
      at: DateTime.utc(2027, 5, 16, 11, 20),
    ),
  ]) {
    galleryTest('libraries, $name', (tester, brightness, look) async {
      late CampusStore store;
      await tester.runAsync(() async {
        store = CampusStore(
          await SharedPreferences.getInstance(),
          live: campusInfoLive(
            instead: {
              'api_hours_grid': () => http.Response(libraryFeed(places), 200),
            },
            now: () => at.subtract(const Duration(hours: 2)),
          ),
        );
        await store.live.libraryHours.open();
      });
      addTearDown(store.dispose);
      Future<void> show(String name, Widget page, {double height = 832}) async {
        await pumpGallery(
          tester,
          ClockScope(clock: StoppedClock(at), child: page),
          brightness: brightness,
          size: Size(384, height),
        );
        await shoot(tester, 'campus-info-$name-$look');
      }

      await show(
        'hours-$name-long',
        LibraryHoursPage(store: store),
        height: 1500,
      );
      await show('hours-$name', LibraryHoursPage(store: store));
      if (name == 'evening') {
        await tester.tap(find.textContaining('Thu 31'));
        await tester.pumpAndSettle();
        await shoot(tester, 'campus-info-hours-$name-closed-$look');
      }
      await show(
        'week-$name',
        LibraryWeekPage(store: store, id: 1, name: 'Main Library'),
      );
      await show(
        'week-$name-break',
        LibraryWeekPage(store: store, id: 5, name: 'Music Library'),
      );
    });
  }

  // The academic year at other moments, on the phone it was judged on.
  for (final (name, at) in [
    ('christmas', DateTime.utc(2026, 12, 25, 19, 40)),
    ('night', DateTime.utc(2026, 12, 28, 22, 30)),
    ('april', DateTime.utc(2027, 4, 14, 10, 20)),
    ('exams', DateTime.utc(2027, 6, 3, 15)),
    ('winter', DateTime.utc(2027, 7, 1, 12)),
    ('spring', DateTime.utc(2027, 8, 24, 9)),
  ]) {
    galleryTest('the year, $name', (tester, brightness, look) async {
      late CampusStore store;
      await tester.runAsync(() async {
        store = CampusStore(
          await SharedPreferences.getInstance(),
          live: campusInfoLive(
            instead: {'academic-calendar': summerCalendar},
            now: () => at.subtract(const Duration(hours: 2)),
          ),
        );
        await store.live.openAcademicYear();
      });
      addTearDown(store.dispose);
      Future<void> show(
        String name, {
        Size size = const Size(384, 832),
        double text = 1,
      }) async {
        await pumpGallery(
          tester,
          ClockScope(
            clock: StoppedClock(at),
            child: AcademicDatesPage(store: store),
          ),
          brightness: brightness,
          size: size,
          textScale: text,
        );
        await shoot(tester, 'campus-info-dates-$name-$look');
      }

      await show(name);
      if (name != 'christmas') return;
      await show('$name-long', size: const Size(384, 3400));
      await show('$name-small', size: const Size(320, 640));
      await show('$name-large', size: const Size(384, 1600), text: 2);
      await show('$name-side', size: const Size(832, 384));
      await show('$name-tablet', size: const Size(1100, 1400));
      await show(name);
      for (final (label, picture) in const [
        ('Exams', 'filter-exams'),
        ('Public holidays', 'filter-holidays'),
        ('Terms and vacations', 'filter-terms'),
      ]) {
        final chip = find.text(label).first;
        await tester.ensureVisible(chip);
        await tester.pumpAndSettle();
        await tester.tap(chip);
        await tester.pumpAndSettle();
        await shoot(tester, 'campus-info-dates-$name-$picture-$look');
      }
      await tester.tap(find.text('Earlier dates'));
      await tester.pumpAndSettle();
      await shoot(tester, 'campus-info-dates-$name-earlier-$look');
    });
  }

  galleryTest('closed and unpublished days', (tester, brightness, look) async {
    await pumpGallery(tester, _at(_pages['hours']!()), brightness: brightness);
    final day = find.text('Thu 25');
    await tester.ensureVisible(day);
    await tester.pumpAndSettle();
    await tester.tap(day);
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-info-hours-closure-$look');

    await pumpGallery(
      tester,
      _at(LibraryWeekPage(store: _store, id: 4, name: 'Library')),
      brightness: brightness,
      size: const Size(412, 1500),
    );
    await shoot(tester, 'campus-info-week-unpublished-$look');
  });

  galleryTest('further down', (tester, brightness, look) async {
    for (final name in _pages.keys) {
      await pumpGallery(
        tester,
        _at(_pages[name]!()),
        brightness: brightness,
        size: const Size(412, 2200),
      );
      await shoot(tester, 'campus-info-$name-long-$look');
    }
  });
}
