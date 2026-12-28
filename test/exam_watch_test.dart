import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/exams/exam_alerts.dart';
import 'package:ridge/data/exams/exam_changes.dart';
import 'package:ridge/data/exams/exam_outlook.dart';
import 'package:ridge/data/exams/exam_sync.dart';
import 'package:ridge/data/exams/exam_watch.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/exams/exam_reminder_switch.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'exam_year_fixture.dart';

class _Portal extends StudentPortal {
  void signIn(String id) {
    personId = id;
    authenticated = true;
    examEvents = [];
    this.examChanges = [];
    examsUpdated = null;
    notifyListeners();
  }

  void leave() {
    personId = null;
    authenticated = false;
    examEvents = [];
    this.examChanges = [];
    examsUpdated = null;
    notifyListeners();
  }

  /// UCT answered with [exams].
  void answer(List<StudentEvent> exams, {List<ExamChange> changes = const []}) {
    examEvents = exams;
    this.examChanges = [for (final change in changes) change.toJson()];
    examsUpdated = DateTime.utc(2027);
    notifyListeners();
  }
}

class _Alerts implements ExamAlerts {
  bool allowed = true;
  bool on = false;
  bool paid = false;
  String told = '';
  final said = <String>[];
  List<ExamReminder> reminders = const [];
  (DateTime, String)? get reminder => switch (reminders.firstOrNull) {
    (:final at, :final title, body: _) => (at, title),
    null => null,
  };
  ExamDuty? duty;
  int assigned = 0;

  @override
  bool get available => true;
  @override
  Future<bool> allow() async => allowed;
  @override
  Future<void> remind(List<ExamReminder> reminders) async =>
      this.reminders = reminders;
  @override
  Future<void> tell(String title, String body) async =>
      said.add('$title $body');
  @override
  Future<ExamBackground> background() async => (on: on, told: told);
  @override
  Future<void> assign(ExamDuty? duty) async {
    this.duty = duty;
    assigned++;
  }

  @override
  Future<bool> metered() async => paid;
}

