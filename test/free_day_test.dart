import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/campus_info/academic_dates.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/data/schedule/student_timetable.dart';
import 'package:ridge/features/campus_info/poster_piece.dart';
import 'package:ridge/features/schedule/free_day.dart';
import 'package:ridge/features/schedule/free_day_facts.dart';
import 'package:ridge/features/schedule/free_day_land.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'academic_year_fixture.dart';
import 'gallery/gallery.dart' show loadGalleryFonts;

AcademicDate _date(
  AcademicKind kind,
  String name,
  DateTime first, [
  DateTime? last,
]) => AcademicDate(kind: kind, name: name, first: first, last: last ?? first);

/// A made-up summer.
final _vacation = _date(
  AcademicKind.vacation,
  'Vacation',
  DateTime.utc(2026, 12, 19),
  DateTime.utc(2027, 2, 7),
);
final _newYear = _date(
  AcademicKind.holiday,
  'New Year’s Day',
  DateTime.utc(2027),
);
final _lectures = _date(
  AcademicKind.quarter,
  '1st quarter',
  DateTime.utc(2027, 2, 8),
  DateTime.utc(2027, 3, 19),
);
final _easter = _date(
  AcademicKind.vacation,
  '1st vacation',
  DateTime.utc(2027, 3, 20),
  DateTime.utc(2027, 3, 29),
);
final _summer = AcademicYear(terms: [_vacation, _newYear, _lectures, _easter]);

StudentEvent _lesson(String title, String day, [String hour = '09']) =>
    StudentEvent.fromJson({
      'desc1': title,
      'start': '${day}T$hour:00:00+02:00',
      'end': '${day}T$hour:45:00+02:00',
    }, calendar: 'Timetable PI');

class _Portal extends StudentPortal {
  _Portal({this.errors = const []});

  final List<String> errors;

  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) async =>
      CalendarFeed(
        events: [
          for (final event in [
            for (final day in ['2026-10-22', '2026-10-26']) ...[
              _lesson('CSC2002S/LEC', day),
              _lesson('INF2011S/LEC', day, '11'),
              _lesson('STA2004S/LEC', day, '14'),
            ],
            _lesson('CSC2002S/LEC', '2026-10-27'),
          ])
            if (!event.start!.isBefore(start) && event.start!.isBefore(end))
              event,
        ],
        errors: errors,
        calendars: const ['Timetable PI', 'Tests'],
      );
}

