import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/study/focus_alerts.dart';
import 'package:ridge/data/study/mark_plan.dart';
import 'package:ridge/data/study/study_desk.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RecordedAlerts implements FocusAlerts {
  bool granted = true;
  bool works = true;
  int asked = 0;
  List<FocusAlert> pending = [];

  @override
  bool get available => true;

  @override
  Future<bool> allow() async {
    asked++;
    return granted;
  }

  @override
  Future<bool> schedule(List<FocusAlert> alerts) async {
    pending = works ? alerts : [];
    return works;
  }

  @override
  Future<void> cancel() async => pending = [];
}

class _Portal extends StudentPortal {
  void become(String? person) {
    personId = person;
    authenticated = person != null;
    notifyListeners();
  }
}

/// Wednesday 4 November 2026, 10:00 in Cape Town.
final _start = DateTime.utc(2026, 11, 4, 8);

FocusSession session({int focus = 25, int rounds = 1, DateTime? at}) =>
    FocusSession(
      course: 'CSC2002S',
      focus: Duration(minutes: focus),
      rest: const Duration(minutes: 5),
      rounds: rounds,
      startedAt: at ?? _start,
    );

DateTime after(int minutes, [int seconds = 0]) =>
    _start.add(Duration(minutes: minutes, seconds: seconds));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences preferences;
  late RecordedAlerts alerts;
  late DateTime clock;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    alerts = RecordedAlerts();
    clock = _start;
  });

  FocusTimer open({String scope = 'visitor'}) {
    final timer = FocusTimer(preferences, alerts: alerts, clock: () => clock)
      ..use(scope);
    addTearDown(timer.dispose);
    return timer;
  }

  group('a session', () {
    test('has breaks between the rounds, and none after the last', () {
      final s = session(rounds: 3);
      expect(s.length, const Duration(minutes: 85));
      expect(s.parts.map((part) => part.resting), [
        false,
        true,
        false,
        true,
        false,
      ]);
      expect(s.restingAt(after(26)), isTrue);
      expect(s.left(after(26)), const Duration(minutes: 4));
      expect(s.part(after(31)).round, 1);
      expect(s.studied(after(31)), const Duration(minutes: 26));
      expect(s.over(after(84, 59)), isFalse);
      expect(s.over(after(85)), isTrue);
    });

    test('stands still while paused, however long that is', () {
      final paused = session().pause(after(10));
      expect(paused.left(after(500)), const Duration(minutes: 15));
      expect(paused.over(after(500)), isFalse);
      expect(paused.endOf(paused.part(after(500))), isNull);
      final resumed = paused.resume(after(500));
      expect(resumed.left(after(505)), const Duration(minutes: 10));
      expect(resumed.finishesAt, after(515));
    });

    test('a break can be skipped', () {
      final s = session(rounds: 2).skipRest(after(27));
      expect(s.restingAt(after(27)), isFalse);
      expect(s.left(after(27)), const Duration(minutes: 25));
      expect(session(rounds: 2).skipRest(after(3)).finishesAt, after(55));
    });

    test('a changed device clock cannot break it', () {
      expect(session().elapsed(after(-90)), Duration.zero);
      expect(session().left(after(-90)), const Duration(minutes: 25));
      expect(session().progress(after(9999)), 1);
      final back = session().pause(after(10)).resume(after(5));
      expect(back.pausedFor, Duration.zero);
    });

    test('unreadable saves are no session', () {
      expect(FocusSession.fromJson(null), isNull);
      expect(FocusSession.fromJson({'started': 5}), isNull);
      expect(FocusSession.fromJson({'started': 5, 'focus': 0}), isNull);
    });
  });

  test('time runs on while Ridge is in the background', () async {
    final timer = open();
    await timer.start(session());
    clock = after(12);
    timer.didChangeAppLifecycleState(AppLifecycleState.paused);
    clock = after(20);
    timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(timer.current!.left(clock), const Duration(minutes: 5));
    clock = after(300);
    timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(timer.current, isNull);
    // Not the 300 minutes it took to come back.
    expect(timer.finished!.studied, const Duration(minutes: 25));
    expect(timer.log.minutes(FocusLog.weekOf(_start)), 25);
  });

  test(
    'a session survives the app being closed, and ends without it',
    () async {
      await open().start(session(rounds: 2));
      clock = after(27);
      final again = open();
      expect(again.current!.restingAt(clock), isTrue);
      expect(again.current!.left(clock), const Duration(minutes: 3));

      clock = after(600);
      final later = open();
      expect(later.current, isNull);
      expect(later.finished!.studied, const Duration(minutes: 50));
      // And it is counted once.
      expect(open().log.minutes(FocusLog.weekOf(_start)), 50);
      expect(open().finished, isNull);
    },
  );

  test('one that ended long ago is counted, not announced', () async {
    await open().start(session());
    clock = after(60 * 20);
    final next = open();
    expect(next.current, isNull);
    expect(next.finished, isNull);
    expect(next.log.minutes(FocusLog.weekOf(_start)), 25);
  });

  test('a paused session waits, also when the app is closed', () async {
    final timer = open();
    await timer.start(session());
    clock = after(10);
    await timer.pause();
    clock = after(60 * 30);
    final again = open();
    expect(again.current!.paused, isTrue);
    expect(again.current!.left(clock), const Duration(minutes: 15));
    await again.resume();
    expect(again.current!.finishesAt, clock.add(const Duration(minutes: 15)));
  });

  test('past midnight on Sunday it counts for the week it began in', () async {
    // Sunday 8 November, 23:40 in Cape Town.
    clock = DateTime.utc(2026, 11, 8, 21, 40);
    final timer = open();
    await timer.start(session(focus: 50, at: clock));
    clock = DateTime.utc(2026, 11, 8, 22, 15);
    expect(timer.current!.left(clock), const Duration(minutes: 15));
    clock = DateTime.utc(2026, 11, 8, 23);
    timer.refresh();
    expect(timer.log.weeks, [DateTime.utc(2026, 11, 2)]);
    expect(timer.log.minutes(DateTime.utc(2026, 11, 2)), 50);
    expect(timer.log.minutes(DateTime.utc(2026, 11, 9)), 0);
  });

  test('stopping early keeps the time so far', () async {
    final timer = open();
    await timer.start(session(focus: 50));
    clock = after(18);
    expect(timer.stop(), const Duration(minutes: 18));
    expect(timer.current, isNull);
    expect(timer.finished, isNull);
    await timer.start(session(at: clock));
    clock = clock.add(const Duration(seconds: 40));
    timer.stop();
    final week = timer.log.week(FocusLog.weekOf(_start)).single;
    expect(week.minutes, 18);
    expect(week.sessions, 1);
  });

  test('the history is per course and week, and does not grow for ever', () {
    var log = const FocusLog();
    void add(String course, DateTime at, int minutes) => log = log.add(
      startedAt: at,
      course: course,
      title: '',
      studied: Duration(minutes: minutes),
    );
    add('CSC2002S', _start, 25);
    add('MAM1000W', _start, 50);
    add('CSC2002S', _start, 30);
    final week = log.week(DateTime.utc(2026, 11, 2));
    expect(week.map((total) => (total.course, total.minutes)), [
      ('CSC2002S', 55),
      ('MAM1000W', 50),
    ]);
    for (var i = 1; i < 40; i++) {
      add('CSC2002S', _start.add(Duration(days: 7 * i)), 25);
    }
    expect(log.weeks, hasLength(20));
    expect(
      FocusLog.fromJson(jsonDecode(jsonEncode(log.toJson()))).toJson(),
      log.toJson(),
    );
    expect(FocusLog.fromJson({'soon': [], '2026-11-02': 'x'}).isEmpty, isTrue);
  });

  group('notifications', () {
    test('are only sent when asked for and allowed', () async {
      final timer = open();
      await timer.start(session());
      expect(alerts.pending, isEmpty);
      expect(alerts.asked, 0);
      alerts.granted = false;
      expect(await timer.setAlerts(true), isFalse);
      expect(timer.wantsAlerts, isFalse);
      alerts.granted = true;
      expect(await timer.setAlerts(true), isTrue);
      expect(alerts.pending.single.at, after(25));
    });

    test('follow pauses and stops', () async {
      final timer = open();
      await timer.setAlerts(true);
      await timer.start(session(rounds: 2));
      expect(alerts.pending.map((alert) => alert.at), [
        after(25),
        after(30),
        after(55),
      ]);
      clock = after(10);
      await timer.pause();
      expect(alerts.pending, isEmpty);
      clock = after(20);
      await timer.resume();
      expect(alerts.pending.first.at, after(35));
      timer.stop();
      expect(alerts.pending, isEmpty);
    });

    test('a device that refuses is reported', () async {
      final timer = open();
      await timer.setAlerts(true);
      alerts.works = false;
      await timer.start(session());
      expect(timer.alertsFailed, isTrue);
    });

    test('say what is next in campus time, and never a mark', () {
      final messages = focusMessages(session(rounds: 2), _start);
      expect(messages.map((message) => message.title), [
        'Time for a break',
        'The break is over',
        'Time is up',
      ]);
      expect(messages.first.body, 'Back at 10:30.');
      expect(messages.last.body, 'You gave 50 min to CSC2002S.');
      expect(messages.map((m) => m.body).join(), isNot(contains('%')));
    });
  });

  group('accounts', () {
    late _Portal portal;

    StudyDesk desk() {
      final desk = StudyDesk(
        preferences,
        portal,
        alerts: alerts,
        clock: () => clock,
      );
      addTearDown(desk.dispose);
      return desk;
    }

    setUp(() => portal = _Portal());

    Future<void> add(StudyDesk desk, String code) async {
      await desk.marks.open();
      await desk.marks.save(MarkPlan(id: newStudyId(), code: code));
    }

    List<String> codes(StudyDesk desk) => [
      for (final plan in desk.marks.plans) plan.code,
    ];

    test('do not see each other, and find their own again', () async {
      portal.become('1001');
      final study = desk();
      await add(study, 'CSC2002S');
      await study.focus.setAlerts(true);
      await study.focus.start(session());
      expect(codes(study), ['CSC2002S']);
      expect(alerts.pending, isNotEmpty);

      final leaving = study.signedOut();
      // At once, before anything that waits.
      expect(study.focus.current, isNull);
      expect(codes(study), isEmpty);
      expect(alerts.pending, isEmpty);
      await leaving;
      portal.become(null);
      await study.marks.open();
      expect(codes(study), isEmpty);

      portal.become('2002');
      await study.marks.open();
      expect(codes(study), isEmpty);
      await add(study, 'PSY1004F');
      await study.signedOut();
      portal.become('1001');
      await study.marks.open();
      expect(codes(study), ['CSC2002S']);
    });

    test('an expired session hides nothing, also after a restart', () async {
      portal.become('1001');
      final study = desk();
      await add(study, 'CSC2002S');
      portal.become(null);
      expect(codes(study), ['CSC2002S']);
      final restarted = desk();
      await restarted.marks.open();
      expect(codes(restarted), ['CSC2002S']);
    });

    test('nothing on the device names the student', () async {
      portal.become('1001');
      final study = desk();
      await add(study, 'CSC2002S');
      await study.focus.start(session());
      final keys = [
        ...preferences.getKeys(),
        ...(await const FlutterSecureStorage().readAll()).keys,
      ];
      expect(keys, isNotEmpty);
      expect(keys.where((key) => key.contains('1001')), isEmpty);
      // Marks are only in the encrypted store.
      expect(
        preferences.getKeys().where((key) => key.contains('marks')),
        isEmpty,
      );
    });

    test('can be deleted one by one, with or without a session', () async {
      portal.become('1001');
      final study = desk();
      await add(study, 'CSC2002S');
      await study.focus.start(session());
      clock = after(10);
      expect(await study.find('1001'), ['typed-in marks', 'study history']);
      expect(await study.find('2002'), isEmpty);

      portal.become(null);
      expect(await study.find(), ['typed-in marks', 'study history']);
      await study.delete();
      expect(await study.find('1001'), isEmpty);
      expect(codes(study), isEmpty);
      expect(study.focus.current, isNull);

      portal.become('2002');
      await add(study, 'PSY1004F');
      await study.delete('1001');
      expect(codes(study), ['PSY1004F']);
      expect(await study.find('2002'), ['typed-in marks']);
    });

    test('courses typed in before signing in can come along', () async {
      final study = desk();
      await add(study, 'CSC1015F');
      portal.become('1001');
      await study.marks.open();
      expect(codes(study), isEmpty);
      expect(study.marks.fromVisitor.single.code, 'CSC1015F');
      await study.marks.bringFromVisitor();
      expect(codes(study), ['CSC1015F']);
      await study.signedOut();
      portal.become(null);
      await study.marks.open();
      expect(codes(study), isEmpty);
    });

    test('a read that arrives after a switch is dropped', () async {
      portal.become('1001');
      final study = desk();
      await add(study, 'CSC2002S');
      final restarted = desk();
      final reading = restarted.marks.open();
      portal.become('2002');
      await reading;
      await restarted.marks.open();
      expect(codes(restarted), isEmpty);
    });
  });
}
