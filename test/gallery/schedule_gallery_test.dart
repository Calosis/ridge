import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/calendar_reminders.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/core/course_names.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/exams/exam_sync.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/data/schedule/schedule_calendar.dart';
import 'package:ridge/data/schedule/student_timetable.dart';
import 'package:ridge/features/schedule/schedule_event_sheet.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_navigation.dart';
import 'package:ridge/ui/ridge_date_picker.dart';
import 'package:ridge/ui/ridge_time_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../academic_year_fixture.dart';
import 'gallery.dart';

/// Synthetic timetable. Venues are real UCT buildings; nothing here belongs to
/// a student.
StudentEvent lesson(
  String code,
  String kind,
  int day,
  String from,
  String to, {
  String venue = '',
  String teacher = '',
  String notes = '',
}) => StudentEvent.fromJson({
  'desc1': '$code/$kind',
  'desc2': code,
  'desc3': notes.isEmpty ? kind : notes,
  'locationDescription': venue,
  'teacherName': teacher,
  'start': '2026-10-${day}T$from:00+02:00',
  'end': '2026-10-${day}T$to:00+02:00',
}, calendar: 'Timetable PI');

final _week = [
  lesson('CSC2002S', 'LEC', 19, '09:00', '09:45', venue: 'Leslie Social 2A'),
  lesson('STA2020S', 'LEC', 19, '11:00', '11:45', venue: 'New Science LT 1'),
  lesson('INF2011S', 'WKS', 20, '14:00', '16:00', venue: 'ScienceLab 3'),
  lesson('CSC2002S', 'LEC', 21, '08:00', '08:45', venue: 'Menzies 10'),
  lesson(
    'CSC2042S',
    'LEC',
    21,
    '10:00',
    '10:45',
    venue: 'New Science Lecture Theatre, Level 2',
    teacher: 'Dr N. Example',
  ),
  lesson('INF2011S', 'TUT', 21, '11:00', '11:45', venue: 'Leslie Social 2B'),
  lesson('STA2020S', 'PRAC', 21, '14:00', '16:00', venue: 'PD Hahn 5'),
  lesson('CSC2002S', 'LEC', 22, '09:00', '09:45', venue: 'Leslie Social 2A'),
  lesson('STA2020S', 'TUT', 22, '10:00', '11:30'),
  lesson('INF2011S', 'TUT', 22, '10:45', '12:00', venue: 'Leslie Social 2B'),
  lesson(
    'CSC2042S',
    'LAB',
    22,
    '14:00',
    '17:00',
    venue: 'Computer Science 302',
  ),
  StudentEvent.fromJson({
    'desc1': 'Research open day',
    'isAllDay': true,
    'locationDescription': 'Sarah Baartman Hall',
    'start': '2026-10-22T00:00:00+02:00',
    'end': '2026-10-23T00:00:00+02:00',
  }, calendar: 'Events'),
  StudentEvent.fromJson({
    'desc1': 'STA2020S Class Test 2',
    'locationDescription': 'Beattie 114',
    'start': '2026-10-23T13:00:00+02:00',
    'end': '2026-10-23T14:00:00+02:00',
  }, calendar: 'Tests'),
];

/// What a student might add between UCT's classes.
final _own = [
  PersonalEntry(
    id: 'shift',
    title: 'Shift at the bookshop',
    day: DateTime.utc(2026, 10, 21),
    from: 17 * 60,
    to: 20 * 60 + 30,
    kind: PersonalKind.work,
    place: 'Main Road, Rondebosch',
    repeat: WeeklyRepeat(
      weekdays: const [DateTime.wednesday],
      until: DateTime.utc(2026, 11, 25),
    ),
  ),
  PersonalEntry(
    id: 'group',
    title: 'Project group',
    day: DateTime.utc(2026, 10, 22),
    from: 13 * 60,
    to: 14 * 60 + 30,
    kind: PersonalKind.study,
    place: 'Jagger Reading Room',
    courseCode: 'INF2011S',
  ),
  PersonalEntry(
    id: 'hockey',
    title: 'Hockey practice',
    day: DateTime.utc(2026, 10, 23),
    from: 17 * 60 + 30,
    to: 19 * 60,
    kind: PersonalKind.sport,
    place: 'Green Mile',
  ),
  PersonalEntry(
    id: 'birthday',
    title: 'Mom’s birthday',
    day: DateTime.utc(2026, 10, 23),
  ),
  PersonalEntry(
    id: 'night',
    title: 'Night shift',
    day: DateTime.utc(2026, 10, 24),
    from: 22 * 60,
    to: 30 * 60,
    kind: PersonalKind.work,
  ),
];

