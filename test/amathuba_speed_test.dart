import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/api/amathuba/page_trail.dart';
import 'package:ridge/data/amathuba/amathuba_overview.dart';
import 'package:ridge/data/amathuba/request_room.dart';

import 'amathuba_overview_test.dart' show overviewCourse;
import 'support/amathuba_fixtures.dart';

final _start = DateTime.utc(2026, 11, 15, 8);

/// Amathuba as slow as it is on a phone, in fake time.
class _Slow {
  _Slow(this.tester);

  final WidgetTester tester;
  int coursePages = 3;

  /// The updates, newest first, on pages of four.
  List<Map<String, Object?>> updates = [for (var i = 0; i < 12; i++) news(i)];
  String? fails;
  final asked = <({String name, int at})>[];
  int now = 0;
  int running = 0;
  int most = 0;

  final delays = {
    'EnrollmentPage': 1500,
    'ActivitiesSnapshot': 900,
    'UpdateAlertsPage': 500,
    'UserGrade': 350,
    'versions': 300,
    'forums': 400,
    'group': 450,
  };

  DateTime get time => _start.add(Duration(milliseconds: now));

  static Map<String, Object?> news(num hoursAgo, {String? grade}) => {
    'id': 'news $hoursAgo',
    'message': 'News',
    'date': _start
        .subtract(Duration(minutes: (hoursAgo * 60).round()))
        .toIso8601String(),
    'organization': {'id': 'c-0-1', 'name': 'Course'},
    'gradeId': ?grade,
  };

  Future<AmathubaClient> client() async {
    signedIn();
    final api = AmathubaClient(
      httpClient: MockClient(_answer),
      removeWebSignIn: () async => true,
    );
    await api.restore();
    return api;
  }

  void signedIn() => FlutterSecureStorage.setMockInitialValues({
    'amathuba.mobile.oauth.v1': jsonEncode({
      'access': 'own-access',
      'refresh': 'own-refresh',
      'expires': '2099-01-01T00:00:00Z',
    }),
  });

  /// How often each thing was asked for since the last time.
  Map<String, int> take() {
    final counts = <String, int>{};
    for (final request in asked) {
      final name = request.name.split(' ').first;
      counts[name] = (counts[name] ?? 0) + 1;
    }
    asked.clear();
    return counts;
  }

  Future<http.Response> _answer(http.Request request) async {
    final path = request.url.path;
    final body = path == '/graphql' ? jsonDecode(request.body) as Map : null;
    final place = (body?['variables'] as Map?)?['id'];
    final name =
        body?['operationName'] as String? ??
        ['versions', 'group', 'forums'].firstWhere(path.contains);
    asked.add((name: place == null ? name : '$name $place', at: now));
    if (++running > most) most = running;
    await Future<void>.delayed(Duration(milliseconds: delays[name] ?? 400));
    running--;
    if (name == fails) return http.Response('', 503);

    final page = place == null ? 0 : int.parse('$place');
    return learningResponse(switch (name) {
      'versions' => apiVersions,
      'forums' => [
        {'ForumId': 2, 'Name': 'Questions'},
      ],
      'group' => {
        'Objects': [groupFixture(8)],
        'Next': null,
      },
      _ => {
        'data': switch (name) {
          'EnrollmentPage' => {
            'enrollmentPage': {
              'enrollments': [
                for (var i = 0; i < 3; i++)
                  overviewCourse('c-$page-$i', 2026 - page),
              ],
              'next': page + 1 < coursePages ? '${page + 1}' : null,
            },
          },
          'ActivitiesSnapshot' => {
            'previous': <Object>[],
            'recent': <Object>[],
            'upcoming': [_task('quiz', 48)],
          },
          'UpdateAlertsPage' => {
            'updateAlertsPage': {
              'alerts': updates.skip(page * 4).take(4).toList(),
              'next': (page + 1) * 4 < updates.length ? '${page + 1}' : null,
            },
          },
          _ => {
            'userGrade': {'id': 'g', 'name': 'Practical', 'value': '18 / 20'},
          },
        },
      },
    });
  }

