import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'support/personal_fixture.dart';

DateTime day(int month, int day) => DateTime.utc(2026, month, day);

/// A phone without storage left. Reading still works.
class _FullPhone extends InMemorySharedPreferencesStore {
  _FullPhone() : super.empty();

  bool full = false;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      !full && await super.setValue(valueType, key, value);
}

Future<PersonalCalendar> open(
  PersonalPortal portal, [
  Map<String, Object>? saved,
]) async {
  if (saved != null) SharedPreferences.setMockInitialValues(saved);
  return PersonalCalendar(await SharedPreferences.getInstance(), portal);
}

List<String> days(PersonalCalendar calendar) => [
  for (final item in calendar.between(
    campusInstant(day(10, 1)),
    campusInstant(day(12, 31)),
  ))
    '${item.title} ${item.day.month}-${item.day.day}',
];

final weekly = PersonalEntry(
  id: 'tut',
  title: 'Tut',
  day: day(10, 22),
  from: 600,
  to: 660,
  repeat: WeeklyRepeat(weekdays: const [DateTime.thursday], until: day(11, 12)),
);

void main() {
  late SharedPreferences preferences;

  group('changing a repeat', () {
    late PersonalCalendar calendar;
    PersonalOccurrence on(int month, int date) => calendar.occurrence(
      'tut@2026-$month-${date.toString().padLeft(2, '0')}',
    )!;

    setUp(() async {
      calendar = await open(PersonalPortal(), {});
      await calendar.saveEntry(weekly);
    });

    test('one day only leaves the others alone', () async {
      final change = await calendar.changeOccurrence(
        on(10, 29),
        weekly.copyWith(title: 'Moved', day: day(10, 30)),
      );
      expect(days(calendar), [
        'Tut 10-22',
        'Moved 10-30',
        'Tut 11-5',
        'Tut 11-12',
      ]);
      expect(calendar.occurrence('tut@2026-10-29'), isNull);
      final own = calendar.occurrence('${change.entryId}@2026-10-30');
      expect(own?.title, 'Moved');
      await change.undo();
      expect(days(calendar), [
        'Tut 10-22',
        'Tut 10-29',
        'Tut 11-5',
        'Tut 11-12',
      ]);
    });

    test('this and all following', () async {
      // A day changed before keeps its own change.
      await calendar.changeOccurrence(
        on(11, 12),
        weekly.copyWith(title: 'Test', day: day(11, 12)),
      );
      final change = await calendar.changeOccurrence(
        on(11, 5),
        weekly.copyWith(title: 'Later', day: day(11, 5), from: 700, to: 760),
        scope: PersonalScope.thisAndFollowing,
      );
      expect(days(calendar), [
        'Tut 10-22',
        'Tut 10-29',
        'Later 11-5',
        'Test 11-12',
      ]);
      expect(calendar.entry(change.entryId!)?.title, 'Later');
      await change.undo();
      expect(days(calendar), [
        'Tut 10-22',
        'Tut 10-29',
        'Tut 11-5',
        'Test 11-12',
      ]);
    });

    test('from the first day on changes the entry itself', () async {
      await calendar.changeOccurrence(
        on(10, 22),
        weekly.copyWith(title: 'All'),
        scope: PersonalScope.thisAndFollowing,
      );
      expect(calendar.entries.single.id, 'tut');
      expect(days(calendar), hasLength(4));
    });

    test('deleting one day, the rest, or the last that is left', () async {
      final one = await calendar.removeOccurrence(on(10, 29));
      expect(days(calendar), ['Tut 10-22', 'Tut 11-5', 'Tut 11-12']);
      await calendar.removeOccurrence(
        on(11, 5),
        scope: PersonalScope.thisAndFollowing,
      );
      expect(days(calendar), ['Tut 10-22']);
      await calendar.removeOccurrence(on(10, 22));
      expect(calendar.isEmpty, isTrue);
      await one.undo();
      expect(days(calendar), hasLength(4));
    });

    test('a link of another feature survives every edit', () async {
      final linked = weekly.copyWith(link: 'study-plan:CSC2042S:2026-11');
      await calendar.saveEntry(linked);
      await calendar.changeOccurrence(
        on(10, 29),
        linked.copyWith(title: 'One', day: day(10, 29)),
      );
      await calendar.changeOccurrence(
        on(11, 5),
        linked.copyWith(title: 'Rest', day: day(11, 5)),
        scope: PersonalScope.thisAndFollowing,
      );
      expect(calendar.entries, hasLength(3));
      expect(calendar.entries.map((entry) => entry.link).toSet(), {
        'study-plan:CSC2042S:2026-11',
      });
    });

    test('removing every repeat removes the days changed too', () async {
      await calendar.changeOccurrence(
        on(10, 29),
        weekly.copyWith(title: 'Moved', day: day(10, 30)),
      );
      final change = await calendar.removeOccurrence(
        on(10, 22),
        scope: PersonalScope.thisAndFollowing,
      );
      expect(calendar.isEmpty, isTrue);
      await change.undo();
      expect(days(calendar), hasLength(4));
    });
  });

  test('tasks are ticked, unticked and deleted with a way back', () async {
    final calendar = await open(PersonalPortal(), {});
    await calendar.saveTask(task('t', 'Read', day: day(10, 21)));
    final done = await calendar.setTaskDone('t', true);
    expect(calendar.task('t')!.isDone, isTrue);
    expect(calendar.dueTasks(campusInstant(day(10, 30))), isEmpty);
    await done.undo();
    expect(calendar.dueTasks(campusInstant(day(10, 30))), hasLength(1));
    final gone = await calendar.removeTasks(['t']);
    expect(calendar.isEmpty, isTrue);
    await gone.undo();
    expect(calendar.task('t')!.title, 'Read');
  });

  test('an entry without a day opens where it happens next', () async {
    SharedPreferences.setMockInitialValues({});
    PersonalCalendar at(DateTime now) =>
        PersonalCalendar(preferences, PersonalPortal(), now: () => now);
    preferences = await SharedPreferences.getInstance();
    await at(day(10, 1)).saveEntry(weekly);
    expect(at(day(10, 1)).occurrence('tut')!.day, day(10, 22));
    expect(at(day(10, 30)).occurrence('tut')!.day, day(11, 5));
    expect(at(day(12, 1)).occurrence('tut')!.day, day(10, 22));
    expect(at(day(10, 1)).occurrence('gone'), isNull);
  });

  test('changes made at once all arrive', () async {
    final calendar = await open(PersonalPortal(), {});
    await Future.wait([
      for (var i = 0; i < 20; i++) calendar.saveTask(task('t$i', 'Task $i')),
    ]);
    final again = await open(PersonalPortal());
    expect(again.tasks, hasLength(20));
    expect({for (var i = 0; i < 500; i++) again.newId()}, hasLength(500));
  });

  group('accounts', () {
    test('never see each other’s entries, nor a visitor’s', () async {
      final portal = PersonalPortal(student: 'one');
      final calendar = await open(portal, {});
      await calendar.saveTask(task('a', 'Of one'));

      calendar.signedOut();
      portal.leave();
      expect(calendar.isVisitor, isTrue);
      expect(calendar.isEmpty, isTrue);

      portal.signIn('two');
      expect(calendar.isEmpty, isTrue);
      expect(calendar.fromVisitor, isNull);
      await calendar.saveTask(task('b', 'Of two'));

      calendar.signedOut();
      portal.leave();
      portal.signIn('one');
      expect(calendar.tasks.single.title, 'Of one');
      // Whose they are is not written down in the clear.
      final preferences = await SharedPreferences.getInstance();
      for (final key in preferences.getKeys()) {
        expect(key, isNot(endsWith('.one')));
        expect(preferences.get(key), isNot('one'));
      }
    });

    test(
      'an expired session is not a sign-out, also after a restart',
      () async {
        final portal = PersonalPortal(student: 'one');
        final calendar = await open(portal, {});
        await calendar.saveTask(task('a', 'Mine'));
        portal.expire();
        expect(calendar.lapsed, isTrue);
        expect(calendar.tasks, hasLength(1));
        await calendar.saveTask(task('b', 'Offline'));

        final restarted = await open(PersonalPortal());
        expect(restarted.lapsed, isTrue);
        expect(restarted.tasks, hasLength(2));
        restarted.signedOut();
        expect(restarted.isEmpty, isTrue);
        expect(restarted.lapsed, isFalse);
      },
    );

    test('a start without a signal is neither expired nor a visitor', () async {
      final calendar = await open(PersonalPortal(student: 'one'), {});
      await calendar.saveTask(task('a', 'Mine'));

      final portal = PersonalPortal();
      final restarted = await open(portal);
      portal.startOffline('one');
      expect(restarted.lapsed, isFalse);
      expect(restarted.isVisitor, isFalse);
      expect(restarted.tasks.single.title, 'Mine');
      await restarted.saveTask(task('b', 'Without a signal'));

      var told = 0;
      restarted.addListener(() => told++);
      portal.signIn('one');
      expect(told, 1);
      expect(restarted.tasks, hasLength(2));
    });

    test('an account from before Ridge kept entries opens its own', () async {
      final calendar = await open(PersonalPortal()..startOffline('one'), {});
      expect(calendar.isVisitor, isFalse);
      await calendar.saveTask(task('a', 'Mine'));
      final other = await open(PersonalPortal(student: 'one'));
      expect(other.tasks.single.title, 'Mine');
    });

    test('an undo after a sign-out goes to the right student', () async {
      final portal = PersonalPortal(student: 'one');
      final calendar = await open(portal, {});
      await calendar.saveTask(task('a', 'Mine'));
      final change = await calendar.removeTasks(['a']);
      calendar.signedOut();
      portal.leave();
      await change.undo();
      expect(calendar.isEmpty, isTrue);
      portal.signIn('one');
      expect(calendar.tasks.single.title, 'Mine');
    });

    test('find and delete reach one account only', () async {
      final portal = PersonalPortal(student: 'one');
      final calendar = await open(portal, {});
      expect(await calendar.find('one'), isEmpty);
      await calendar.saveEntry(weekly);
      expect(await calendar.find('one'), ['calendar entries']);
      expect(await calendar.find(), ['calendar entries']);
      expect(await calendar.find('two'), isEmpty);
      calendar.signedOut();
      portal.leave();
      await calendar.saveTask(task('v', 'Of a visitor'));
      await calendar.delete('one');
      expect(await calendar.find('one'), isEmpty);
      expect(calendar.tasks, hasLength(1));
      portal.signIn('one');
      expect(calendar.entries, isEmpty);
    });

    test('signing out through the store hides and keeps', () async {
      final portal = PersonalPortal(student: 'one');
      final store = await personalStore(portal: portal);
      await store.personal.saveTask(task('a', 'Mine'));
      await store.signOut();
      expect(store.personal.isVisitor, isTrue);
      expect(store.personal.isEmpty, isTrue);
      portal.signIn('one');
      expect(store.personal.tasks.single.title, 'Mine');
    });
  });

  group('what a visitor added', () {
    test('is offered once, and stays available after “not now”', () async {
      final portal = PersonalPortal();
      final calendar = await open(portal, {});
      await calendar.saveEntry(weekly);
      expect(calendar.fromVisitor, isNull);
      // Whose account it is has to be certain first.
      portal.startOffline('one');
      expect(calendar.fromVisitor, isNull);
      portal.signIn('one');
      expect(calendar.offersVisitorItems, isTrue);
      expect(calendar.isEmpty, isTrue);
      await calendar.leaveVisitorItems();
      expect(calendar.offersVisitorItems, isFalse);
      expect(calendar.fromVisitor!.entries, hasLength(1));

      // Something new is worth asking about again.
      calendar.signedOut();
      portal.leave();
      await calendar.saveTask(task('v', 'New'));
      portal.signIn('one');
      expect(calendar.offersVisitorItems, isTrue);
    });

    test('moves into the account, next to what is there', () async {
      final portal = PersonalPortal();
      final calendar = await open(portal, {});
      await calendar.saveEntry(weekly);
      portal.signIn('one');
      await calendar.saveTask(task('a', 'Already here'));
      await calendar.bringVisitorItems();
      expect(calendar.entries, hasLength(1));
      expect(calendar.tasks, hasLength(1));
      expect(calendar.fromVisitor, isNull);
      calendar.signedOut();
      portal.leave();
      expect(calendar.isEmpty, isTrue);
    });

    test('is in both places at worst, and can be brought again', () async {
      final portal = PersonalPortal();
      final calendar = await open(portal, {});
      await calendar.saveEntry(weekly);
      final preferences = await SharedPreferences.getInstance();
      final waiting = preferences.getString('personal.v1.visitor')!;
      portal.signIn('one');
      await calendar.bringVisitorItems();
      // As if Ridge had been stopped between the two writes.
      await preferences.setString('personal.v1.visitor', waiting);
      final again = await open(PersonalPortal(student: 'one'));
      expect(again.entries, hasLength(1));
      await again.bringVisitorItems();
      expect(again.entries, hasLength(1));
      expect(again.fromVisitor, isNull);
    });
  });

  group('storage', () {
    String saved(Iterable<PersonalTask> tasks) =>
        PersonalDocument(tasks: {for (final task in tasks) task.id: task})
            .encode();

    test('a full phone changes nothing, and says so', () async {
      SharedPreferences.setMockInitialValues({});
      final phone = _FullPhone();
      SharedPreferencesStorePlatform.instance = phone;
      final calendar = PersonalCalendar(
        await SharedPreferences.getInstance(),
        PersonalPortal(),
      );
      await calendar.saveTask(task('a', 'Saved'));
      phone.full = true;
      await expectLater(
        calendar.saveTask(task('b', 'Lost')),
        throwsA(isA<PersonalSaveException>()),
      );
      expect(calendar.tasks.single.title, 'Saved');
      phone.full = false;
      await calendar.saveTask(task('b', 'Works again'));
      expect(calendar.tasks, hasLength(2));
    });

    test('a damaged copy gives way to the one before, and is kept', () async {
      const damaged = '{"version":1,"tasks":[{"id"';
      final calendar = await open(PersonalPortal(), {
        'personal.v1.visitor': damaged,
        'personal.v1.visitor.previous': saved([task('a', 'Earlier')]),
      });
      expect(calendar.problem, PersonalProblem.olderCopy);
      expect(calendar.tasks.single.title, 'Earlier');
      await calendar.acknowledgeProblem();
      expect(calendar.problem, isNull);

      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getStringList('personal.v1.visitor.damaged'), [
        damaged,
      ]);
      expect((await open(PersonalPortal())).problem, isNull);
    });

    test('damage beyond repair is reported and never overwritten', () async {
      final calendar = await open(PersonalPortal(), {
        'personal.v1.visitor': 'nonsense',
      });
      expect(calendar.problem, PersonalProblem.unreadable);
      expect(await calendar.find(), ['calendar entries', 'tasks']);
      await calendar.saveTask(task('a', 'New'));
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getStringList('personal.v1.visitor.damaged'), [
        'nonsense',
      ]);
      expect((await open(PersonalPortal())).tasks.single.title, 'New');
    });

    test('one damaged item does not take the others with it', () async {
      final source = jsonEncode({
        'version': 1,
        'tasks': [
          task('a', 'Good').toJson(),
          {'id': 'b'},
        ],
      });
      final calendar = await open(PersonalPortal(), {
        'personal.v1.visitor': source,
      });
      expect(calendar.problem, PersonalProblem.partlyRead);
      expect(calendar.tasks.single.title, 'Good');
      await calendar.saveTask(task('c', 'More'));
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getStringList('personal.v1.visitor.damaged'), [
        source,
      ]);
    });

    test('a newer version is left alone', () async {
      const newer = '{"version":9,"entries":{}}';
      final calendar = await open(PersonalPortal(), {
        'personal.v1.visitor': newer,
      });
      expect(calendar.problem, PersonalProblem.newerVersion);
      await expectLater(
        calendar.saveTask(task('a', 'New')),
        throwsA(isA<PersonalSaveException>()),
      );
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getString('personal.v1.visitor'), newer);
    });
  });
}