final _exam = StudentEvent.fromJson({
  'desc1': 'Computer Science 2002',
  'courseCode': 'CSC2002S',
  'start': '2027-05-21T07:00:00Z',
  'end': '2027-05-21T09:00:00Z',
  'locCode': 'Example Hall',
}, calendar: 'exams');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Portal portal;
  late _Alerts alerts;
  late SharedPreferences preferences;
  late PersonalCalendar personal;
  late LiveData live;
  late ExamSync sync;
  late ExamWatch watch;
  late DateTime now;

  Future<void> settle() => pumpEventQueue(times: 60);

  Future<void> begin({String? site}) async {
    live = await examYearLive(site: site, checkedAt: now);
    personal = PersonalCalendar(preferences, portal);
    sync = ExamSync(
      portal,
      () => throw StateError('No request'),
      now: () => now,
    );
    watch = ExamWatch(
      sync: sync,
      live: live,
      preferences: preferences,
      personal: personal,
      alerts: alerts,
      now: () => now,
    );
    await live.openExamSeasons(uctTime(now));
    await settle();
  }

  void end() {
    watch.dispose();
    sync.dispose();
    personal.dispose();
    live.dispose();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    now = DateTime.utc(2027, 4, 25, 8);
    portal = _Portal()..signIn('1234567');
    alerts = _Alerts();
  });
  tearDown(() {
    end();
    portal.dispose();
  });

  final waiting = examSitePage(chosen: '2027 Mid-year exams');

  group('news of a timetable', () {
    test('comes once, and only to somebody who asked for it', () async {
      await begin(site: waiting);
      portal.answer([]);
      await settle();
      await watch.setReminding(true);
      portal.answer([_exam]);
      await settle();
      expect(alerts.said, [
        'Your exam timetable is out '
            'Open Ridge to see your dates, venues and seats.',
      ]);
      portal.answer([_exam]);
      await settle();
      expect(alerts.said, hasLength(1));

      // Nor again after Ridge was closed.
      end();
      await begin(site: waiting);
      portal.answer([_exam]);
      await settle();
      expect(alerts.said, hasLength(1));
    });

    test('is none without a switch, or for exams that were there', () async {
      await begin(site: waiting);
      portal.answer([]);
      await settle();
      portal.answer([_exam]);
      await settle();
      expect(alerts.said, isEmpty);

      // Another phone, another student: their first answer has exams.
      portal.signIn('7654321');
      alerts.on = true;
      portal.answer([_exam]);
      await settle();
      expect(alerts.said, isEmpty);
    });

    test('is not repeated when the phone has told it already', () async {
      await begin(site: waiting);
      alerts.on = true;
      portal.answer([]);
      await settle();
      alerts.told = 'midYear-2027';
      portal.answer([_exam]);
      await settle();
      expect(alerts.said, isEmpty);
    });

    test('names what has moved, once', () async {
      await begin(site: waiting);
      alerts.on = true;
      ExamChange change(ExamPart part, int hour) => ExamChange(
        exam: 'CSC2002S',
        part: part,
        before: 'Old Hall',
        noticed: DateTime.utc(2027, 4, 25, hour),
      );
      final moved = [change(ExamPart.venue, 8), change(ExamPart.seat, 8)];
      portal.answer([_exam], changes: moved);
      await settle();
      portal.answer([_exam], changes: moved);
      await settle();
      expect(alerts.said, [
        'Your CSC2002S exam has changed '
            'Venue and seat changed. Open Ridge to see it.',
      ]);
      portal.answer([_exam], changes: [...moved, change(ExamPart.time, 9)]);
      await settle();
      expect(alerts.said.last, contains('Time changed.'));
      expect(alerts.said, hasLength(2));
    });
  });

  group('the reminder', () {
    test('comes at the end of the usual week, until exams are there', () async {
      await begin(site: waiting);
      expect(watch.reminding, isFalse);
      expect(alerts.reminder, isNull);
      expect(await watch.setReminding(true), isTrue);
      await settle();
      // Five in the afternoon at UCT.
      expect(watch.nextReminder, (
        at: DateTime.utc(2027, 5, 7, 15),
        eve: false,
      ));
      expect(alerts.reminder, (
        DateTime.utc(2027, 5, 7, 15),
        'UCT’s exam timetable is usually out by now',
      ));
      portal.answer([_exam]);
      await settle();
      // From then on it is about them: five in the afternoon before.
      expect(alerts.reminders, [
        (
          at: DateTime.utc(2027, 5, 20, 15),
          title: 'Your CSC2002S exam is tomorrow',
          body: 'Open Ridge to see when, where and what to bring.',
        ),
      ]);
      expect(watch.nextReminder!.eve, isTrue);
      now = DateTime.utc(2027, 5, 20, 16);
      portal.answer([_exam]);
      await settle();
      expect(alerts.reminders, isEmpty);
      expect(watch.nextReminder, isNull);
    });

    test('comes once for two exams on a day, and for the next days', () async {
      await begin(site: waiting);
      StudentEvent exam(String code, String start) => StudentEvent.fromJson({
        'desc1': 'Example',
        'courseCode': code,
        'start': start,
        'end': start.replaceFirst('T07', 'T09').replaceFirst('T12', 'T14'),
      }, calendar: 'exams');
      portal.answer([
        exam('CSC2002S', '2027-05-21T07:00:00Z'),
        exam('MAM1000W', '2027-05-21T12:00:00Z'),
        for (var day = 24; day < 29; day++)
          exam('STA2020S', '2027-05-${day}T07:00:00Z'),
      ]);
      expect(await watch.setReminding(true), isTrue);
      await settle();
      expect(alerts.reminders.map((reminder) => reminder.title), [
        'You have 2 exams tomorrow',
        'Your STA2020S exam is tomorrow',
        'Your STA2020S exam is tomorrow',
      ]);
      expect(
        alerts.reminders.length,
        lessThanOrEqualTo(DeviceExamAlerts.reminderIds.length),
      );
      await watch.setReminding(false);
      await settle();
      expect(alerts.reminders, isEmpty);
    });

    test('comes on the day UCT named', () async {
      await begin(
        site: examSitePage(
          chosen: '2027 Mid-year exams',
          notice: 'The final timetable will be published by 30 April 2027.',
        ),
      );
      await watch.setReminding(true);
      await settle();
      expect(alerts.reminder, (
        DateTime.utc(2027, 4, 30, 15),
        'UCT’s exam timetable is due today',
      ));
      // The day has passed: the next one is months away.
      now = DateTime.utc(2027, 4, 30, 16);
      expect(watch.nextReminder!.at.month, 9);
    });

    test('belongs to the student who set it, and needs permission', () async {
      await begin(site: waiting);
      alerts.allowed = false;
      expect(await watch.setReminding(true), isFalse);
      expect(watch.reminding, isFalse);

      alerts.allowed = true;
      await watch.setReminding(true);
      await settle();
      expect(alerts.reminder, isNotNull);
      portal.leave();
      personal.signedOut();
      await settle();
      expect(watch.reminding, isFalse);
      expect(alerts.reminder, isNull);
    });
  });

  group('while Ridge is closed', () {
    test('the phone looks out for the next timetable only', () async {
      await begin(site: waiting);
      final duty = alerts.duty!;
      expect((duty.season, duty.year), ('midYear-2027', 2027));
      // From ten days before the usual week until exams begin.
      expect(duty.from, DateTime.utc(2027, 4, 20, 22));
      expect(duty.until, DateTime.utc(2027, 5, 18, 22));
      expect(duty.toMap().keys, ['season', 'cycle', 'year', 'from', 'until']);

      final times = alerts.assigned;
      portal.answer([]);
      await settle();
      expect(alerts.assigned, times);
      portal.answer([_exam]);
      await settle();
      expect(alerts.duty, isNull);
    });

    test('it does nothing for somebody who signed out', () async {
      await begin(site: waiting);
      expect(alerts.duty, isNotNull);
      portal.leave();
      await settle();
      expect(alerts.duty, isNull);
    });
  });

  test('Ridge looks more often only near the time', () async {
    await begin(site: waiting);
    expect(sync.expecting!(), isTrue);
    now = DateTime.utc(2027, 3, 1);
    expect(sync.expecting!(), isFalse);
    end();
    expect(sync.expecting, isNull);
    await begin(site: waiting);
  });

  group('UCT’s exam rules', () {
    Future<List<String>> visits(
      List<DateTime> days,
      Future<http.Response> Function() rules,
    ) async {
      await begin(site: waiting);
      final asked = <String>[];
      final storage = LiveStorage.memory();
      for (final day in days) {
        now = day;
        final live = LiveData(
          storage: storage,
          now: () => now,
          client: MockClient((request) async {
            if (!request.url.path.contains('Manual')) {
              return http.Response('', 503);
            }
            asked.add('${day.month}/${day.day}');
            return rules();
          }),
        );
        // Ridge was closed in between.
        final watch = ExamWatch(
          sync: sync,
          live: live,
          preferences: preferences,
          personal: personal,
          alerts: alerts,
          now: () => now,
        );
        await watch.openSeasons(uctTime(now));
        watch.dispose();
        live.dispose();
      }
      return asked;
    }

    final days = [
      DateTime.utc(2027, 1, 4, 8),
      DateTime.utc(2027, 1, 4, 9),
      DateTime.utc(2027, 1, 20, 8),
      DateTime.utc(2027, 1, 31, 8),
      DateTime.utc(2027, 2, 2, 8),
    ];

    test('are asked for once a month', () async {
      final asked = await visits(days, () async {
        return http.Response(
          '<h2>10.9 Dates by which timetable is to be published</h2>'
          '<p>June examinations</p><p>1st week in May Final timetable '
          'published</p><p>October/November examinations</p><p>3rd week in '
          'September Final timetable published</p><h2>10.10 Next</h2>',
          200,
          headers: {'content-type': 'text/html'},
        );
      });
      expect(asked, ['1/4', '2/2']);
    });

    test('also when Ridge finds nothing in them', () async {
      final asked = await visits(
        days,
        () async => http.Response(
          '<p>Another manual</p>',
          200,
          headers: {'content-type': 'text/html'},
        ),
      );
      expect(asked, ['1/4', '2/2']);
    });

    test('are not asked for where the student pays for it', () async {
      alerts.paid = true;
      final asked = await visits(days, () async => http.Response('', 200));
      expect(asked, isEmpty);
    });
  });

  testWidgets('the switch names the day and says why it stays off', (
    tester,
  ) async {
    await tester.runAsync(() => begin(site: waiting));
    final clock = CampusClock()..value = uctTime(now);
    addTearDown(clock.dispose);
    await tester.pumpWidget(
      ClockScope(
        clock: clock,
        child: MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: Scaffold(body: ExamReminderSwitch(watch: watch)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('When it’s due, 7 May at 17:00'), findsOneWidget);
    alerts.allowed = false;
    await tester.tap(find.text('Remind me'));
    await tester.pumpAndSettle();
    expect(watch.reminding, isFalse);
    expect(find.textContaining('doesn’t let Ridge show'), findsOneWidget);

    alerts.allowed = true;
    await tester.tap(find.text('Remind me'));
    await tester.pumpAndSettle();
    expect(watch.reminding, isTrue);
    expect(find.textContaining('doesn’t let Ridge show'), findsNothing);
    portal.answer([_exam]);
    await tester.pumpAndSettle();
    expect(find.text('Remind me'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
