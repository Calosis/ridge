import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/core/course_names.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/data/schedule/student_timetable.dart';
import 'package:ridge/features/campus_info/academic_dates_page.dart';
import 'package:ridge/features/schedule/schedule_agenda.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'academic_year_fixture.dart';
import 'gallery/gallery.dart' show loadGalleryFonts;

StudentEvent lesson(String title, String from, String to) =>
    StudentEvent.fromJson({
      'desc1': title,
      'start': '2026-10-22T$from:00+02:00',
      'end': '2026-10-22T$to:00+02:00',
    }, calendar: 'Timetable PI');

class _Portal extends StudentPortal {
  _Portal({this.errors = const []});

  final List<String> errors;

  /// Someone who signed in here before.
  StudentSession? state;

  @override
  StudentSession get session => state ?? super.session;
  @override
  String? get account => state == null ? super.account : '1001';
  @override
  bool get offline => state == StudentSession.unconfirmed;
  @override
  Future<bool> restore() async => authenticated;

  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) async =>
      CalendarFeed(
        events: [
          for (final event in [
            lesson('CSC2002S/LEC', '09:00', '09:45'),
            lesson('INF2011S/TUT', '14:00', '15:00'),
          ])
            if (!event.start!.isBefore(start) && event.start!.isBefore(end))
              event,
        ],
        errors: errors,
        calendars: const ['Timetable PI', 'Tests'],
      );
}

/// An earlier run of Ridge, in which UCT gave [feed].
class _Saved extends StudentPortal {
  _Saved(this.feed) {
    authenticated = true;
  }

  final CalendarFeed feed;

  @override
  String? get account => '1001';
  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) async => feed;
}

PersonalEntry entry(
  String title, {
  DateTime? day,
  int? from,
  int? to,
  String id = 'own',
}) => PersonalEntry(
  id: id,
  title: title,
  day: day ?? DateTime.utc(2026, 10, 22),
  from: from,
  to: to,
);

