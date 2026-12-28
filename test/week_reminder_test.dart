import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/calendar_reminders.dart';
import 'package:ridge/core/home_widgets/coursework_feed.dart';
import 'package:ridge/core/week/week_source.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';

import 'academic_year_fixture.dart';
import 'support/week_fixtures.dart';
import 'support/week_phone.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  /// Friday 16 October, 11:00 on campus: the week ahead starts on the 19th.
  var now = DateTime.utc(2026, 10, 16, 9);
  late WeekPhone phone;
  late CampusStore store;
  late CampusBriefing briefing;
  late CalendarReminders reminders;
  late CourseworkFeed feed;
  setUp(() => now = DateTime.utc(2026, 10, 16, 9));

  WeekPortal portal() => store.studentPortal as WeekPortal;

  Future<void> settled() => pumpEventQueue(times: 60);

  /// A start of Ridge. The phone keeps what it had, and so do [saved] settings.
  Future<void> start({
    String? student = 'student-1',
    List<StudentEvent>? events,
    LiveData? live,
    List<PersonalEntry> entries = const [],
    bool fails = false,
    bool load = true,
    Map<String, Object> saved = const {},
    WeekPhone? on,
  }) async {
    phone = (on ?? WeekPhone())..clock = () => now;
    feed = CourseworkFeed();
    final year = live ?? await academicYearLive(at: now);
    await year.openAcademicYear();
    store = await weekStore(
      now: () => now,
      student: student,
      events: events ?? fullWeek(weekMonday),
      fails: fails,
      live: year,
      entries: entries,
      saved: saved,
    );
    briefing = CampusBriefing(store.studentPortal, now: () => now);
    if (load) await briefing.refresh();
    reminders = CalendarReminders(
      store.preferences,
      briefing,
      personal: store.personal,
      week: WeekSource(
        briefing: briefing,
        personal: store.personal,
        live: year,
        coursework: feed,
      ),
      plugin: phone,
      now: () => now,
    );
    addTearDown(store.dispose);
    addTearDown(briefing.dispose);
    addTearDown(reminders.dispose);
    await reminders.initialize();
    await settled();
  }

  Map<String, Object> saved() => {
    for (final key in store.preferences.getKeys())
      key: store.preferences.get(key)!,
  };

  test('nothing is planned until the student says yes', () async {
    await start();
    expect(reminders.weekHour, isNull);
    expect(reminders.weekAnswered, isFalse);
    expect(phone.waiting, isEmpty);

    // Also with other reminders, which the phone already allows.
    await reminders.setLead('Tests', 60);
    await settled();
    expect(phone.waiting.values.map((item) => item.payload), ['uct-calendar']);
    expect(reminders.weekHour, isNull);
  });

  test('on Sunday at 18:00 in Cape Town, with what is known', () async {
    await start();
    feed.publish(weekWork, now);
    await reminders.setWeekHour(defaultWeekHour);
    await settled();

    expect(phone.says, [
      'Next week: 14 classes, a test on Thursday and 2 deadlines so far.',
      // Nobody knows the timetable of the week after, only that there is one.
      'Next week: Your week is ready to look at.',
    ]);
    final first = phone.waiting.values.first;
    expect(first.at, DateTime.utc(2026, 10, 18, 16));
    expect(first.payload, 'ridge-week');
    expect(phone.waiting.values.last.at, DateTime.utc(2026, 10, 25, 16));

    await reminders.setWeekHour(20);
    await settled();
    expect(phone.waiting.values.first.at, DateTime.utc(2026, 10, 18, 18));
  });

  test('with two weeks from Amathuba nothing is "so far"', () async {
    await start(saved: {'weekAhead.hour.v1': 18});
    feed.publish(weekWork, now, later: const []);
    await settled();
    expect(
      phone.says.first,
      'Next week: 14 classes, a test on Thursday and 2 deadlines.',
    );
  });

  test('it follows what changes', () async {
    await start();
    await reminders.setWeekHour(18);
    await settled();
    expect(phone.says.first, contains('Open Ridge to see what is due.'));

    feed.publish([weekWork.first], now);
    await settled();
    expect(phone.says.first, contains('a deadline on Wednesday'));

    feed.clear();
    await store.personal.saveTask(fundingForm);
    await settled();
    expect(phone.says.first, contains('a task on Thursday'));
    expect(phone.says.first, isNot(contains('deadline')));
  });

  test('no is remembered, and so is a refused permission', () async {
    await start();
    phone.allows = false;
    await reminders.setWeekHour(18);
    expect(phone.asked, 1);
    expect(reminders.weekHour, isNull);
    expect(reminders.error, contains('Allow notifications'));

    await reminders.setWeekHour(null);
    expect(phone.asked, 1);
    expect(reminders.weekHour, isNull);
    expect(reminders.weekAnswered, isTrue);
    expect(phone.waiting, isEmpty);
  });

  test('an empty week and a vacation stay quiet', () async {
    await start(events: const []);
    feed.publish(const [], now);
    await reminders.setWeekHour(18);
    await settled();
    expect(phone.waiting, isEmpty);

    // The week of 31 August, with a shift in it.
    now = DateTime.utc(2026, 8, 28, 9);
    await start(
      events: [for (final event in fullWeek(DateTime.utc(2026, 8, 24))) event],
      entries: [
        PersonalEntry(
          id: 'shift',
          title: 'Shift at the bookshop',
          day: DateTime.utc(2026, 9, 2),
          from: 600,
          to: 900,
        ),
      ],
    );
    await reminders.setWeekHour(18);
    await settled();
    // The quarter starts on Monday 7 September.
    expect(phone.waiting.values.map((item) => item.at), [
      DateTime.utc(2026, 9, 6, 16),
    ]);
  });

  test('a visitor is told about their own week', () async {
    await start(student: null, events: const [], entries: [hockey]);
    await reminders.setWeekHour(18);
    await settled();
    expect(phone.says, [
      'Next week: Hockey practice on Tuesday.',
      'Next week: Hockey practice on Tuesday.',
    ]);
  });

  test('signing out takes it away, and the setting with it', () async {
    await start();
    await reminders.setWeekHour(18);
    await settled();
    expect(phone.waiting, hasLength(2));

    await store.signOut();
    await settled();
    expect(phone.waiting, isEmpty);
    expect(reminders.weekHour, isNull);
    expect(reminders.weekAnswered, isFalse);

    // The next student starts without it.
    portal().become(StudentSession.active, 'student-2');
    await settled();
    expect(phone.waiting, isEmpty);
    expect(reminders.weekHour, isNull);
  });

  test('another student inherits nothing from a phone left behind', () async {
    await start();
    await reminders.setWeekHour(18);
    await settled();
    final left = saved(), before = phone;
    expect(before.waiting, hasLength(2));

    await start(student: 'student-2', saved: left, on: before);
    expect(phone.waiting, isEmpty);
    expect(reminders.weekHour, isNull);
  });

  test('a sign-in that ended does not take it away', () async {
    await start();
    feed.publish(weekWork, now);
    await reminders.setWeekHour(18);
    await settled();
    final words = phone.says;

    portal().become(StudentSession.ended, 'student-1');
    await settled();
    expect(phone.says, words);

    // Nor does the next start of Ridge, before UCT has answered.
    await start(saved: saved(), on: phone, fails: true, load: false);
    portal().become(StudentSession.ended, 'student-1');
    await settled();
    expect(phone.says, words);

    // Switching it off still does.
    await reminders.setWeekHour(null);
    await settled();
    expect(phone.waiting, isEmpty);
  });

  test('one that has arrived is not taken off the screen', () async {
    await start();
    await reminders.setWeekHour(18);
    await settled();
    final arrived = phone.waiting.keys.first;

    // A minute after it arrived.
    now = DateTime.utc(2026, 10, 18, 16, 1);
    await briefing.refresh();
    await settled();
    expect(phone.waiting.keys, contains(arrived));
    expect(reminders.upcoming(now).map((item) => item.at), [
      DateTime.utc(2026, 10, 25, 16),
      DateTime.utc(2026, 11, 1, 16),
    ]);
  });

  test('a tap opens the week', () async {
    await start();
    final opened = <String>[];
    reminders
      ..onOpen = (() => opened.add('schedule'))
      ..onOpenWeek = (() => opened.add('week'));
    phone.tap('ridge-week');
    expect(opened, ['week']);
  });
}