  Future<void> pass(int milliseconds) async {
    for (var i = 0; i < milliseconds; i += 10) {
      now += 10;
      await tester.pump(const Duration(milliseconds: 10));
      // The end of an answer's stream comes from outside of fake time.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
  }

  /// Lets time pass until [done], and says how long it took.
  Future<int> until(bool Function() done) async {
    final from = now;
    while (!done()) {
      await pass(10);
      if (now - from > 60000) fail('still waiting');
    }
    return now - from;
  }

  Future<void> untilQuiet() async {
    do {
      await pass(30);
    } while (running > 0);
  }
}

Map<String, Object?> _task(String id, int hours) => {
  'id': id,
  'dueDate': _start.add(Duration(hours: hours)).toIso8601String(),
  'source': {'name': id},
};

void main() {
  /// A page with everything it shows, and the numbers it went through.
  Future<(_Slow, AmathubaClient, AmathubaOverviewController, List<int>)> open(
    WidgetTester tester, {
    RememberedWork? Function()? lastWork,
  }) async {
    final slow = _Slow(tester);
    final api = await slow.client();
    final overview = AmathubaOverviewController(
      api,
      now: () => slow.time,
      lastWork: lastWork,
    );
    addTearDown(overview.dispose);
    final numbers = <int>[];
    overview.addListener(() {
      final number = overview.refreshPercent;
      if (overview.refreshing && numbers.lastOrNull != number) {
        numbers.add(number);
      }
    });
    return (slow, api, overview, numbers);
  }

  testWidgets('a refresh asks for each thing once, four at a time at most', (
    tester,
  ) async {
    final (slow, api, overview, numbers) = await open(tester);
    slow.updates[1] = _Slow.news(1, grade: 'first');

    // The notices want the deadlines and the updates as well.
    unawaited(overview.refresh());
    unawaited(api.activitySnapshot(slow.time));
    unawaited(api.updates(preferCached: true));
    final first = await slow.until(() => !overview.refreshing);
    await slow.untilQuiet();
    expect(slow.take(), {
      'EnrollmentPage': 3,
      'ActivitiesSnapshot': 1,
      // Older ones are looked through for the last three marks, once.
      'UpdateAlertsPage': 3,
      'UserGrade': 1,
      'versions': 1,
      'group': 1,
    });
    expect(slow.most, lessThanOrEqualTo(RequestRoom.size));
    expect(numbers, orderedEquals([...numbers]..sort()));
    expect(numbers.toSet().length, greaterThan(4), reason: '$numbers');

    numbers.clear();
    unawaited(overview.refresh());
    final second = await slow.until(() => !overview.refreshing);
    // Page two is on its way together with page one.
    expect(second, lessThan(first - slow.delays['EnrollmentPage']! + 100));
    await slow.untilQuiet();
    expect(slow.take(), {
      'EnrollmentPage': 3,
      'ActivitiesSnapshot': 1,
      'UpdateAlertsPage': 1,
      'UserGrade': 1,
      'group': 1,
    });
    expect(slow.most, lessThanOrEqualTo(RequestRoom.size));
    expect(numbers, orderedEquals([...numbers]..sort()));

    // More courses than the last time do not turn the number back.
    slow.coursePages = 6;
    numbers.clear();
    unawaited(overview.refresh());
    await slow.until(() => !overview.refreshing);
    expect(numbers, orderedEquals([...numbers]..sort()));
    expect(overview.refreshPercent, 100);
    expect(overview.courses.value, hasLength(18));
    await slow.untilQuiet();
    expect(slow.take()['EnrollmentPage'], 6);
  });

  testWidgets('slow deadlines hold nothing else up', (tester) async {
    final (slow, _, overview, _) = await open(tester);
    slow.delays['ActivitiesSnapshot'] = 12500;
    unawaited(overview.refresh());
    expect(await slow.until(() => !overview.refreshing), lessThan(5000));
    expect(overview.refreshPercent, 100);
    expect(overview.courses.value, isNotEmpty);
    expect(overview.updates.value, isNotEmpty);
    expect(overview.work.value, isNull, reason: 'unknown, not empty');
    expect(overview.work.loading, isTrue);
    expect(overview.workIsLate, isFalse, reason: 'it may come any moment');
    // Whoever opens the tab now does not start again.
    expect(overview.needsRefresh, isFalse);
    await slow.pass(1100);
    expect(overview.workIsLate, isTrue);

    // Pulling again does not ask a second time for what is on its way.
    unawaited(overview.refresh());
    await slow.until(() => !overview.refreshing);
    expect(overview.work.loading, isTrue);
    await slow.until(() => !overview.work.loading);
    expect(slow.now, lessThan(12700));
    expect(overview.work.value, hasLength(1));
    expect(overview.work.synced, _start, reason: 'the moment it is about');
    expect(overview.workIsLate, isFalse);
    await slow.untilQuiet();
    expect(slow.take()['ActivitiesSnapshot'], 1);
  });

  testWidgets('what is asked for early is not asked for again', (tester) async {
    final (slow, api, overview, _) = await open(tester);
    unawaited(overview.warmUp());
    unawaited(overview.warmUp());
    unawaited(api.activitySnapshot(slow.time));
    await slow.untilQuiet();
    expect(slow.take(), {'ActivitiesSnapshot': 1});
    expect(overview.workPreview, hasLength(1));

    unawaited(overview.warmUp());
    unawaited(overview.refresh(asked: false));
    await slow.until(() => !overview.refreshing);
    await slow.untilQuiet();
    expect(slow.take().containsKey('ActivitiesSnapshot'), isFalse);

    // The student wants to know.
    unawaited(overview.refresh());
    await slow.until(() => !overview.refreshing);
    await slow.untilQuiet();
    expect(slow.take()['ActivitiesSnapshot'], 1);
  });

  testWidgets('an answer for one sign-in is never one for the next', (
    tester,
  ) async {
    final (slow, api, _, _) = await open(tester);
    api.activitySnapshot(slow.time).ignore();
    await slow.pass(100);
    await tester.runAsync(() async {
      await api.disconnect();
      slow.signedIn();
      await api.restore();
    });
    unawaited(api.activitySnapshot(slow.time));
    await slow.untilQuiet();
    expect(slow.take()['ActivitiesSnapshot'], 2);
  });

  group('deadlines from the last time', () {
    RememberedWork last() => RememberedWork([
      for (final (id, hours) in [('past', -2), ('coming', 30)])
        AmathubaActivity.fromJson(_task(id, hours)),
    ], _start.subtract(const Duration(hours: 20)));

    testWidgets('stand in until the answer is here', (tester) async {
      final (slow, _, overview, _) = await open(tester, lastWork: last);
      unawaited(overview.refresh());
      expect(overview.work.value!.map((item) => item.id), ['coming']);
      expect(overview.workIsRemembered, isTrue);
      // Home, the notices and the widgets hear nothing of them, and the page
      // does not call itself up to date.
      expect(overview.workPreview, isNull);
      expect(overview.lastSynced, isNull);
      await slow.until(() => !overview.work.loading);
      expect(overview.work.value!.map((item) => item.id), ['quiz']);
      expect(overview.workIsRemembered, isFalse);
      expect(overview.workPreview, hasLength(1));
      await slow.untilQuiet();
    });

    testWidgets('stay what they are when no answer comes', (tester) async {
      final (slow, _, overview, _) = await open(tester, lastWork: last);
      slow.fails = 'ActivitiesSnapshot';
      unawaited(overview.refresh());
      await slow.until(() => !overview.work.loading && !overview.refreshing);
      expect(overview.work.trouble, isNotNull);
      expect(overview.work.value, hasLength(1));
      expect(overview.workIsRemembered, isTrue);
      expect(overview.workPreview, isNull);
      await slow.untilQuiet();
    });

    testWidgets('can come later, and go with the student', (tester) async {
      RememberedWork? known;
      final (slow, _, overview, _) = await open(tester, lastWork: () => known);
      unawaited(overview.refresh());
      expect(overview.work.value, isNull);
      known = last();
      overview.recallWork();
      expect(overview.work.value, hasLength(1));
      known = null;
      overview.recallWork();
      expect(overview.work.value, isNull);
      expect(overview.work.synced, isNull);
      await slow.until(() => !overview.refreshing);
      await slow.untilQuiet();
    });

    test('none left is not the same as none', () {
      expect(last().stillTrue(_start.add(const Duration(days: 3))), isNull);
    });
  });

  group('the last three marks', () {
    Future<List<String?>> marks(
      _Slow slow,
      AmathubaOverviewController overview,
    ) async {
      unawaited(overview.refresh());
      await slow.until(
        () => !overview.refreshing && !overview.releasedMarksLoading,
      );
      await slow.untilQuiet();
      return [for (final mark in overview.releasedMarks) mark.update.gradeId];
    }

    testWidgets('are found without reading older updates again', (
      tester,
    ) async {
      final (slow, _, overview, _) = await open(tester);
      slow.updates[1] = _Slow.news(1, grade: 'b');
      slow.updates[9] = _Slow.news(9, grade: 'a');
      expect(await marks(slow, overview), ['b', 'a']);
      expect(slow.take()['UpdateAlertsPage'], 3);

      expect(await marks(slow, overview), ['b', 'a']);
      expect(slow.take()['UpdateAlertsPage'], 1);

      slow.updates.insert(0, _Slow.news(.5, grade: 'c'));
      expect(await marks(slow, overview), ['c', 'b', 'a']);
      expect(slow.take()['UpdateAlertsPage'], 1);
    });

    testWidgets('are looked for from the start when one was withdrawn', (
      tester,
    ) async {
      final (slow, _, overview, _) = await open(tester);
      slow.updates[1] = _Slow.news(1, grade: 'b');
      slow.updates[9] = _Slow.news(9, grade: 'a');
      await marks(slow, overview);
      slow.updates.removeAt(1);
      slow.take();
      expect(await marks(slow, overview), ['a']);
      expect(slow.take()['UpdateAlertsPage'], 3);

      // Its update can also stay behind without it.
      slow.updates.insert(1, _Slow.news(1, grade: 'c'));
      expect(await marks(slow, overview), ['c', 'a']);
      slow.updates[1] = _Slow.news(1);
      expect(await marks(slow, overview), ['a']);
    });
  });

  group('pages that each name the next one', () {
    late PageTrail trail;
    late List<String> asked;

    /// The list as it is now: each page with the place it is at.
    Future<List<String>> read(
      Map<String?, String?> pages, {
      Set<String?> broken = const {},
    }) => trail.walk('pages', (place) async {
      asked.add(place ?? 'first');
      await Future<void>.delayed(Duration.zero);
      if (broken.contains(place)) throw const AmathubaException('No answer');
      return (items: ['on ${place ?? 'first'}'], next: pages[place]);
    });

    setUp(() {
      trail = PageTrail();
      asked = [];
    });

    test(
      'are the same list as when read in turn, with no more requests',
      () async {
        final pages = {null: 'a', 'a': 'b', 'b': null};
        for (var i = 0; i < 3; i++) {
          asked.clear();
          expect(await read(pages), ['on first', 'on a', 'on b']);
          expect(asked, ['first', 'a', 'b']);
        }
        expect(trail.expected, 3);
      },
    );

    test('in other places cost one request in vain, once', () async {
      await read({null: 'a', 'a': 'b', 'b': null});
      asked.clear();
      final moved = {null: 'x', 'x': 'y', 'y': null};
      expect(await read(moved), ['on first', 'on x', 'on y']);
      expect(asked, ['first', 'a', 'x', 'y']);
      asked.clear();
      // Not trusted again before they have stayed where they are.
      expect(await read(moved), ['on first', 'on x', 'on y']);
      expect(asked, ['first', 'x', 'y']);
    });

    test('can become fewer and more', () async {
      await read({null: 'a', 'a': 'b', 'b': null});
      expect(await read({null: null}), ['on first']);
      expect(await read({null: 'a', 'a': null}), ['on first', 'on a']);
      expect(await read({null: 'a', 'a': 'b', 'b': 'c', 'c': null}), [
        'on first',
        'on a',
        'on b',
        'on c',
      ]);
    });

    test('that fail or do not end are no list', () async {
      final pages = {null: 'a', 'a': 'b', 'b': null};
      await read(pages);
      await expectLater(
        read(pages, broken: {'a'}),
        throwsA(isA<AmathubaException>()),
      );
      // One that was asked for ahead and is not needed may fail.
      expect(await read({null: null}, broken: {'a'}), ['on first']);
      await expectLater(
        read({null: 'a', 'a': 'a'}),
        throwsA(isA<AmathubaException>()),
      );
    });

    test('are forgotten with the sign-in', () async {
      await read({null: 'a', 'a': null});
      trail.forget();
      expect(trail.expected, 1);
      asked.clear();
      await read({null: 'z', 'z': null});
      expect(asked, ['first', 'z']);
    });
  });

  test('details wait for room, and what a page needs does not', () async {
    final room = RequestRoom(), order = <String>[];
    final gates = <String, Completer<void>>{};
    Future<void> Function() ask(String name) => () {
      order.add(name);
      return (gates[name] = Completer()).future;
    };

    room.first(ask('courses'), requests: 2).ignore();
    unawaited(room.first(ask('updates')));
    unawaited(room.later(ask('mark 1')));
    unawaited(room.later(ask('mark 2')));
    unawaited(room.later(ask('mark 3')));
    await pumpEventQueue();
    expect(order, ['courses', 'updates', 'mark 1']);
    unawaited(room.first(ask('deadlines')));
    expect(order.last, 'deadlines');
    gates['mark 1']!.complete();
    await pumpEventQueue();
    expect(order.length, 4, reason: 'still four on their way');
    gates['courses']!.completeError('no answer');
    await pumpEventQueue();
    expect(order.skip(4), ['mark 2', 'mark 3']);
  });
}