const _names = {
  'CSC2002S': 'Parallel and Concurrent Programming',
  'CSC2042S': 'AI: Machine Learning',
  'INF2011S': 'Systems Analysis and Design',
  'STA2020S': 'Applied Statistics',
};

StudentEvent _exam(
  String code,
  String subject,
  int day, {
  int month = 11,
}) => StudentEvent.fromJson({
  'description1': '$code Exam',
  'description2': '$code Paper 1',
  'description3':
      '$subject\nReading time: 0hrs 15min\nWriting time: 2hrs\nTotal duration: 2hrs 15min\nSports Centre Hall 2\nSeat#: 214',
  'courseCode': code,
  'start': '2026-$month-${day.toString().padLeft(2, '0')}T09:00:00+02:00',
  'end': '2026-$month-${day.toString().padLeft(2, '0')}T11:15:00+02:00',
}, calendar: 'Examinations');

/// A series that UCT gives no venue for: three lectures a week.
List<StudentEvent> _open({String wednesday = ''}) => [
  for (final (day, venue) in [
    (19, ''),
    (21, wednesday),
    (23, ''),
    (26, ''),
    (28, wednesday),
    (30, ''),
  ])
    lesson('CSC2042S', 'LEC', day, '10:00', '10:45', venue: venue),
  for (final event in _week)
    if (event.courseCode != 'CSC2042S') event,
];

class _Portal extends StudentPortal {
  _Portal({this.error, this.pending = false, List<StudentEvent>? classes})
    : classes = classes ?? _week;

  final String? error;

  /// What UCT lists.
  List<StudentEvent> classes;
  final bool pending;

  /// Someone who signed in here before.
  StudentSession? state;

  @override
  StudentSession get session => state ?? super.session;
  @override
  String? get account =>
      state == null && !authenticated ? super.account : '1001';
  @override
  bool get offline => state == StudentSession.unconfirmed;

  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) {
    if (pending) return Completer<CalendarFeed>().future;
    return Future.value(
      CalendarFeed(
        events: classes
            .where((e) => !e.start!.isBefore(start) && e.start!.isBefore(end))
            .toList(),
        errors: [?error],
        calendars: {for (final event in _week) event.calendar}.toList(),
      ),
    );
  }
}