void main() {
  setUpAll(loadGalleryFonts);

  late CampusStore store;
  late ScheduleLink link;

  /// Thursday 22 October 2026, 07:30 in Cape Town.
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(412, 892),
    bool signedIn = true,
    StudentSession? state,
    CalendarFeed? saved,
    List<PersonalEntry> own = const [],
    List<String> errors = const [],
    bool dates = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final portal = _Portal(errors: errors)..authenticated = signedIn;
    if (state != null) {
      portal
        ..authenticated = state == StudentSession.active
        ..state = state;
    }
    final now = DateTime.utc(2026, 10, 22, 7, 30);
    if (saved != null) {
      // What the phone kept from the day before.
      final before = StudentTimetable(
        _Saved(saved),
        now: () => now.subtract(const Duration(hours: 26)),
      );
      await before.fetch(DateTime.utc(2026, 10, 19));
      await before.open();
      before.dispose();
    }
    final classes = StudentTimetable(
      portal,
      now: () => now.subtract(const Duration(hours: 2)),
    );
    await classes.open();
    final opened = store = CampusStore(
      await SharedPreferences.getInstance(),
      portal: portal,
      live: await academicYearLive(read: dates),
    );
    if (own.isNotEmpty) await store.personal.saveEntries(own);
    final briefing = CampusBriefing(portal, classes: classes);
    final scroll = ScrollController();
    final clock = CampusClock()..value = now;
    final target = link = ScheduleLink();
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
        builder: (context, child) => ClockScope(clock: clock, child: child!),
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

  Finder inSheet(Finder what) =>
      find.descendant(of: find.byType(RidgeSheet), matching: what);

  Future<PersonalEntry> save(WidgetTester tester, String title) async {
    await tester.enterText(inSheet(find.byType(EditableText)).first, title);
    await tester.pumpAndSettle();
    await tester.tap(inSheet(find.text('Add to Thursday')));
    await tester.pumpAndSettle();
    expect(find.byType(RidgeSheet), findsNothing);
    return store.personal.entries.single;
  }

  testWidgets('a visitor plans a week without an account', (tester) async {
    await open(tester, signedIn: false);
    expect(find.text('Your classes and exams'), findsOneWidget);
    expect(find.text('Nothing planned'), findsOneWidget);
    expect(find.textContaining('UCT lists no'), findsNothing);

    await tester.tap(find.byTooltip('Add to your calendar'));
    await tester.pumpAndSettle();
    final added = await save(tester, 'Band practice');

    expect(added.day, DateTime.utc(2026, 10, 22));
    expect(find.textContaining('Band practice'), findsOneWidget);
    // The offer to sign in steps back, and stays within reach.
    expect(find.text('Your classes and exams'), findsNothing);
    expect(find.text('Sign in with UCT'), findsOneWidget);
  });

  testWidgets('a free gap between classes takes an entry of its own length', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('4 hr 15 min free'));
    await tester.pumpAndSettle();
    final added = await save(tester, 'Library');
    // It starts where the lecture ends.
    expect(added.from, 9 * 60 + 45);
    expect(added.to, lessThanOrEqualTo(14 * 60));
  });

  testWidgets('a tapped slot in the week fills in its day and time', (
    tester,
  ) async {
    await open(tester, size: const Size(1280, 1400));
    // The columns begin at 08:00 and run to 17:00, ten pixels short.
    final column = tester.getRect(
      find.byKey(const ValueKey('schedule-slots-4')),
    );
    final hour = (column.height - 10) / 9;
    await tester.tapAt(Offset(column.center.dx, column.top + hour * 5.7));
    await tester.pumpAndSettle();
    final added = await save(tester, 'Lunch');
    expect(added.day, DateTime.utc(2026, 10, 22));
    expect(added.from, 13 * 60 + 30);
    expect(added.to, 14 * 60);
  });

  testWidgets('time is not called free when part of the day is unknown', (
    tester,
  ) async {
    await open(tester, errors: ['Couldn’t load Tests.']);
    expect(find.text('CSC2002S'), findsOneWidget);
    expect(find.textContaining('free'), findsNothing);
    link.show(DateTime.utc(2026, 10, 24));
    await tester.pumpAndSettle();
    expect(find.textContaining('may be missing here'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Nothing scheduled'), findsNothing);
    expect(find.text('A free day'), findsNothing);
  });

  testWidgets('time is not called free once the session has ended', (
    tester,
  ) async {
    final own = [
      entry('Rowing', from: 6 * 60, to: 8 * 60),
      entry('Work shift', from: 17 * 60, to: 19 * 60, id: 'shift'),
    ];
    // A visitor's day is only what they put in it.
    await open(tester, signedIn: false, own: own);
    expect(find.text('9 hr free'), findsOneWidget);

    await open(tester, state: StudentSession.ended, own: own);
    expect(find.textContaining('Work shift'), findsOneWidget);
    expect(find.textContaining('free'), findsNothing);
  });

  testWidgets('without a connection the saved classes are there, with their '
      'age', (tester) async {
    await open(
      tester,
      state: StudentSession.unconfirmed,
      saved: CalendarFeed(
        events: [
          lesson('CSC2002S/LEC', '09:00', '09:45'),
          lesson('INF2011S/TUT', '14:00', '15:00'),
        ],
        errors: const [],
        calendars: const ['Timetable PI'],
      ),
    );
    expect(find.text('CSC2002S'), findsOneWidget);
    // Good enough to go by, so its date is all there is to say.
    expect(find.textContaining('pdated '), findsOneWidget);
    expect(find.textContaining('onnection'), findsNothing);
    expect(find.text('4 hr 15 min free'), findsOneWidget);
    expect(find.textContaining('Sign in'), findsNothing);

    // An empty day of a saved week is empty.
    link.show(DateTime.utc(2026, 10, 23));
    await tester.pumpAndSettle();
    expect(find.text('Nothing scheduled'), findsWidgets);
    expect(find.text('A free day'), findsNothing, reason: 'an older copy');

    // Nobody knows about the week after it.
    link.show(DateTime.utc(2026, 10, 29));
    await tester.pumpAndSettle();
    expect(find.text('Study days'), findsOneWidget);
    expect(find.textContaining('your classes for this week'), findsOneWidget);
    expect(find.text('Nothing scheduled'), findsNothing);
    expect(find.text('A free day'), findsNothing);
  });

  testWidgets('a link opens an entry of the student’s own', (tester) async {
    await open(
      tester,
      own: [
        entry(
          'Hockey',
          day: DateTime.utc(2026, 10, 23),
          from: 17 * 60,
          to: 18 * 60,
        ),
      ],
    );
    link.show(DateTime.utc(2026, 10, 23), id: 'own@2026-10-23');
    await tester.pumpAndSettle();
    expect(inSheet(find.text('Hockey')), findsOneWidget);
  });

  testWidgets('a holiday and a vacation explain an empty day', (tester) async {
    await open(tester, signedIn: false);
    // An ordinary day of lectures gets no label.
    expect(find.textContaining('quarter'), findsNothing);

    link.show(DateTime.utc(2026, 9, 24));
    await tester.pumpAndSettle();
    expect(find.text('Heritage Day'), findsOneWidget);
    expect(find.textContaining('Nothing planned'), findsNothing);

    link.show(DateTime.utc(2026, 8, 31));
    await tester.pumpAndSettle();
    expect(find.text('Vacation'), findsOneWidget);
    expect(find.textContaining('Until 6 September'), findsOneWidget);

    // Not "Exams" for a title, as if one of them had not loaded.
    link.show(DateTime.utc(2026, 11, 10));
    await tester.pumpAndSettle();
    expect(find.text('Exams'), findsNothing);
    expect(find.textContaining('Exams until 20 November'), findsOneWidget);

    await tester.ensureVisible(find.text('Academic dates'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Academic dates'));
    await tester.pumpAndSettle();
    expect(find.byType(AcademicDatesPage), findsOneWidget);
  });

  testWidgets('a holiday names its column in the week', (tester) async {
    await open(tester, size: const Size(1280, 1400));
    link.show(DateTime.utc(2026, 9, 24));
    await tester.pumpAndSettle();
    expect(find.text('Heritage Day'), findsOneWidget);
  });

  testWidgets('nothing is said about dates that were never read', (
    tester,
  ) async {
    await open(tester, signedIn: false, dates: false);
    link.show(DateTime.utc(2026, 9, 24));
    await tester.pumpAndSettle();
    expect(find.textContaining('Heritage'), findsNothing);
    expect(find.text('Nothing planned'), findsOneWidget);
  });

  test('own entries are never mistaken for what UCT lists', () {
    final day = DateTime.utc(2026, 10, 22);
    final revision = OwnEvent(
      PersonalOccurrence(entry('Exam revision', from: 600, to: 720), day),
      shownOn: day,
    );
    expect(isExam(revision), isFalse);
    expect(agendaKind(revision), AgendaKind.own);
    expect(ScheduleFilter.values.where((filter) => filter.matches(revision)), [
      ScheduleFilter.all,
      ScheduleFilter.own,
    ]);
    // A link to a class by its start does not open what the student added.
    final start = 'at-${revision.start.millisecondsSinceEpoch}';
    expect(isLinkedBy(revision, start), isFalse);
    expect(isLinkedBy(revision, 'own@2026-10-22'), isTrue);

    final agenda = DayAgenda([
      lesson('CSC2002S/LEC', '09:00', '09:45'),
      revision,
    ]);
    expect(agenda.summary, '1 class and 1 of your own, 09:00 to 12:00');
  });

  test('a night shift stands above the morning it ends in', () {
    final evening = DateTime.utc(2026, 10, 22);
    final shift = PersonalOccurrence(
      entry('Night shift', from: 22 * 60, to: 30 * 60),
      evening,
    );
    final first = OwnEvent(shift, shownOn: evening);
    expect(first.allDay, isFalse);

    final morning = OwnEvent(shift, shownOn: DateTime.utc(2026, 10, 23));
    expect(morning.allDay, isTrue);
    expect(wholeDayLabel(morning), 'Until 06:00');
  });

  test('a course goes by its name once one is published', () {
    addTearDown(CourseNames.instance.clear);
    final event = lesson('CSC2002S/LEC', '09:00', '09:45');
    expect(eventTitle(event), 'CSC2002S');
    expect(eventReference(event), 'Lecture');

    CourseNames.instance.fromAmathuba({'CSC2002S': 'Parallel Programming'});
    expect(eventTitle(event), 'Parallel Programming');
    expect(eventReference(event), 'CSC2002S · Lecture');
  });

  test('Nobody reads a code for the kind of a class', () {
    addTearDown(CourseNames.instance.clear);
    CourseNames.instance.fromAmathuba({'CSC2002S': 'Parallel Programming'});
    for (final (title, name, about) in [
      ('CSC2002S/PRC', 'Parallel Programming', 'CSC2002S · Practical'),
      // Ridge doesn't guess what a new code means.
      ('CSC2002S/XYZ', 'Parallel Programming', 'CSC2002S'),
      ('CSC2002S', 'Parallel Programming', 'CSC2002S'),
      // Words are left as they were written.
      ('CSC2002S visit to the lab', 'CSC2002S visit to the lab', null),
      ('Input/Output talk', 'Input/Output talk', 'CSC2002S'),
    ]) {
      final event = StudentEvent.fromJson({
        'desc1': title,
        'courseCode': 'CSC2002S',
        'start': '2026-10-23T09:00:00+02:00',
      }, calendar: 'Timetable PI');
      expect(eventTitle(event), name);
      expect(eventReference(event), about);
    }
  });
}