void main() {
  setUpAll(loadGalleryFonts);

  group('a day without anything on it says', () {
    final today = DateTime.utc(2026, 12, 28);

    FreeDayFacts facts(
      DateTime day, {
      AcademicYear? year,
      AcademicDate? special,
      StudentEvent? event,
      bool visitor = false,
      bool sure = false,
    }) => FreeDayFacts.of(
      day,
      today.add(const Duration(hours: 17)),
      year: year,
      special: special,
      event: event,
      visitor: visitor,
      sure: sure,
    );

    test('how long a vacation goes on', () {
      final now = facts(today, year: _summer, special: _vacation, sure: true);
      expect(now.title, 'Vacation');
      expect(now.line, 'Until 7 February');
      expect(now.count?.days, 42);
      expect(now.count?.words, 'days until lectures start');
      expect(now.count?.date, _lectures);
      expect(now.date, _newYear);
    });

    test('from which day it counts', () {
      final later = facts(
        DateTime.utc(2027, 2, 6),
        year: _summer,
        special: _vacation,
      );
      expect(later.count?.days, 2);
      expect(later.count?.words, 'days before lectures start');
      // The start of lectures stands in the count already.
      expect(later.date, _easter);

      final last = facts(
        DateTime.utc(2027, 2, 7),
        year: _summer,
        special: _vacation,
      );
      expect(last.count?.days, 1);
      expect(last.count?.words, 'day before lectures start');
    });

    test('which holiday it is', () {
      final named = facts(_newYear.first, year: _summer, special: _newYear);
      expect(named.title, 'New Year’s Day');
      expect(named.line, 'Public holiday');
      expect(named.count?.days, 38);

      final unnamed = _date(
        AcademicKind.holiday,
        'Public holiday',
        DateTime.utc(2027),
      );
      expect(facts(unnamed.first, special: unnamed).line, isEmpty);
    });

    test('that it is in the exams, and not that one is on', () {
      final exams = _date(
        AcademicKind.exams,
        'Exams',
        DateTime.utc(2026, 11, 2),
        DateTime.utc(2026, 11, 20),
      );
      final day = facts(
        DateTime.utc(2026, 11, 10),
        year: AcademicYear(terms: [exams, _lectures]),
        special: exams,
      );
      expect(day.title, 'Nothing scheduled');
      expect(day.line, 'Exams until 20 November');
      // Lectures are not what comes next for somebody who writes.
      expect(day.count, isNull);
    });

    test('that it is free only when that is sure', () {
      final day = DateTime.utc(2027, 2, 13);
      expect(facts(day, sure: true).title, 'A free day');
      expect(facts(day).title, 'Nothing scheduled');
      expect(facts(day).line, 'UCT lists no classes, tests or events.');
      // UCT was not asked.
      final own = facts(day, visitor: true);
      expect(own.title, 'Nothing planned');
      expect(own.line, isNot(contains('UCT')));
    });

    test('what comes next, once', () {
      final day = DateTime.utc(2027, 2, 13);
      final event = _lesson('CSC2002S/LEC', '2027-02-15');
      final busy = facts(day, year: _summer, event: event, sure: true);
      expect(busy.event, event);
      expect(busy.line, isEmpty);
      expect(busy.date, isNull);
      expect(facts(day, year: _summer).date, _easter);
    });

    test('nothing about dates that were not read', () {
      final day = facts(today);
      expect((day.count, day.date, day.special), (null, null, null));
    });
  });

  late CampusStore store;
  late ScheduleLink link;

  /// Thursday 22 October 2026, 07:30 in Cape Town, with three classes. There are
  /// three more on Monday and nothing in between, and Tuesday has a single one.
  Future<void> open(
    WidgetTester tester, {
    List<String> errors = const [],
    bool still = false,
    DateTime? day,
  }) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final portal = _Portal(errors: errors)..authenticated = true;
    final now = DateTime.utc(2026, 10, 22, 7, 30);
    final classes = StudentTimetable(
      portal,
      now: () => now.subtract(const Duration(hours: 2)),
    );
    await classes.open();
    final live = await academicYearLive();
    await tester.runAsync(live.openAcademicYear);
    final opened = store = CampusStore(
      await SharedPreferences.getInstance(),
      portal: portal,
      live: live,
    );
    final briefing = CampusBriefing(portal, classes: classes);
    final scroll = ScrollController();
    final clock = CampusClock()..value = now;
    final target = link = ScheduleLink();
    if (day != null) link.show(day);
    addTearDown(() {
      target.dispose();
      clock.dispose();
      scroll.dispose();
      briefing.dispose();
      classes.dispose();
      opened.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: ClockScope(clock: clock, child: child!),
        ),
        home: Scaffold(
          body: SchedulePage(
            store: store,
            briefing: briefing,
            scrollController: scroll,
            onSignIn: () {},
            link: link,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder date(int day) => find.byKey(ValueKey('calendar-day-2026-10-$day'));

  /// Where a layer of the land puts its pictures. They are recorded once, and
  /// then only moved.
  List<Offset> pictures(WidgetTester tester, int layer) {
    final found = <Offset>[];
    Offset? at;
    final land = find
        .descendant(
          of: find.byType(FreeDayLand),
          matching: find.byType(CustomPaint),
        )
        .at(layer);
    expect(
      tester.renderObject(land),
      paints..everything((method, arguments) {
        if (method == #translate) {
          at = Offset(arguments[0] as double, arguments[1] as double);
        } else if (method == #drawPicture) {
          found.add(at!);
        }
        return true;
      }),
    );
    return found;
  }

  /// None where there is no land.
  List<Offset> suns(WidgetTester tester) => pictures(tester, 0);
  List<Offset> land(WidgetTester tester) => pictures(tester, 1);

  testWidgets('the sun stands under the day, and only the sun moves', (
    tester,
  ) async {
    await open(tester);
    expect([...suns(tester), ...land(tester)], isEmpty);

    await tester.tap(date(24));
    await tester.pumpAndSettle();
    expect(find.text('A free day'), findsOneWidget);
    final saturday = suns(tester).single;
    expect(saturday.dx, closeTo(tester.getCenter(date(24)).dx, 1));
    final ground = land(tester);
    expect(ground, hasLength(2));

    // It does not set and rise again on the way to the next free day.
    await tester.tap(date(25));
    await tester.pump();
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      final sun = suns(tester).single;
      expect(sun.dx, greaterThanOrEqualTo(saturday.dx - .1));
      expect(sun.dy - saturday.dy, inInclusiveRange(-.1, 60));
      expect(land(tester), ground);
    }
    await tester.pumpAndSettle();
    final sunday = suns(tester).single;
    expect(sunday.dx, closeTo(tester.getCenter(date(25)).dx, 1));
    expect(sunday.dy, greaterThan(saturday.dy));
  });

  testWidgets('the land goes under with the finger, and comes back', (
    tester,
  ) async {
    await open(tester, day: DateTime.utc(2026, 10, 25));
    final rest = suns(tester).single;

    final finger = await tester.startGesture(const Offset(380, 500));
    await finger.moveBy(const Offset(-24, 0));
    var last = rest.dy - 1;
    for (var i = 0; i < 4; i++) {
      await finger.moveBy(const Offset(-30, 0));
      await tester.pump();
      final now = suns(tester).first.dy;
      expect(now, greaterThan(last));
      last = now;
    }
    // Not far enough for the next day.
    await finger.moveBy(const Offset(110, 0));
    await finger.up();
    await tester.pumpAndSettle();
    expect(suns(tester).single, rest);

    await tester.fling(
      find.byType(FreeDayCard).last,
      const Offset(-300, 0),
      1500,
    );
    await tester.pumpAndSettle();
    expect(find.text('Monday 26'), findsOneWidget);
    expect([...suns(tester), ...land(tester)], isEmpty);
  });

  testWidgets('without motion everything is there at once', (tester) async {
    await open(tester, still: true);
    await tester.tap(date(24));
    await tester.pump();
    final first = suns(tester).single, ground = land(tester);
    await tester.pumpAndSettle();
    expect(suns(tester).single, first);
    expect(land(tester), ground);
  });

  testWidgets('no land lies under a day that may have something on it', (
    tester,
  ) async {
    await open(tester, errors: ['Tests'], day: DateTime.utc(2026, 10, 24));
    expect(find.byType(FreeDayCard), findsNothing);
    expect([...suns(tester), ...land(tester)], isEmpty);
  });

  testWidgets('a filter hides things, and says so instead', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Filter, showing everything'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tests'));
    await tester.pumpAndSettle();
    expect(find.text('The filter is hiding 3 other things.'), findsOneWidget);
    expect(find.byType(FreeDayCard), findsNothing);
    expect([...suns(tester), ...land(tester)], isEmpty);

    await tester.tap(find.text('Show everything'));
    await tester.pumpAndSettle();
    expect(find.text('CSC2002S'), findsOneWidget);
  });

  testWidgets('the next class leads to its day', (tester) async {
    await open(tester, day: DateTime.utc(2026, 10, 21));
    final next = find.bySemanticsLabel(RegExp('CSC2002S, .* at 09:00'));
    expect(
      tester.getSemantics(next),
      matchesSemantics(
        label: 'CSC2002S, Thursday 22 October at 09:00',
        isButton: true,
        hasTapAction: true,
      ),
    );
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.byType(FreeDayCard), findsNothing);
  });

  testWidgets('a screen reader gets each line of the card as one', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(
          body: FreeDayCard(
            facts: FreeDayFacts.of(
              DateTime.utc(2026, 12, 28),
              DateTime.utc(2026, 12, 28, 17),
              year: _summer,
              special: _vacation,
              visitor: false,
              sure: true,
            ),
            now: DateTime.utc(2026, 12, 28, 17),
            onDates: (_) {},
            onNext: (_) {},
            onAdd: () {},
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.text('Vacation')),
      isSemantics(label: 'Vacation', isHeader: true),
    );
    expect(
      tester.getSemantics(find.text('42')),
      isSemantics(label: '42\ndays until lectures start\nMonday 8 February'),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp('New Year’s Day'))),
      isSemantics(
        label: 'New Year’s Day, Friday 1 January',
        isButton: true,
        hasTapAction: true,
      ),
    );
  });

  testWidgets('two holidays with one picture show it once', (tester) async {
    AcademicDate holiday(String name, int day) =>
        _date(AcademicKind.holiday, name, DateTime.utc(2026, 12, day));
    final christmas = holiday('Christmas Day', 25);
    Future<void> show(AcademicDate next) => tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(
          body: FreeDayCard(
            facts: FreeDayFacts(
              title: christmas.name,
              special: christmas,
              date: next,
            ),
            now: DateTime.utc(2026, 12, 25, 10),
            onDates: (_) {},
            onNext: (_) {},
          ),
        ),
      ),
    );
    await show(holiday('Day of Goodwill', 26));
    expect(find.byType(PosterPiece), findsOneWidget);
    await show(_newYear);
    expect(find.byType(PosterPiece), findsNWidgets(2));
  });

  testWidgets('something of their own goes on the day on show', (tester) async {
    await open(tester, day: DateTime.utc(2026, 10, 24));
    await tester.tap(find.text('Add an event or task'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find
          .descendant(
            of: find.byType(RidgeSheet),
            matching: find.byType(EditableText),
          )
          .first,
      'Hike',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to Saturday'));
    await tester.pumpAndSettle();
    expect(store.personal.entries.single.day, DateTime.utc(2026, 10, 24));
    // The day is not empty any more, and still quiet.
    expect(find.byType(FreeDayCard), findsNothing);
    expect(suns(tester), hasLength(1));
  });

  testWidgets('a quiet day has the land under what is on it', (tester) async {
    await open(tester, day: DateTime.utc(2026, 10, 27));
    expect(find.byType(FreeDayCard), findsNothing);
    final sun =
        tester.getTopLeft(find.byType(FreeDayLand)) + suns(tester).single;
    expect(tester.getRect(find.text('CSC2002S')).bottom, lessThan(sun.dy - 40));
    // Three classes are a day of their own.
    await tester.tap(date(26));
    await tester.pumpAndSettle();
    expect([...suns(tester), ...land(tester)], isEmpty);
  });
}
