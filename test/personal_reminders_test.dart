import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/core/calendar_reminders.dart';
import 'package:ridge/data/exams/exam_alerts.dart' show examPayload;
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart';

import 'support/personal_fixture.dart' show PersonalPortal, task;

class _Briefing extends CampusBriefing {
  _Briefing(super.portal);

  void publish(
    List<StudentEvent> items, {
    List<String> names = const ['Classes', 'Labs'],
    Set<String> notLoaded = const {},
  }) {
    events = items;
    calendars = names;
    updatedAt = DateTime.now();
    missing = notLoaded;
    notifyListeners();
  }

  /// As after opening Ridge with an expired session or without a network.
  void lose() {
    events = [];
    calendars = [];
    updatedAt = null;
    error = null;
    notifyListeners();
  }

  // Nothing here may ask UCT.
  @override
  Future<void> refresh() async {}
}

/// The phone: what waits, what was shown, and what was taken away.
class _Phone extends Fake implements FlutterLocalNotificationsPlugin {
  final waiting =
      <int, ({String title, String body, String payload, DateTime at})>{};
  final canceled = <int>[];
  int planned = 0;
  DidReceiveNotificationResponseCallback? onTap;

  List<String> get titles => [for (final item in waiting.values) item.title];

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  }) async {
    onTap = onDidReceiveNotificationResponse;
    return true;
  }

  @override
  Future<NotificationAppLaunchDetails?>
  getNotificationAppLaunchDetails() async => null;

  @override
  Future<List<PendingNotificationRequest>>
  pendingNotificationRequests() async => [
    for (final MapEntry(:key, :value) in waiting.entries)
      PendingNotificationRequest(key, value.title, value.body, value.payload),
  ];

  @override
  Future<void> cancel({required int id, String? tag}) async {
    canceled.add(id);
    waiting.remove(id);
  }

  @override
  Future<void> zonedSchedule({
    required int id,
    required TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    String? title,
    String? body,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    planned++;
    // The exact mode needs a permission that Ridge does not ask for.
    expect(androidScheduleMode, AndroidScheduleMode.inexactAllowWhileIdle);
    waiting[id] = (
      title: title!,
      body: body!,
      payload: payload!,
      at: DateTime.fromMillisecondsSinceEpoch(
        scheduledDate.millisecondsSinceEpoch,
        isUtc: true,
      ),
    );
  }

  void tap(String payload) => onTap!(
    NotificationResponse(
      notificationResponseType: NotificationResponseType.selectedNotification,
      payload: payload,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final today = campusDay(uctTime(DateTime.now()));
  DateTime inDays(int days) => today.add(Duration(days: days));

  StudentEvent lecture(
    String title, {
    int days = 2,
    int hour = 10,
    String calendar = 'Classes',
  }) => StudentEvent.fromJson({
    'desc1': title,
    'locationDescription': 'Menzies 10',
    'start': campusInstant(inDays(days).add(Duration(hours: hour)))
        .toIso8601String(),
  }, calendar: calendar);

  PersonalEntry entry(
    String id, {
    int days = 2,
    int? from = 840,
    int? to = 900,
    int? remind = 30,
    WeeklyRepeat? repeat,
    String place = '',
  }) => PersonalEntry(
    id: id,
    title: id,
    day: inDays(days),
    from: from,
    to: to,
    remind: remind,
    repeat: repeat,
    place: place,
  );

  final everyDay = List.generate(7, (day) => day + 1);

  group('the plan', () {
    final now = DateTime.now().toUtc();

    test('says when, seen from the moment it arrives', () {
      final plan = planPersonalReminders(
        [
          entry('Shift', place: 'Main Road'),
          entry('Trip', days: 5, remind: 1440),
          entry('Birthday', days: 8, from: null, to: null, remind: 0),
          entry('Quiet', remind: null),
        ],
        [
          task(
            't',
            'Essay',
            day: inDays(3),
            time: 960,
            course: 'ENG',
            remind: 60,
          ),
          task('u', 'Form', day: inDays(6), remind: 1440),
          task('v', 'Done', day: inDays(3), remind: 0, done: now),
          task('w', 'Some day'),
        ],
        now,
      );
      expect(
        {for (final item in plan) item.title: item.body},
        {
          'Shift': '14:00 · Main Road',
          'Essay': 'Due 16:00 · ENG',
          'Trip': 'Tomorrow, 14:00',
          'Form': 'Due tomorrow',
          'Birthday': 'Today',
        },
      );
      expect(
        plan.map((item) => item.at),
        orderedEquals([...plan.map((item) => item.at)]..sort()),
      );
      expect(plan.first.itemId, 'Shift@${dayKey(inDays(2))}');
    });

    test('writes repeats out up to the limit, and not into the past', () {
      final daily = entry(
        'Daily',
        days: -3,
        repeat: WeeklyRepeat(weekdays: everyDay, until: inDays(300)),
      );
      final plan = planPersonalReminders([daily], const [], now, limit: 10);
      expect(plan, hasLength(10));
      expect(plan.every((item) => item.at.isAfter(now)), isTrue);
      expect(plan.map((item) => item.id).toSet(), hasLength(10));
      expect(plan.every((item) => item.repeats), isTrue);
    });
  });

  group('on the phone', () {
    late PersonalPortal portal;
    late PersonalCalendar personal;
    late _Briefing briefing;
    late _Phone phone;
    late CalendarReminders reminders;
    late SharedPreferences preferences;

    Future<void> settle() => pumpEventQueue(times: 60);

    Future<void> start() async {
      preferences = await SharedPreferences.getInstance();
      personal = PersonalCalendar(preferences, portal);
      briefing = _Briefing(portal);
      reminders = CalendarReminders(
        preferences,
        briefing,
        personal: personal,
        plugin: phone,
      );
    }

    void stop() {
      reminders.dispose();
      briefing.dispose();
      personal.dispose();
    }

    setUp(() async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      SharedPreferences.setMockInitialValues({
        'calendarReminderSettings': '{"Classes":15,"Labs":30}',
      });
      portal = PersonalPortal(student: 'one');
      phone = _Phone();
      await start();
    });

    tearDown(() {
      stop();
      portal.dispose();
      debugDefaultTargetPlatformOverride = null;
    });

    test('an entry’s reminder follows the entry', () async {
      await reminders.initialize();
      await personal.saveEntry(entry('Shift'));
      await settle();
      final first = phone.waiting.values.single;
      expect(
        first.at,
        campusInstant(inDays(2).add(const Duration(hours: 13, minutes: 30))),
      );

      await personal.saveEntry(entry('Shift', from: 960, to: 1020));
      await settle();
      expect(phone.waiting.values.single.at.hour, 13);

      final change = await personal.removeOccurrence(
        PersonalOccurrence(entry('Shift'), inDays(2)),
      );
      await settle();
      expect(phone.waiting, isEmpty);
      await change.undo();
      await settle();
      expect(phone.waiting, hasLength(1));

      final weekly = entry(
        'Shift',
        repeat: WeeklyRepeat(weekdays: everyDay, until: inDays(4)),
      );
      await personal.saveEntry(weekly);
      await settle();
      expect(phone.waiting, hasLength(3));
      await personal.removeOccurrence(PersonalOccurrence(weekly, inDays(3)));
      await settle();
      expect(phone.waiting, hasLength(2));
    });

    test('ticking a task takes its reminder away', () async {
      await reminders.initialize();
      await personal.saveTask(task('t', 'Essay', day: inDays(2), remind: 0));
      await settle();
      expect(phone.titles, ['Essay']);
      await personal.setTaskDone('t', true);
      await settle();
      expect(phone.waiting, isEmpty);
    });

    test('a moved class moves, a cancelled one goes', () async {
      await reminders.initialize();
      briefing.publish([lecture('Maths'), lecture('Physics', hour: 12)]);
      await settle();
      expect(phone.titles, unorderedEquals(['Maths', 'Physics']));

      briefing.publish([lecture('Maths', hour: 15)]);
      await settle();
      expect(phone.waiting.values.single.title, 'Maths');
      expect(phone.waiting.values.single.at.hour, 12);
      expect(phone.waiting.values.single.at.minute, 45);
    });

    test('nothing is done twice when nothing changed', () async {
      await reminders.initialize();
      briefing.publish([lecture('Maths')]);
      await settle();
      briefing.publish([lecture('Maths')]);
      await personal.saveTask(task('t', 'No reminder'));
      await settle();
      expect(phone.planned, 1);
      expect(phone.canceled, isEmpty);
    });

    test('an expired session and a restart keep every reminder', () async {
      await reminders.initialize();
      briefing.publish([lecture('Maths')]);
      await personal.saveEntry(entry('Shift'));
      await settle();
      expect(phone.waiting, hasLength(2));

      portal.expire();
      briefing.lose();
      await settle();
      expect(phone.titles, unorderedEquals(['Maths', 'Shift']));
      expect(reminders.settings, {'Classes': 15, 'Labs': 30});
      expect(reminders.kept(DateTime.now()), 1);

      stop();
      portal = PersonalPortal()..startOffline('one');
      await start();
      await reminders.initialize();
      await settle();
      expect(phone.titles, unorderedEquals(['Maths', 'Shift']));
      expect(reminders.kept(DateTime.now()), 1);

      // The same student is back, and the class is not on any more.
      portal.signIn('one');
      briefing.publish([]);
      await settle();
      expect(phone.titles, ['Shift']);
      expect(reminders.kept(DateTime.now()), 0);
    });

    test('a calendar that did not load keeps its reminders', () async {
      await reminders.initialize();
      final lab = lecture('Lab', hour: 14, calendar: 'Labs');
      briefing.publish([lecture('Maths'), lab]);
      await settle();
      expect(phone.waiting, hasLength(2));
      briefing.publish([], notLoaded: {'Labs'});
      await settle();
      expect(phone.titles, ['Lab']);
      briefing.publish([]);
      await settle();
      expect(phone.waiting, isEmpty);
    });

    test('turning a bell off works without its calendar', () async {
      await reminders.initialize();
      briefing.publish([lecture('Maths')]);
      await settle();
      portal.expire();
      briefing.lose();
      await reminders.setLead('Classes', -1);
      await settle();
      expect(phone.waiting, isEmpty);
    });

    test('signing out takes all of them, and the bells', () async {
      await reminders.initialize();
      briefing.publish([lecture('Maths')]);
      await personal.saveEntry(entry('Shift'));
      await settle();
      personal.signedOut();
      portal.leave();
      briefing.lose();
      await settle();
      expect(phone.waiting, isEmpty);
      expect(reminders.settings, isEmpty);

      // They come back with the student who made them, and with nobody else.
      portal.signIn('two');
      await settle();
      expect(phone.waiting, isEmpty);
      personal.signedOut();
      portal.leave();
      portal.signIn('one');
      await settle();
      expect(phone.titles, ['Shift']);
    });

    test('a visitor’s own reminders work without an account', () async {
      stop();
      SharedPreferences.setMockInitialValues({
        'calendarReminderSettings': '{"Classes":15}',
      });
      portal = PersonalPortal();
      await start();
      await reminders.initialize();
      await personal.saveEntry(entry('Shift'));
      briefing.publish([lecture('Not theirs')]);
      await settle();
      expect(phone.titles, ['Shift']);
    });

    test('no more wait than an iPhone holds, single things first', () async {
      await reminders.initialize();
      await personal.saveEntry(
        entry(
          'Daily',
          repeat: WeeklyRepeat(weekdays: everyDay, until: inDays(200)),
        ),
      );
      await personal.saveEntry(entry('Once', days: 120));
      await settle();
      expect(phone.waiting, hasLength(reminderLimit));
      expect(phone.titles, contains('Once'));
      expect(reminders.later(DateTime.now()), greaterThan(0));
      expect(reminders.upcoming(DateTime.now()), hasLength(reminderLimit));
    });

    test('exams that are in no calendar can be reminded of too', () async {
      await reminders.initialize();
      portal.updateExams([lecture('STA exam', days: 9, calendar: 'Exams')]);
      await reminders.preferences.setString(
        'calendarReminderSettings',
        '{"Exams":1440}',
      );
      briefing.publish([]);
      await settle();
      expect(reminders.events.single.title, 'STA exam');
      expect(phone.waiting.values.single.title, 'STA exam');
    });

    test('a tap opens what it was about', () async {
      final opened = <String>[];
      reminders
        ..onOpen = (() => opened.add('calendar'))
        ..onOpenFocus = (() => opened.add('focus'));
      await reminders.initialize();
      phone.tap('ridge-personal:Shift@2026-10-21');
      reminders.onOpenExams = () => opened.add('exams');
      reminders.onOpenItem = opened.add;
      phone
        ..tap('ridge-personal:Shift@2026-10-21')
        ..tap('uct-calendar')
        ..tap('ridge-focus')
        ..tap(examPayload);
      expect(opened, [
        'calendar',
        'Shift@2026-10-21',
        'calendar',
        'focus',
        'exams',
      ]);
    });

    test('coming back to Ridge tops the phone up', () async {
      await reminders.initialize();
      await personal.saveEntry(entry('Shift'));
      await settle();
      TestWidgetsFlutterBinding.instance
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle();
      expect(phone.waiting, hasLength(1));
      expect(reminders.error, isNull);
    });
  });
}