void main() {
  setUpAll(loadGalleryFonts);

  Future<void> show(
    WidgetTester tester,
    Brightness brightness, {
    DateTime? now,
    Size size = phone,
    double textScale = 1,
    bool signedIn = true,
    bool exams = true,
    DateTime? checked,
    _Portal? source,
    bool settle = true,
    List<PersonalEntry> own = const [],
    ClassVenue? venue,
    Map<String, String> names = const {},
    StudentSession? state,
    EdgeInsets insets = const EdgeInsets.only(top: 36, bottom: 24),
  }) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    FlutterSecureStorage.setMockInitialValues({});
    final portal = (source ?? _Portal())
      ..authenticated = signedIn || state != null;
    if (exams) {
      portal.updateExams([
        _exam('CSC2002S', 'Computer Science 2002', 2),
        _exam('STA2020S', 'Applied Statistics', 6),
        _exam('INF2011S', 'Systems Analysis and Design', 11),
      ]);
    }
    final at = now ?? DateTime.utc(2026, 10, 21, 10, 18);
    if (exams) {
      portal.examsUpdated =
          checked ?? at.subtract(const Duration(hours: 2, minutes: 4));
    }
    final store = CampusStore(
      preferences,
      portal: portal,
      live: await academicYearLive(),
      now: () => at.subtract(const Duration(hours: 2)),
    );
    if (own.isNotEmpty) await store.personal.saveEntries(own);
    if (venue != null) await store.personal.placeClass(venue);
    store.content.positions = {
      for (final name in const ['Snape Building', 'New Science Building'])
        name: CampusPosition.fromJson(name, {
          'desc': name,
          'latitude': '-33.957',
          'longitude': '18.461',
        }),
    };
    CourseNames.instance.fromAmathuba(names);
    addTearDown(CourseNames.instance.clear);
    final instant = at.subtract(const Duration(hours: 2));
    if (state == StudentSession.unconfirmed) {
      // What the phone kept from the day before.
      final before = StudentTimetable(
        _Portal()
          ..authenticated = true
          ..state = StudentSession.active,
        now: () => instant.subtract(const Duration(hours: 26)),
      );
      await before.fetch(ScheduleCalendar.weekOf(at));
      await before.open();
      before.dispose();
    }
    if (state != null) {
      portal
        ..authenticated = false
        ..state = state;
    }
    final classes = store.classes;
    await classes.open();
    final briefing = CampusBriefing(portal, classes: classes);
    final sync = ExamSync(portal, () => throw StateError('Not requested'));
    final reminders = CalendarReminders(preferences, briefing);
    final clock = CampusClock()..value = at;
    final scroll = ScrollController();
    addTearDown(() {
      clock.dispose();
      scroll.dispose();
      reminders.dispose();
      sync.dispose();
      briefing.dispose();
      store.dispose();
    });
    await pumpGallery(
      tester,
      Scaffold(
        body: RidgeDockLayout(
          index: 1,
          onSelect: (_) {},
          onSearch: () {},
          child: SchedulePage(
            store: store,
            briefing: briefing,
            examSync: sync,
            reminders: reminders,
            scrollController: scroll,
            onSignIn: () {},
          ),
        ),
      ),
      brightness: brightness,
      size: size,
      insets: insets,
      textScale: textScale,
      settle: settle,
      builder: (context, child) => ClockScope(
        clock: clock,
        child: RidgeSkyScope(
          weather: CampusWeatherKind.clear,
          campusLight: true,
          child: child!,
        ),
      ),
    );
  }

  /// Turns, folds or unfolds the device under the open page.
  Future<void> turn(
    WidgetTester tester,
    Size size, {
    EdgeInsets? insets,
  }) async {
    tester.view.physicalSize = size * 2;
    if (insets != null) {
      final padding = FakeViewPadding(
        left: insets.left * 2,
        top: insets.top * 2,
        right: insets.right * 2,
        bottom: insets.bottom * 2,
      );
      tester.view.padding = padding;
      tester.view.viewPadding = padding;
    }
    await tester.pumpAndSettle();
  }

  Finder day(int number) =>
      find.byKey(ValueKey('calendar-day-2026-10-$number'));

  galleryTest('a day under way', (tester, brightness, look) async {
    await show(tester, brightness);
    expect(find.textContaining('Now · 27 min left'), findsOneWidget);
    await shoot(tester, 'schedule-today-$look');

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -420));
    await tester.pumpAndSettle();
    await shoot(tester, 'schedule-today-scrolled-$look');
  });

  galleryTest('between classes and after them', (
    tester,
    brightness,
    look,
  ) async {
    await show(tester, brightness, now: DateTime.utc(2026, 10, 21, 12, 30));
    expect(find.text('Free until 14:00'), findsOneWidget);
    await shoot(tester, 'schedule-gap-$look');
  });

  galleryTest('a finished day', (tester, brightness, look) async {
    await show(tester, brightness, now: DateTime.utc(2026, 10, 21, 18));
    expect(find.text('Done for today'), findsOneWidget);
    await shoot(tester, 'schedule-done-$look');
  });

  galleryTest('overlaps, all day and swiping', (
    tester,
    brightness,
    look,
  ) async {
    await show(tester, brightness);
    await tester.tap(day(22));
    await tester.pumpAndSettle();
    expect(find.text('Tomorrow'), findsOneWidget);
    await shoot(tester, 'schedule-overlap-$look');

    final gesture = await tester.startGesture(const Offset(330, 600));
    await gesture.moveBy(const Offset(-30, 0));
    await gesture.moveBy(const Offset(-130, 0));
    await tester.pump();
    await shoot(tester, 'schedule-swiping-$look');
    await gesture.moveBy(const Offset(-80, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Friday 23'), findsOneWidget);
    await shoot(tester, 'schedule-friday-$look');

    await tester.tap(day(25));
    await tester.pumpAndSettle();
    expect(find.text('A free day'), findsWidgets);
    await shoot(tester, 'schedule-free-$look');
  });

  galleryTest('event sheet and filter', (tester, brightness, look) async {
    await show(tester, brightness);
    await tester.tap(find.text('CSC2042S'));
    await tester.pumpAndSettle();
    await shoot(tester, 'schedule-sheet-$look');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Filter, showing everything'));
    await tester.pumpAndSettle();
    await shoot(tester, 'schedule-filter-$look');
    await tester.tap(find.text('Tests'));
    await tester.pumpAndSettle();
    await shoot(tester, 'schedule-filtered-$look');
  });

  // Venues of the student's own

  final lecture = _open()[1];
  ClassVenue written(String name) =>
      ClassVenue.forClass(ClassKey.of(lecture)!, id: 'venue', name: name);

  Future<void> openLecture(WidgetTester tester) async {
    final row = find.textContaining('AI: Machine Learning').hitTestable();
    if (row.evaluate().isEmpty) {
      await tester.dragUntilVisible(
        row,
        find.byType(CustomScrollView).first,
        const Offset(0, -120),
      );
      await tester.pumpAndSettle();
    }
    await tester.tap(row.first);
    await tester.pumpAndSettle();
  }

  for (final (device, size, scale) in const [
    ('phone', phone, 1.0),
    ('small', Size(320, 640), 1.0),
    ('large', Size(360, 780), 2.0),
  ]) {
    galleryTest('a venue of their own on $device', (
      tester,
      brightness,
      look,
    ) async {
      Future<void> open(_Portal source, [ClassVenue? venue]) => show(
        tester,
        brightness,
        source: source,
        venue: venue,
        names: _names,
        size: size,
        textScale: scale,
        now: DateTime.utc(2026, 10, 21, 7, 20),
      );
      Future<void> picture(String name) =>
          shoot(tester, 'venue-$name-$device-$look');

      await open(_Portal(classes: _open()));
      await picture('0-list');
      await openLecture(tester);
      await picture('1-sheet');
      await tester.tap(find.text('Add venue'));
      await tester.pumpAndSettle();
      await picture('2-form');
      await tester.enterText(find.byType(EditableText), 'Snape');
      await tester.pumpAndSettle();
      await picture('3-typed');
      await tester.enterText(find.byType(EditableText), 'LT 2');
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(RidgeButton),
          matching: find.text('Add venue'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Venue added'), findsOneWidget);
      await picture('4-added');
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      await openLecture(tester);
      expect(find.text('You added this'), findsOneWidget);
      await picture('5-own');
      await tester.tap(find.text('Change').first);
      await tester.pumpAndSettle();
      await picture('6-change');
      await tester.pumpWidget(const SizedBox());

      await open(
        _Portal(classes: _open(wednesday: 'New Science LT 3')),
        written('LT 2'),
      );
      await openLecture(tester);
      await picture('7-uct');
      await tester.ensureVisible(find.text('Keep mine'));
      await tester.tap(find.text('Keep mine'));
      await tester.pumpAndSettle();
      await picture('8-kept');
      await tester.ensureVisible(find.text('Use UCT’s'));
      await tester.tap(find.text('Use UCT’s'));
      await tester.pumpAndSettle();
      expect(find.text('You added LT 2'), findsOneWidget);
      await picture('9-told');
    });
  }

  galleryTest('a venue of their own on a tablet', (
    tester,
    brightness,
    look,
  ) async {
    await show(
      tester,
      brightness,
      size: const Size(800, 1100),
      source: _Portal(classes: _open()),
      names: _names,
      now: DateTime.utc(2026, 10, 21, 7, 20),
    );
    await openLecture(tester);
    await shoot(tester, 'venue-tablet-$look');
    await tester.tap(find.text('Add venue'));
    await tester.pumpAndSettle();
    await shoot(tester, 'venue-tablet-form-$look');
    await tester.enterText(find.byType(EditableText), 'LT 2');
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(RidgeButton),
        matching: find.text('Add venue'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('You added this'), findsOneWidget);
    await shoot(tester, 'venue-tablet-added-$look');
  });

  galleryTest('exams in the week', (tester, brightness, look) async {
    await show(
      tester,
      brightness,
      now: DateTime.utc(2026, 11, 1, 16),
      checked: DateTime.utc(2026, 10, 29, 8),
    );
    await tester.tap(find.byKey(const ValueKey('calendar-day-2026-10-31')));
    await tester.pumpAndSettle();
    await shoot(tester, 'schedule-stale-exams-$look');
  });

  galleryTest('an exam day', (tester, brightness, look) async {
    await show(tester, brightness, now: DateTime.utc(2026, 11, 2, 7, 40));
    await shoot(tester, 'schedule-exam-day-$look');
  });

  galleryTest('entries of their own', (tester, brightness, look) async {
    await show(tester, brightness, own: _own, names: _names);
    expect(find.text('AI: Machine Learning'), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await shoot(tester, 'schedule-own-$look');
    for (final (number, name) in const [
      (22, 'overlap'),
      (23, 'allday'),
      (25, 'carried'),
    ]) {
      await tester.tap(day(number));
      await tester.pumpAndSettle();
      await shoot(tester, 'schedule-own-$name-$look');
    }
    await tester.tap(find.byTooltip('Add to your calendar'));
    await tester.pumpAndSettle();
    await shoot(tester, 'schedule-add-$look');
    await tester.pumpWidget(const SizedBox());

    for (final (hour, name) in const [(16, 'next'), (18, 'now')]) {
      await show(
        tester,
        brightness,
        own: _own,
        names: _names,
        now: DateTime.utc(2026, 10, 21, hour, 20),
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pumpAndSettle();
      await shoot(tester, 'schedule-own-$name-$look');
      await tester.pumpWidget(const SizedBox());
    }
  });

  galleryTest('adding and opening on a tablet', (
    tester,
    brightness,
    look,
  ) async {
    await show(tester, brightness, size: tablet, own: _own, names: _names);
    await turn(tester, const Size(1280, 800));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    final column = tester.getRect(
      find.byKey(const ValueKey('schedule-slots-5')),
    );
    await tester.tapAt(Offset(column.center.dx, 420));
    await tester.pump(const Duration(milliseconds: 90));
    await shoot(tester, 'schedule-slot-$look');
    await tester.pumpAndSettle();
    await shoot(tester, 'schedule-slot-sheet-$look');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    // The entry in the panel beside the day.
    await turn(tester, const Size(673, 841));
    await tester.tap(day(23));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Hockey practice'));
    await tester.pumpAndSettle();
    expect(find.byType(EventPanel), findsOneWidget);
    await shoot(tester, 'schedule-own-panel-$look');
  });

  galleryTest('holidays, vacations and exams', (
    tester,
    brightness,
    look,
  ) async {
    // Thursday 24 September is Heritage Day.
    final holiday = DateTime.utc(2026, 9, 24, 9, 30);
    await show(tester, brightness, now: holiday, exams: false);
    await shoot(tester, 'schedule-holiday-$look');
    await tester.pumpWidget(const SizedBox());
    await show(tester, brightness, now: holiday, size: tablet, exams: false);
    await shoot(tester, 'schedule-holiday-tablet-$look');
    await tester.pumpWidget(const SizedBox());
    await show(
      tester,
      brightness,
      now: DateTime.utc(2026, 9, 1, 9, 30),
      signedIn: false,
      exams: false,
    );
    await shoot(tester, 'schedule-vacation-$look');
  });

  galleryTest('most of the year, without exams', (
    tester,
    brightness,
    look,
  ) async {
    await show(tester, brightness, exams: false);
    await shoot(tester, 'schedule-no-exams-$look');
    await tester.pumpWidget(const SizedBox());
    final tablet = galleryDevices['tablet-side']!;
    await show(
      tester,
      brightness,
      exams: false,
      size: tablet.size,
      insets: tablet.insets,
    );
    await shoot(tester, 'schedule-no-exams-tablet-$look');
  });

  galleryTest('visitor, loading and failed', (tester, brightness, look) async {
    await show(tester, brightness, signedIn: false, exams: false);
    expect(find.textContaining('UCT lists no'), findsNothing);
    await shoot(tester, 'schedule-visitor-$look');
    await tester.pumpWidget(const SizedBox());

    await show(tester, brightness, signedIn: false, exams: false, own: _own);
    await shoot(tester, 'schedule-visitor-own-$look');
    await tester.pumpWidget(const SizedBox());

    // Signed in before, and no longer.
    await show(tester, brightness, state: StudentSession.ended, own: _own);
    await shoot(tester, 'schedule-ended-$look');
    await tester.pumpWidget(const SizedBox());

    // Signed in, with no connection since Ridge started.
    await show(
      tester,
      brightness,
      state: StudentSession.unconfirmed,
      own: _own,
    );
    await shoot(tester, 'schedule-offline-$look');
    await tester.pumpWidget(const SizedBox());

    await show(
      tester,
      brightness,
      source: _Portal(pending: true),
      settle: false,
    );
    await shoot(tester, 'schedule-loading-$look');
    await tester.pumpWidget(const SizedBox());

    await show(
      tester,
      brightness,
      source: _Portal(error: 'Couldn’t load Tests.'),
    );
    await shoot(tester, 'schedule-partial-$look');
    await tester.tap(day(24));
    await tester.pumpAndSettle();
    await shoot(tester, 'schedule-failed-$look');
  });

  for (final MapEntry(key: device, value: spec) in galleryDevices.entries) {
    galleryTest('every state on $device', (tester, brightness, look) async {
      Future<void> open({DateTime? now, _Portal? source, bool? signedIn}) =>
          show(
            tester,
            brightness,
            now: now,
            source: source,
            signedIn: signedIn ?? true,
            exams: signedIn ?? true,
            own: signedIn ?? true ? _own : const [],
            names: _names,
            size: spec.size,
            insets: spec.insets,
            textScale: spec.text,
          );

      await open();
      await shoot(tester, 'schedule-$device-$look');
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      await shoot(tester, 'schedule-$device-scrolled-$look');
      await tester.tap(day(22));
      await tester.pumpAndSettle();
      await shoot(tester, 'schedule-$device-overlap-$look');
      await tester.tap(day(24));
      await tester.pumpAndSettle();
      await shoot(tester, 'schedule-$device-free-$look');
      await tester.pumpWidget(const SizedBox());

      await open(now: DateTime.utc(2026, 11, 2, 7, 40));
      await shoot(tester, 'schedule-$device-exam-$look');
      await tester.pumpWidget(const SizedBox());

      await open(source: _Portal(error: 'Couldn’t load Tests.'));
      await shoot(tester, 'schedule-$device-partial-$look');
      await tester.pumpWidget(const SizedBox());

      await open(signedIn: false);
      await shoot(tester, 'schedule-$device-visitor-$look');
    });
  }

  galleryTest('turning keeps the day and what is open', (
    tester,
    brightness,
    look,
  ) async {
    await show(tester, brightness, size: tablet);
    await turn(tester, const Size(673, 841));
    await tester.tap(day(22));
    await tester.pumpAndSettle();
    // Chosen in the panel, not merely the next class.
    final lab = find.byKey(
      ValueKey('schedule-row-CSC2042S/LAB-${DateTime.utc(2026, 10, 22, 12)}'),
    );
    // Above the dock, as a thumb would bring it.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -220));
    await tester.pumpAndSettle();
    await tester.tap(lab);
    await tester.pumpAndSettle();
    expect(find.byType(RidgeSheet), findsNothing);
    expect(find.byType(EventPanel), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(EventPanel),
        matching: find.text('Computer Science 302'),
      ),
      findsOneWidget,
    );
    await shoot(tester, 'schedule-turn-panel-$look');

    // Folded: the same event, as a sheet.
    await turn(tester, phone);
    expect(find.byType(EventPanel), findsNothing);
    expect(
      find.descendant(
        of: find.byType(RidgeSheet),
        matching: find.text('Computer Science 302'),
      ),
      findsOneWidget,
    );
    await shoot(tester, 'schedule-turn-sheet-$look');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Tomorrow'), findsOneWidget);

    // On its side, and as a week: still Thursday.
    for (final size in const [Size(892, 412), Size(1280, 800), phone]) {
      await turn(tester, size);
      expect(find.byType(RidgeSheet), findsNothing);
      expect(
        tester.getSemantics(day(22)).flagsCollection.isSelected.toBoolOrNull(),
        isTrue,
      );
    }
  });

  galleryTest('date and time pickers', (tester, brightness, look) async {
    final today = DateTime.utc(2026, 10, 21);
    await pumpGallery(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                RidgeButton(
                  label: 'Date',
                  onPressed: () => showScheduleDatePicker(
                    context: context,
                    initialDate: DateTime.utc(2026, 10, 29),
                    today: today,
                  ),
                ),
                RidgeButton(
                  label: 'Time',
                  onPressed: () => showRidgeTimePicker(
                    context: context,
                    initialTime: const TimeOfDay(hour: 8, minute: 45),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      brightness: brightness,
    );
    await tester.tap(find.text('Date'));
    await tester.pumpAndSettle();
    await shoot(tester, 'picker-date-$look');
    await tester.tap(find.text('October 2026'));
    await tester.pumpAndSettle();
    await shoot(tester, 'picker-year-$look');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Time'));
    await tester.pumpAndSettle();
    await shoot(tester, 'picker-time-$look');
  });

  for (final MapEntry(key: device, value: spec) in galleryDevices.entries) {
    galleryTest('pickers on $device', (tester, brightness, look) async {
      await pumpGallery(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: () => showScheduleDatePicker(
                      context: context,
                      initialDate: DateTime.utc(2026, 10, 29),
                      today: DateTime.utc(2026, 10, 21),
                    ),
                    child: const Text('Date'),
                  ),
                  TextButton(
                    onPressed: () => showRidgeTimePicker(
                      context: context,
                      initialTime: const TimeOfDay(hour: 8, minute: 45),
                    ),
                    child: const Text('Time'),
                  ),
                ],
              ),
            ),
          ),
        ),
        brightness: brightness,
        size: spec.size,
        insets: spec.insets,
        textScale: spec.text,
      );
      for (final picker in ['Date', 'Time']) {
        await tester.tap(find.text(picker));
        await tester.pumpAndSettle();
        await shoot(tester, 'picker-${picker.toLowerCase()}-$device-$look');
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
      }
    });
  }
}
