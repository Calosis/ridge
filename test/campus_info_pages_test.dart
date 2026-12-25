import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/features/campus_info/academic_dates_page.dart';
import 'package:ridge/features/campus_info/campus_event_page.dart';
import 'package:ridge/features/campus_info/campus_events_page.dart';
import 'package:ridge/features/campus_info/campus_info_page.dart';
import 'package:ridge/features/campus_info/computer_labs_page.dart';
import 'package:ridge/features/campus_info/library_hours_page.dart';
import 'package:ridge/features/campus_info/poster_piece.dart';
import 'package:ridge/features/campus_info/reading_room.dart';
import 'package:ridge/features/campus_info/uct_files_page.dart';
import 'package:ridge/features/campus_info/wellness_page.dart';
import 'package:ridge/features/today/coming_kind.dart';
import 'package:ridge/features/today/today_facts.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/library_scene.dart';
import 'package:ridge/ui/landscape/scene_light.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_skeleton.dart';
import 'package:ridge/ui/ridge_viewer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/campus_info_fixtures.dart';
import 'support/test_pictures.dart';

void main() {
  late CampusStore store;
  late StoppedClock clock;

  /// What the first test has read, so that the others need not wait for it.
  final saved = LiveStorage.memory();

  /// A store that has read all sources at [now], a campus time.
  Future<void> load(
    WidgetTester tester, {
    DateTime? now,
    Map<String, http.Response Function()> instead = const {},
    bool libraryEvents = false,
  }) async {
    final at = now ?? campusInfoNow;
    SharedPreferences.setMockInitialValues({});
    clock = StoppedClock(at);
    await tester.runAsync(() async {
      store = CampusStore(
        await SharedPreferences.getInstance(),
        live: campusInfoLive(
          instead: instead,
          storage: instead.isEmpty ? saved : null,
          now: () => clock.value.subtract(const Duration(hours: 2)),
        ),
      );
      await readCampusInfo(
        store.live,
        libraryEvents: libraryEvents || instead.isEmpty,
      );
    });
    addTearDown(store.dispose);
  }

  Future<void> show(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(412, 2400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ClockScope(
        clock: clock,
        child: MaterialApp(theme: ridgeTheme(Brightness.light), home: page),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the front page leads to all of it', (tester) async {
    await load(tester);
    await show(tester, CampusInfoPage(store: store));
    expect(find.text('Libraries'), findsOneWidget);
    expect(find.text('Open until midnight'), findsOneWidget);
    expect(find.text('Botany’s open greenhouse'), findsOneWidget);
    expect(find.text('1st quarter'), findsOneWidget);
    expect(find.text('8 February to 19 March\u00a0· 6 weeks'), findsOneWidget);
    expect(find.text('3 days until the vacation'), findsOneWidget);
    for (final (action, title) in [
      ('All hours', 'Library hours'),
      ('All events', 'Events'),
      ('All dates', 'Academic dates'),
      ('Computer labs', 'Computer labs'),
      ('Wellness and gym', 'Wellness and gym'),
    ]) {
      await tester.ensureVisible(find.text(action));
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(find.text(title), findsWidgets, reason: action);
      expect(find.text('Rooms and services'), findsNothing, reason: action);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
  });

  test('the answer can be read on the wall at every minute', () {
    double light(Color color) => color.computeLuminance() + .05;
    for (final look in Brightness.values) {
      final colors = look == Brightness.dark
          ? RidgeColors.night
          : RidgeColors.day;
      for (final open in [true, false]) {
        for (var minute = 0; minute < 1440; minute++) {
          final wall = ReadingRoomPainter(
            SceneLight.at(DateTime.utc(2027, 5, 13, 0, minute), look),
            const [],
            open: open,
          ).wallTop;
          final a = light(wall),
              b = light(ReadingRoomHeader.inkOn(wall, colors));
          expect(a > b ? a / b : b / a, greaterThan(4.5), reason: '$minute');
        }
      }
    }
  });

  testWidgets('hours follow the chosen day and never guess', (tester) async {
    await load(tester);
    await show(tester, LibraryHoursPage(store: store));
    expect(find.text('Open until midnight'), findsOneWidget);
    expect(find.text('Open now'), findsOneWidget);
    expect(find.text('Until 22:00'), findsOneWidget, reason: 'for two');
    expect(find.text('By appointment'), findsOneWidget);
    expect(find.textContaining('Virtual'), findsNothing);

    Future<void> choose(String day) async {
      await tester.ensureVisible(find.text(day));
      await tester.pumpAndSettle();
      await tester.tap(find.text(day));
      await tester.pumpAndSettle();
    }

    await choose('Thu 25');
    expect(find.text('Thursday 25 March'), findsOneWidget);
    expect(find.text('08:30 to 12:30'), findsOneWidget, reason: 'for all');
    expect(find.textContaining('Until'), findsNothing);
    expect(find.text('Open until midnight'), findsOneWidget, reason: 'now');
    expect(
      find.text('Closed from Friday 26 to Monday 29 March'),
      findsOneWidget,
    );
    expect(
      find.text('Open again on Tuesday 30 March at 08:00.'),
      findsOneWidget,
    );

    await choose('Fri 26 to Mon 29, closed');
    expect(find.text('All closed'), findsOneWidget);
    expect(find.text('Friday 26 to Monday 29 March'), findsOneWidget);

    await choose('Tue 30');
    expect(find.text('No hours yet'), findsOneWidget);
  });

  testWidgets('each library is one button that says its hours', (tester) async {
    await load(tester);
    await show(tester, LibraryHoursPage(store: store));
    expect(
      tester.getSemantics(find.text('Health Sciences')),
      isSemantics(
        label: 'Mthatha Building Health Sciences Library, Open until 22:00',
        isButton: true,
        hasTapAction: true,
      ),
    );
    await tester.tap(find.text('Health Sciences'));
    await tester.pumpAndSettle();
    expect(
      find.text('Mthatha Building Health Sciences Library'),
      findsWidgets,
      reason: 'its own page has the full name',
    );
  });

  testWidgets('after closing time the next day is there, until it begins', (
    tester,
  ) async {
    await load(
      tester,
      now: vacationEvening,
      instead: {
        'api_hours_grid': () =>
            http.Response(libraryFeed(vacationPlaces()), 200),
      },
    );
    bool chosen(String day) =>
        tester.widget<RidgeChip>(find.widgetWithText(RidgeChip, day)).selected;
    await show(tester, LibraryHoursPage(store: store));
    expect(find.text('All closed'), findsOneWidget);
    expect(find.text('Open tomorrow from 08:30'), findsOneWidget);
    expect(chosen('Tomorrow'), isTrue);
    expect(find.text('Thursday 24 December'), findsOneWidget);
    expect(find.text('08:30 to 17:00'), findsOneWidget, reason: 'for seven');

    clock.value = DateTime.utc(2026, 12, 24, 0, 1);
    await tester.pumpAndSettle();
    expect(find.text('Open today from 08:30'), findsOneWidget);
    expect(chosen('Today'), isTrue);
    expect(find.text('Tomorrow'), findsNothing);
    expect(find.text('08:30 to 17:00'), findsOneWidget);

    clock.value = DateTime.utc(2026, 12, 24, 9);
    await tester.pumpAndSettle();
    expect(find.text('Open until 17:00'), findsOneWidget);
    expect(find.text('Open now'), findsOneWidget);
    expect(find.text('Opens later'), findsOneWidget);
  });

  testWidgets('a room that is still open does not open the library', (
    tester,
  ) async {
    await load(
      tester,
      now: roomsEvening,
      instead: {
        'api_hours_grid': () =>
            http.Response(libraryFeed(roomsEveningPlaces()), 200),
      },
    );
    const study = 'You can still study until midnight in 3 rooms.';
    await show(tester, CampusInfoPage(store: store));
    expect(find.text('Closed now'), findsOneWidget);
    expect(find.text(study), findsOneWidget);

    await show(tester, LibraryHoursPage(store: store));
    expect(find.text('Closed now'), findsNWidgets(2), reason: 'and its part');
    expect(find.text(study), findsOneWidget);
    expect(find.textContaining('Open until'), findsNothing);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Study rooms open now'), lessThan(top('Law 24/7 Study Room')));
    expect(top('Law 24/7 Study Room'), lessThan(top('Law Library')));
    expect(find.textContaining('Law 24/7'), findsOneWidget, reason: 'once');
    expect(find.text('In Main Library'), findsNWidgets(2));
    expect(
      tester.getSemantics(find.text('Law 24/7 Study Room')).label,
      'Law 24/7 Study Room, Open until midnight, In Nomvula Dube Law Library',
    );

    clock.value = DateTime.utc(2026, 12, 24, 0, 8);
    await tester.pumpAndSettle();
    expect(find.text('All closed'), findsOneWidget);
    expect(find.text('Open today from 08:30'), findsOneWidget);
    expect(find.text('Study rooms open now'), findsNothing);
    expect(find.text('08:30 to 12:30'), findsOneWidget, reason: 'for all');
  });

  testWidgets('an old copy says what was published, not what is open', (
    tester,
  ) async {
    await load(tester);
    clock.value = campusInfoNow.add(const Duration(days: 1, hours: 1));
    await show(
      tester,
      LibraryWeekPage(store: store, id: 1, name: 'Main Library'),
    );
    // The page asks again when it opens, and until then the copy is old.
    expect(find.textContaining('Open until'), findsNothing);
    expect(find.text('08:00 to midnight'), findsWidgets);
    expect(find.text('Today, from the last hours Ridge got'), findsOneWidget);
  });

  testWidgets('a library shows its weeks and the rooms inside it', (
    tester,
  ) async {
    await load(tester);
    await show(
      tester,
      LibraryWeekPage(store: store, id: 1, name: 'Main Library'),
    );
    expect(find.text('Open until midnight'), findsOneWidget);
    expect(find.text('Night Study Hall'), findsOneWidget);
    expect(find.text('This week'), findsOneWidget);
    expect(find.text('15 to 21 March'), findsOneWidget);
    expect(find.text('Today is Wednesday'), findsOneWidget);
    expect(find.text('Next week'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Thursday')),
      matchesSemantics(label: 'Thursday\n08:30 to 12:30'),
      reason: 'the day before the long weekend',
    );
  });

  testWidgets('without hours the page says why and points to UCT', (
    tester,
  ) async {
    await load(
      tester,
      instead: {'api_hours_grid': () => http.Response('<html>', 200)},
    );
    await show(tester, LibraryHoursPage(store: store));
    expect(find.text('Couldn’t load library hours'), findsOneWidget);
    expect(find.text('Open the official page'), findsOneWidget);
    expect(find.text('Main Library'), findsNothing);
  });

  testWidgets('events are filtered by UCT’s own kinds', (tester) async {
    await load(tester);
    await show(tester, CampusEventsPage(store: store));
    expect(find.text('March'), findsOneWidget);
    expect(find.text('Finding sources, fast'), findsOneWidget);
    expect(find.text('Student film week'), findsOneWidget);
    for (final event in store.live.events.value.valueOrNull!.events) {
      final piece = find.descendant(
        of: find.ancestor(
          of: find.text(event.title),
          matching: find.byType(RidgePress),
        ),
        matching: find.byType(PosterPiece),
      );
      expect(
        tester.widget<PosterPiece>(piece).poster.kind,
        comingKind(ComingEvent(event)),
        reason: '${event.title} has another poster on Home',
      );
    }

    await tester.tap(find.text('Libraries'));
    await tester.pumpAndSettle();
    expect(find.text('Finding sources, fast'), findsOneWidget);
    expect(find.text('Student film week'), findsNothing);
    expect(find.text('13:00 to 14:00, Training Room, Main Library'), findsOne);

    // UCT's own kinds are asked for only when one is chosen.
    final courses = find.text('Short courses and workshops');
    await tester.ensureVisible(courses);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(courses);
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(find.text('Contracts for engineers'), findsOneWidget);
    expect(find.text('First Aid, level 1'), findsOneWidget);
    expect(find.text('Student film week'), findsNothing);
    expect(find.text('Finding sources, fast'), findsNothing);
  });

  testWidgets('an event goes into the calendar once, and out again', (
    tester,
  ) async {
    await load(tester);
    final event = store.live.events.value.valueOrNull!.events[1];
    await tester.runAsync(() => store.live.feed(eventSource(event)).open());
    await show(
      tester,
      CampusEventPage(store: store, event: event),
      size: const Size(412, 892),
    );
    expect(find.text('17:30 to 19:00'), findsOneWidget);
    expect(find.text('Reserve a seat'), findsOneWidget);

    await tester.tap(find.text('Add to my calendar'));
    await tester.pumpAndSettle();
    final entry = store.personal.entries.single;
    expect(entry.title, event.title);
    expect(entry.day, DateTime.utc(2027, 3, 23));
    expect((entry.from, entry.to), (17 * 60 + 30, 19 * 60));
    expect(entry.place, startsWith('Lecture Theatre 2'));
    expect(find.text('Open in my calendar'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.personal.entries, isEmpty);
    expect(find.text('Add to my calendar'), findsOneWidget);
  });

  testWidgets('a week of evenings is added as a week', (tester) async {
    await load(
      tester,
      instead: {
        '/events/student-film-week': () => http.Response(
          eventPage(
            title: 'Student film week',
            sessions: [('Mon, 12 Apr 27 - Fri, 16 Apr 27', '19:00 - 21:00')],
          ),
          200,
        ),
      },
    );
    final event = store.live.events.value.valueOrNull!.events[3];
    await tester.runAsync(() => store.live.feed(eventSource(event)).open());
    await show(
      tester,
      CampusEventPage(store: store, event: event),
      size: const Size(412, 892),
    );
    expect(find.text('12 to 16 April'), findsOneWidget);
    await tester.tap(find.text('Add to my calendar'));
    await tester.pumpAndSettle();
    final entry = store.personal.entries.single;
    expect(entry.startsOn(DateTime.utc(2027, 4, 16)), isTrue);
    expect(entry.startsOn(DateTime.utc(2027, 4, 17)), isFalse);
  });

  testWidgets('an event that is over cannot be added', (tester) async {
    await load(tester);
    final event = store.live.events.value.valueOrNull!.events[1];
    await tester.runAsync(() => store.live.feed(eventSource(event)).open());
    clock.value = DateTime.utc(2027, 3, 23, 19);
    await show(tester, CampusEventPage(store: store, event: event));
    expect(find.text('This event is over'), findsOneWidget);
    expect(find.text('Add to my calendar'), findsNothing);
  });

  testWidgets('what has been running for years is never added in the past', (
    tester,
  ) async {
    const forum = (
      title: 'Monthly forum',
      address: '/events/forum',
      from: '9 April 2025',
      to: '7 December 2027',
      summary: '',
    );
    await load(
      tester,
      instead: {
        'all-events': () => http.Response(eventsPage([forum]), 200),
        '/events/forum': () => http.Response(eventPage(sessions: []), 200),
      },
      libraryEvents: true,
    );
    await show(tester, CampusEventsPage(store: store));
    expect(find.text('Already on'), findsOneWidget);
    // It is a series, so it isn't on until then.
    expect(
      find.bySemanticsLabel('Monthly forum, Tuesday 7 December, The last time'),
      findsOneWidget,
    );

    final event = store.live.events.value.valueOrNull!.events.single;
    await tester.runAsync(() => store.live.feed(eventSource(event)).open());
    await tester.pumpWidget(const SizedBox());
    await show(tester, CampusEventPage(store: store, event: event));
    expect(find.text('The last time'), findsOneWidget);
    expect(find.text('Add to my calendar'), findsNothing);
  });

  testWidgets('a series is its next time, an exhibition all of its weeks', (
    tester,
  ) async {
    FakeEvent event(String title, String from, String to, String summary) => (
      title: title,
      address: '/events/${title.toLowerCase().replaceAll(' ', '-')}',
      from: from,
      to: to,
      summary: summary,
    );
    await load(
      tester,
      instead: {
        'all-events': () => http.Response(
          eventsPage([
            event(
              'Ethics at lunchtime',
              '6 April 2027',
              '7 December 2027',
              'On the first Tuesday of every month.',
            ),
            event('Prints from the archive', '7 April 2027', '21 May 2027', ''),
            event('Counselling course', '9 April 2027', '12 November 2027', ''),
          ]),
          200,
        ),
        '/events/ethics': () => http.Response(eventPage(sessions: []), 200),
      },
      libraryEvents: true,
    );
    await show(tester, CampusEventsPage(store: store));
    expect(find.text('Repeats until December'), findsOneWidget);
    expect(find.text('Until Friday 21 May'), findsOneWidget);
    // Seven months, and UCT doesn't say what happens in them.
    expect(find.textContaining('12 November'), findsNothing);

    final series = store.live.events.value.valueOrNull!.events.first;
    await tester.runAsync(() => store.live.feed(eventSource(series)).open());
    await tester.pumpWidget(const SizedBox());
    await show(tester, CampusEventPage(store: store, event: series));
    expect(find.text('Tuesday'), findsOneWidget);
    expect(find.text('Repeats until 7 December'), findsOneWidget);
  });

  testWidgets('an event has its poster whole, and larger on a tap', (
    tester,
  ) async {
    await load(
      tester,
      instead: {
        '/events/': () => http.Response(
          eventPage(picture: '/sites/default/files/poster.png'),
          200,
        ),
      },
      libraryEvents: true,
    );
    final event = store.live.events.value.valueOrNull!.events.firstWhere(
      (event) => event.readable && !event.byLibraries,
    );
    final poster = await tester.runAsync(() => plainPicture(300, 420));
    await tester.runAsync(() => store.live.feed(eventSource(event)).open());
    debugNetworkImageHttpClientProvider = () => pictureClient(poster!);
    await show(tester, CampusEventPage(store: store, event: event));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    debugNetworkImageHttpClientProvider = null;

    final picture = find.bySemanticsLabel('Picture for ${event.title}');
    expect(picture, findsOneWidget);
    final size = tester.getSize(find.byType(RawImage));
    expect(size.height / size.width, closeTo(1.4, .02), reason: 'uncut');
    await tester.ensureVisible(picture);
    await tester.pumpAndSettle();
    await tester.tap(picture);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(RidgeViewer), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('both exam seasons stand in the year, in their quarters', (
    tester,
  ) async {
    await load(tester);
    await show(tester, AcademicDatesPage(store: store));
    double top(Finder finder) => tester.getTopLeft(finder).dy;
    final exams = find.text('Exams').evaluate().length;
    expect(exams, greaterThanOrEqualTo(3), reason: 'the filter and two rows');
    final second = find.text('Wed to Mon 8 November');
    expect(find.text('Wed to Mon 7 June'), findsOneWidget);
    expect(second, findsOneWidget);
    expect(top(second), greaterThan(top(find.text('4th quarter'))));
    expect(find.textContaining('Some dates are missing'), findsNothing);
  });

  testWidgets('the dates lead to the handbooks inside Ridge', (tester) async {
    await load(tester);
    await show(tester, AcademicDatesPage(store: store));
    final handbooks = find.text('UCT handbooks');
    await tester.scrollUntilVisible(
      handbooks,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(handbooks);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(UctFilesPage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a quarter says when some of its months are missing', (
    tester,
  ) async {
    await load(
      tester,
      instead: {
        'academic-calendar': () => http.Response.bytes(
          // UCT has only put up the first half of the year.
          utf8.encode(academicPage(academicMonths().take(4).toList())),
          200,
        ),
      },
    );
    await show(tester, AcademicDatesPage(store: store));
    expect(
      find.text(
        'Some dates are missing here. For exams, check UCT’s own calendar.',
      ),
      findsNWidgets(4),
      reason: 'in both quarters after June and the vacations beside them',
    );
    final exams = find.widgetWithText(RidgeChip, 'Exams');
    await tester.ensureVisible(exams);
    await tester.pumpAndSettle();
    await tester.tap(exams);
    await tester.pumpAndSettle();
    expect(find.text('2nd quarter'), findsNothing);
    expect(
      find.textContaining('Some dates are missing here'),
      findsOneWidget,
      reason: 'the exams in October are not among them',
    );
  });

  testWidgets('dates start today, and open at the one asked for', (
    tester,
  ) async {
    await load(tester);
    await show(tester, AcademicDatesPage(store: store));
    expect(find.text('Good Friday'), findsOneWidget);
    expect(find.text('Mid-year vacation'), findsOneWidget, reason: 'of 2027');
    await tester.tap(find.text('Earlier dates'));
    await tester.pumpAndSettle();
    expect(find.text('Mid-year vacation'), findsNWidgets(2));

    final holidays = find.widgetWithText(RidgeChip, 'Public holidays');
    await tester.ensureVisible(holidays);
    await tester.pumpAndSettle();
    await tester.tap(holidays);
    await tester.pumpAndSettle();
    expect(find.text('2nd quarter'), findsNothing);
    expect(find.text('Youth Day'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await show(
      tester,
      AcademicDatesPage(store: store, day: DateTime.utc(2027, 6, 16)),
      size: const Size(412, 700),
    );
    expect(find.text('Youth Day').hitTestable(), findsOneWidget);
  });

  testWidgets('after the last quarter the next year is shown by name', (
    tester,
  ) async {
    await load(tester, now: DateTime.utc(2026, 12, 22, 14));
    await show(tester, AcademicDatesPage(store: store));
    expect(find.text('Vacation'), findsOneWidget);
    expect(
      find.text('19 December to 7 February\u00a0· 7 weeks'),
      findsOneWidget,
    );
    expect(find.text('2027'), findsOneWidget, reason: 'over its dates');
    expect(find.text('2026'), findsNothing);
    expect(find.text('1st quarter'), findsOneWidget);
  });

  testWidgets('what happens in a quarter stands with it', (tester) async {
    await load(tester);
    await show(tester, AcademicDatesPage(store: store));
    double top(String text) => tester.getTopLeft(find.text(text).first).dy;
    expect(top('1st vacation'), lessThan(top('Good Friday')));
    expect(top('Good Friday'), lessThan(top('2nd quarter')));
    expect(top('2nd quarter'), lessThan(top('Last day of lectures')));
    expect(
      find.textContaining('10 weeks'),
      findsWidgets,
      reason: 'of the 2nd quarter',
    );
  });

  testWidgets('a long event has its parts to open, and a deadline is open', (
    tester,
  ) async {
    await load(
      tester,
      instead: {
        '/events/contracts-for-engineers': () => http.Response.bytes(
          utf8.encode(
            eventPage(
              title: 'Contracts for engineers',
              practical:
                  '<p>Applications close: <strong>Friday 26 March 2027.'
                  '</strong></p>',
              body: longEventBody,
            ),
          ),
          200,
        ),
      },
    );
    final event = store.live.events.value.valueOrNull!.events.firstWhere(
      (event) => event.title == 'Contracts for engineers',
    );
    await tester.runAsync(() => store.live.feed(eventSource(event)).open());
    await show(tester, CampusEventPage(store: store, event: event));
    expect(find.text('Applications close'), findsOneWidget);
    expect(find.text('Friday 26 March 2027'), findsOneWidget);
    expect(
      find.textContaining('You will be asked for', findRichText: true),
      findsOneWidget,
      reason: 'the way to apply has a last day',
    );
    expect(find.text('All materials and tools').hitTestable(), findsNothing);
    await tester.ensureVisible(find.text('What you get'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('What you get'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('All materials and tools', findRichText: true),
      findsWidgets,
    );
  });

  testWidgets('dates of one page still show without the other', (tester) async {
    await load(
      tester,
      instead: {'academic-calendar': () => http.Response('', 503)},
    );
    await show(tester, AcademicDatesPage(store: store));
    expect(find.text('2nd quarter'), findsWidgets);
    expect(find.text('Good Friday'), findsNothing);
    final missing = find.text('Couldn’t load exam dates and holidays');
    expect(missing, findsOneWidget);
    expect(
      tester.getTopLeft(missing).dy,
      lessThan(tester.getTopLeft(find.text('2nd quarter').first).dy),
      reason: 'a quarter without exams is not to be believed',
    );

    final exams = find.widgetWithText(RidgeChip, 'Exams');
    await tester.ensureVisible(exams);
    await tester.pumpAndSettle();
    await tester.tap(exams);
    await tester.pumpAndSettle();
    expect(find.text('2nd quarter'), findsNothing);
    expect(missing, findsOneWidget);
    expect(find.text('No dates ahead'), findsNothing);
  });

  testWidgets('no quarter looks empty while its dates are still loading', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    clock = StoppedClock(campusInfoNow);
    late CampusStore half;
    await tester.runAsync(() async {
      half = CampusStore(
        await SharedPreferences.getInstance(),
        live: campusInfoLive(),
      );
      await half.live.terms.open();
    });
    tester.view.physicalSize = const Size(412, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ClockScope(
        clock: clock,
        child: MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: AcademicDatesPage(store: half),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.textContaining('until the vacation', findRichText: true),
      findsOneWidget,
      reason: 'the answer at the top is known already',
    );
    expect(find.byType(RidgeLoadingCards), findsOneWidget);
    expect(find.text('2nd quarter'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    half.dispose();
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('without either page it is said once, and both are asked again', (
    tester,
  ) async {
    var answers = false;
    var asked = 0;
    await load(
      tester,
      instead: {
        for (final source in [termsSource, academicDaysSource])
          '${source.uri}': () {
            asked++;
            if (!answers) return http.Response('', 503);
            return http.Response.bytes(
              utf8.encode(source == termsSource ? termsPage() : academicPage()),
              200,
            );
          },
      },
    );
    await show(tester, AcademicDatesPage(store: store));
    expect(find.textContaining('Couldn’t load'), findsOneWidget);
    expect(find.text('2nd quarter'), findsNothing);

    answers = true;
    asked = 0;
    await tester.tap(find.text('Try again'));
    // A page is read off the main thread, which takes real time.
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('Good Friday').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(asked, 2);
    expect(find.textContaining('Couldn’t load'), findsNothing);
    expect(find.text('Good Friday'), findsOneWidget);
  });

  testWidgets('a closed service point gives no hours', (tester) async {
    await load(tester);
    await show(tester, WellnessPage(store: store));
    expect(
      find.textContaining('Temporarily closed', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('08h30–17h00'), findsNothing);
    expect(find.text('06:00 to 20:00'), findsOneWidget);
    expect(find.byTooltip('Directions to Science Building'), findsOne);
  });

  testWidgets('service points with the same hours stand there together', (
    tester,
  ) async {
    await load(tester);
    await show(tester, WellnessPage(store: store));
    expect(find.text('08:30 to 16:30'), findsNWidgets(2), reason: 'two sets');
    expect(find.text('Monday and Tuesday'), findsOneWidget);
    expect(find.textContaining('Open'), findsNothing, reason: 'only usual');
    for (final (name, said) in [
      ('Science Building', 'Monday to Friday 08:30 to 16:30'),
      ('Students’ Union', 'Monday and Tuesday 08:30 to 16:30'),
      ('Sports Clinic', 'Temporarily closed'),
    ]) {
      final label = tester.getSemantics(find.text(name)).label;
      expect(label, startsWith(name));
      expect(label, endsWith(said));
    }
  });

  testWidgets('labs with the same hours share a card', (tester) async {
    await load(tester);
    await show(tester, ComputerLabsPage(store: store));
    await tester.tap(find.text('Residence labs'));
    await tester.pumpAndSettle();
    expect(find.text('Kopano, Baobab'), findsOneWidget);
    expect(find.text('Labs are open 24 hours'), findsOneWidget);
    expect(find.text('10:00 to midnight'), findsOneWidget);
    expect(find.text('Weekends and public holidays'), findsOneWidget);
  });

  testWidgets('opens the library a place on the map certainly is', (
    tester,
  ) async {
    await load(tester);
    late BuildContext at;
    await show(
      tester,
      Builder(
        builder: (context) {
          at = context;
          return const SizedBox();
        },
      ),
    );
    openLibraryHours(at, store, name: 'Law Library');
    await tester.pumpAndSettle();
    expect(find.text('Law Night Room'), findsOneWidget);
    expect(find.byType(LibraryHoursPage), findsNothing);

    openLibraryHours(at, store, name: 'Library');
    await tester.pumpAndSettle();
    expect(find.byType(LibraryHoursPage), findsOneWidget);
  });

  testWidgets('a handbook is fetched when it is opened, and not before', (
    tester,
  ) async {
    await load(tester);
    await show(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => openHandbooks(context, store),
          child: const Text('Go'),
        ),
      ),
    );
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(find.text('Faculty handbooks'), findsOneWidget);
    expect(find.byType(RidgeViewer), findsNothing);

    await tester.tap(find.text('Example Science'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<RidgeViewer>(find.byType(RidgeViewer)).title,
      'Example Science',
    );
  });
}
