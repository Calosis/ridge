import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/data/amathuba/amathuba_learning.dart';
import 'package:ridge/features/amathuba/amathuba_account.dart';
import 'package:ridge/features/amathuba/course_pins.dart';
import 'package:ridge/features/amathuba/updates_seen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/amathuba_fixtures.dart';

AmathubaUpdate _update(String id, int day) => AmathubaUpdate.fromJson({
  '__typename': 'AnnouncementAlert',
  'id': id,
  'date': DateTime.utc(2026, 11, day, 10).toIso8601String(),
});

final _course = AmathubaCourse.fromJson({
  'organization': {'id': 'course', 'name': 'CSC2002S 2026 | Computer Science'},
});

/// A connection of the student with this number.
Future<AmathubaClient> _signedIn(int student) => learningClient(
  (request) async => request.url.path.endsWith('/users/whoami')
      ? learningResponse({'Identifier': '$student'})
      : http.Response('', 404),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.utc(2026, 11, 20);
  late AmathubaAccount account;
  late UpdatesSeen seen;
  late CoursePins pins;

  /// Ridge as it starts, with what is stored on the phone.
  Future<void> start() async {
    account = AmathubaAccount();
    seen = UpdatesSeen(account: account);
    pins = CoursePins(account: account);
    await seen.load();
    await pins.load();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await start();
  });

  test('a connection that ended shows nothing to the next student', () async {
    await account.identify(await _signedIn(1));
    await seen.begin([_update('first', 10)], now);
    await seen.open(_update('read', 15));
    expect(await pins.toggle(_course), isTrue);
    expect(seen.isNew(_update('unread', 15)), isTrue);

    // Amathuba ends it. At once nothing of the first student is left to see.
    final ended = account.ended();
    expect(pins.contains(_course), isFalse);
    expect(seen.since, isNull);
    expect(seen.isNew(_update('unread', 15)), isFalse);
    await ended;

    // A different student signs in, also after Ridge was closed in between.
    await start();
    expect(pins.contains(_course), isFalse);
    await account.identify(await _signedIn(2), again: true);
    await seen.load();
    await pins.load();
    expect(account.id, '2');
    expect(pins.contains(_course), isFalse);
    expect(seen.since, isNull);
    await seen.begin([_update('theirs', 18)], now);
    expect(seen.isNew(_update('unread', 15)), isFalse);

    // The first student comes back and finds everything as it was.
    await account.ended();
    await account.identify(await _signedIn(1), again: true);
    await seen.load();
    await pins.load();
    expect(pins.contains(_course), isTrue);
    expect(seen.since, DateTime.utc(2026, 11, 10, 10));
    expect(seen.isNew(_update('unread', 15)), isTrue);
    expect(seen.isNew(_update('read', 15)), isFalse);
  });

  test('a sign-in never trusts who was here before', () async {
    await account.identify(await _signedIn(1));
    await pins.toggle(_course);
    // As if the end of the first connection had never been noticed.
    await account.identify(await _signedIn(2), again: true);
    await pins.load();
    expect(account.id, '2');
    expect(pins.contains(_course), isFalse);
  });

  test('a restart knows the student without asking', () async {
    await account.identify(await _signedIn(1));
    await pins.toggle(_course);
    await start();
    expect(account.id, '1');
    expect(pins.contains(_course), isTrue);
    var requests = 0;
    await account.identify(
      await learningClient((request) async {
        requests++;
        return http.Response('', 404);
      }),
    );
    expect(requests, 0);
  });

  test('an unknown student has nothing, and nothing is kept', () async {
    // Amathuba does not answer the question.
    await account.identify(
      await learningClient((request) async => http.Response('', 503)),
    );
    expect(account.id, isNull);
    await seen.begin([_update('first', 10)], now);
    expect(seen.since, isNull);
    expect(await pins.toggle(_course), isFalse);
    expect(
      (await SharedPreferences.getInstance()).getKeys(),
      isNot(contains(startsWith('amathuba.'))),
    );
  });

  test('a late answer about the last student is dropped', () async {
    final asked = Completer<void>(), answer = Completer<http.Response>();
    final client = await learningClient((request) {
      if (!request.url.path.endsWith('/users/whoami')) {
        return Future.value(http.Response('', 404));
      }
      asked.complete();
      return answer.future;
    });
    final identified = account.identify(client);
    await asked.future;
    await client.disconnect();
    await account.ended();
    answer.complete(learningResponse({'Identifier': '1'}));
    await identified;
    expect(account.id, isNull);
    expect(
      (await SharedPreferences.getInstance()).getString('amathuba.account.v1'),
      isNull,
    );
  });

  test('signing out removes the copies of every student', () async {
    for (final student in [1, 2]) {
      await account.identify(await _signedIn(student), again: true);
      await pins.toggle(_course);
      await seen.begin([_update('first', 10)], now);
    }
    // From before the copies were kept apart.
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('amathuba.coursePins.v1', '{"course":true}');
    // While a load is still running.
    final loading = pins.load();
    await Future.wait([account.ended(), seen.forget(), pins.forget()]);
    await loading;
    expect(pins.contains(_course), isFalse);
    expect(preferences.getKeys(), isEmpty);
  });

  test(
    'signing out during a load leaves nothing for the next account',
    () async {
      SharedPreferences.setMockInitialValues({
        'amathuba.account.v1': '1',
        'amathuba.updatesSeen.v2.1':
            '{"since":"2026-11-10T00:00:00.000Z","opened":["read"]}',
      });
      // Only this is told to forget, as the inbox does it.
      final inbox = UpdatesSeen(account: AmathubaAccount());
      final loading = inbox.load();
      await inbox.forget();
      await loading;
      expect(inbox.since, isNull);
      expect(inbox.isNew(_update('new', 15)), isFalse);
      final next = UpdatesSeen(account: AmathubaAccount());
      await next.load();
      expect(next.since, isNull);
    },
  );

  test(
    'a change on its way to the phone does not survive signing out',
    () async {
      await account.identify(await _signedIn(1));
      final saving = pins.toggle(_course);
      await Future.wait([saving, pins.forget()]);
      expect(pins.contains(_course), isFalse);
      expect(
        (await SharedPreferences.getInstance()).getKeys(),
        isNot(contains(startsWith('amathuba.coursePins'))),
      );
    },
  );

  test('without saved state counting starts at the first list', () async {
    await account.identify(await _signedIn(1));
    await seen.begin([_update('first', 15)], now);
    expect(seen.isNew(_update('first', 15)), isFalse);
    expect(seen.isNew(_update('later', 16)), isTrue);
    await seen.open(_update('later', 16));
    expect(seen.isNew(_update('later', 16)), isFalse);
  });

  test('a first list never overwrites what was already remembered', () async {
    SharedPreferences.setMockInitialValues({
      'amathuba.account.v1': '1',
      'amathuba.updatesSeen.v2.1':
          '{"since":"2026-11-10T00:00:00.000Z","opened":["read"]}',
    });
    // The inbox can have its list before anything asked for the saved state.
    final inbox = UpdatesSeen(account: AmathubaAccount());
    await inbox.begin([_update('new', 15)], now);
    expect(inbox.since, DateTime.utc(2026, 11, 10));
    expect(inbox.isNew(_update('new', 15)), isTrue);
    expect(inbox.isNew(_update('read', 15)), isFalse);
    expect(inbox.isNew(_update('old', 9)), isFalse);
  });
}
