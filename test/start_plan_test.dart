import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/start/start_list.dart';
import 'package:ridge/data/start/start_plan.dart';
import 'package:ridge/data/start/start_task.dart';
import 'package:ridge/data/start/start_who.dart';

import 'support/start_fixtures.dart';

Future<StartFacts> _facts(
  StartWho who, {
  Map<OfficialPage, String>? pages,
}) async {
  final live = startLive(pages: pages);
  addTearDown(live.dispose);
  await readStart(live, who);
  return StartFacts.of(live, who);
}

Future<StartPlan> _plan(
  StartWho who, {
  Map<OfficialPage, String>? pages,
  DateTime? now,
  Set<StartTask> done = const {},
  Set<StartTask> skipped = const {},
}) async => StartPlan(
  year: 2027,
  who: who,
  now: now ?? startNow,
  facts: await _facts(who, pages: pages),
  done: done,
  skipped: skipped,
);

List<StartTask> _tasks(StartPlan plan) => [
  for (final step in plan.steps) step.task,
];

void main() {
  test('a first-year has everything a new student needs, by date', () async {
    final plan = await _plan(scienceFirstYear);
    expect(_tasks(plan), [
      StartTask.account,
      StartTask.fees,
      StartTask.arrive,
      StartTask.orientation,
      StartTask.register,
      StartTask.card,
      StartTask.wifi,
      StartTask.lectures,
    ]);
    expect(plan.classes, DateTime.utc(2027, 2, 8));
    final register = plan.step(StartTask.register)!.when as StartOn;
    expect(register.span.first, DateTime.utc(2027, 2, 4));
    expect(register.last, DateTime.utc(2027, 2, 5));
    expect(plan.next(startNow)!.task, StartTask.account);
  });

  test('somebody who comes back has less, and other days', () async {
    final plan = await _plan(commerceReturning);
    expect(_tasks(plan), [
      StartTask.fees,
      StartTask.register,
      StartTask.parking,
      StartTask.lectures,
    ]);
    final register = plan.step(StartTask.register)!.when as StartOn;
    expect(register.span.first, DateTime.utc(2027, 1, 11));
    expect(register.last, DateTime.utc(2027, 2, 12));
    expect(register.depends, isTrue);
  });

  test('international students pre-register first', () async {
    final plan = await _plan(commerceReturning.copyWith(international: true));
    expect(_tasks(plan).take(3), [
      StartTask.fees,
      StartTask.preRegister,
      StartTask.register,
    ]);
    final when = plan.step(StartTask.preRegister)!.when as StartOn;
    expect(when.span.from, isTrue);
    expect(when.last, isNull);
  });

  test('orientation for postgraduates only where there is one', () async {
    const law = StartWho(
      isNew: true,
      postgraduate: true,
      faculty: StartFaculty.law,
    );
    expect(_tasks(await _plan(law)), contains(StartTask.orientation));
    expect(
      _tasks(await _plan(law.copyWith(faculty: StartFaculty.science))),
      isNot(contains(StartTask.orientation)),
    );
  });

  test('a day that opens registration is not the only one', () async {
    final plan = await _plan(
      const StartWho(isNew: false, faculty: StartFaculty.health),
    );
    final when = plan.step(StartTask.register)!.when as StartOn;
    expect(when.span.from, isTrue);
    expect(when.last, DateTime.utc(2027, 2, 12));
  });

  test('last year’s pages give no days', () async {
    final plan = await _plan(scienceFirstYear, pages: oldStartPages());
    expect(plan.step(StartTask.register)!.when, isA<StartNotYet>());
    expect(plan.step(StartTask.fees)!.when, isA<StartNotYet>());
    // The calendar for the whole year is out long before.
    expect(plan.step(StartTask.orientation)!.when, isA<StartOn>());
    expect(plan.classes, DateTime.utc(2027, 2, 8));
    expect(_tasks(plan).last, StartTask.lectures);
  });

  test('a faculty that is late has the days of all of them', () async {
    final plan = await _plan(
      scienceFirstYear,
      pages: {
        ...startPages(),
        OfficialPage.registrationScience: sciencePage(2026),
      },
    );
    final when = plan.step(StartTask.register)!.when as StartOn;
    expect(when.all, isTrue);
    expect(when.span.first, DateTime.utc(2027, 1, 18));
  });

  test('a page that did not load is not one without dates', () async {
    final plan = await _plan(scienceFirstYear, pages: const {});
    final when = plan.step(StartTask.register)!.when;
    expect(when, isA<StartUnread>());
    expect((when as StartUnread).failed, isTrue);
    expect(
      StartPlan(
        year: 2027,
        who: scienceFirstYear,
        now: startNow,
      ).step(StartTask.register)!.when,
      isA<StartUnread>().having((when) => when.failed, 'failed', isFalse),
    );
  });

  group('What is next', () {
    test('skips what is done and what is not for them', () async {
      final plan = await _plan(
        commerceReturning,
        done: {StartTask.fees},
        skipped: {StartTask.parking},
      );
      expect(plan.next(startNow)!.task, StartTask.register);
      expect((plan.doneCount, plan.count), (1, 3));
      expect(plan.isComplete, isFalse);
    });

    test('nothing is ticked by itself, and an event can be over', () async {
      final now = DateTime.utc(2027, 2, 9, 9);
      final plan = await _plan(scienceFirstYear, now: now);
      expect(plan.doneCount, 0);
      expect(plan.step(StartTask.orientation)!.state, StartState.over);
      expect(plan.step(StartTask.register)!.state, StartState.open);
    });

    test('registering comes before orientation on its day', () async {
      const done = {StartTask.account, StartTask.fees, StartTask.arrive};
      final before = DateTime.utc(2027, 1, 26, 9);
      final on = DateTime.utc(2027, 2, 4, 9);
      expect(
        (await _plan(
          scienceFirstYear,
          now: before,
          done: done,
        )).next(before)!.task,
        StartTask.orientation,
      );
      expect(
        (await _plan(scienceFirstYear, now: on, done: done)).next(on)!.task,
        StartTask.register,
      );
    });

    test('something with a day before something that waits for one', () async {
      final plan = await _plan(scienceFirstYear, pages: oldStartPages());
      expect(plan.next(startNow)!.task, StartTask.account);
      final later = await _plan(commerceReturning, pages: oldStartPages());
      expect(later.next(startNow)!.task, StartTask.lectures);
    });

    test('and nothing when all is done', () async {
      final plan = await _plan(
        commerceReturning,
        done: StartTask.values.toSet(),
      );
      expect(plan.next(startNow), isNull);
      expect(plan.isComplete, isTrue);
    });
  });

  test('the season', () {
    final classes = DateTime.utc(2027, 2, 8);
    expect(isStartSeason(DateTime.utc(2026, 11, 30), classes), isFalse);
    expect(isStartSeason(DateTime.utc(2026, 12, 1), classes), isTrue);
    expect(isStartSeason(DateTime.utc(2027, 2, 21, 23), classes), isTrue);
    expect(isStartSeason(DateTime.utc(2027, 2, 22), classes), isFalse);
    expect(isStartSeason(DateTime.utc(2027, 2, 27), null), isTrue);
    expect(isStartSeason(DateTime.utc(2027, 3, 1), null), isFalse);
    expect(startYear(DateTime.utc(2026, 12, 28)), 2027);
    expect(startYear(DateTime.utc(2027, 2, 1)), 2027);
  });
}
