import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/core/home_widgets/coursework_feed.dart';
import 'package:ridge/data/amathuba/amathuba_overview.dart';

import 'support/amathuba_fixtures.dart';

/// Amathuba is asked for two weeks at once. The second one is a gift: without
/// it everything is as it was.
void main() {
  final now = DateTime.utc(2026, 10, 18, 16);

  Map<String, Object?> due(String id, int days) => {
    'id': id,
    'dueDate': now.add(Duration(days: days)).toIso8601String(),
    'source': {
      'name': 'Problem set $id',
      'organization': {'name': 'MAM2000W'},
    },
  };

  var requests = 0;
  setUp(() => requests = 0);

  Future<AmathubaClient> answering(
    Map<String, Object?> later, {
    List<Object?>? errors,
  }) => learningClient((request) async {
    if (request.url.path != '/graphql') return learningResponse([]);
    final body = jsonDecode(request.body) as Map;
    if (body['operationName'] != 'ActivitiesSnapshot') {
      return http.Response('', 503);
    }
    requests++;
    // Reading stays reading.
    expect(body['query'], startsWith('query ActivitiesSnapshot'));
    return learningResponse({
      'data': {
        'previous': <Object>[],
        'recent': <Object>[],
        'upcoming': [due('near', 3), due('edge', 7)],
        ...later,
      },
      'errors': ?errors,
    });
  });

  test('two weeks come with one request, and stay apart', () async {
    final client = await answering({
      'later': [due('edge', 7), due('far', 9)],
    });
    final snapshot = client.workSnapshot(now);
    expect(
      [for (final item in await snapshot.items) item.id],
      ['near', 'edge'],
    );
    expect(
      [for (final item in (await snapshot.later)!) item.id],
      ['edge', 'far'],
    );
    expect(requests, 1);
  });

  for (final (name, later, errors) in [
    ('left out', <String, Object?>{}, null),
    ('null', <String, Object?>{'later': null}, null),
    (
      'refused',
      <String, Object?>{'later': null},
      [
        {
          'message': 'no',
          'path': ['later'],
        },
      ],
    ),
    (
      'cut off',
      <String, Object?>{
        'later': [due('far', 9), null],
      },
      [
        {
          'message': 'no',
          'path': ['later', 1, 'source'],
        },
      ],
    ),
    (
      'broken',
      <String, Object?>{
        'later': [due('far', 9), 'nothing'],
      },
      null,
    ),
  ]) {
    test('a second week that is $name is unknown, not empty', () async {
      final client = await answering(later, errors: errors);
      final snapshot = client.workSnapshot(now);
      expect(await snapshot.items, hasLength(2));
      expect(await snapshot.later, isNull);
      expect(requests, 1);
    });
  }

  test('an error about the first week is still an error', () async {
    for (final error in [
      {
        'message': 'no',
        'path': ['upcoming'],
      },
      {'message': 'no'},
    ]) {
      final client = await answering({'later': <Object>[]}, errors: [error]);
      await expectLater(
        client.workSnapshot(now).items,
        throwsA(isA<AmathubaException>()),
      );
    }
  });

  /// Refuses whoever asks for two weeks, with [refusal].
  Future<AmathubaClient> refusing(
    http.Response Function() refusal,
    List<bool> asked,
  ) => learningClient((request) async {
    if (request.url.host == 'auth.brightspace.com') {
      return learningResponse({
        'access_token': 'own-access-2',
        'refresh_token': 'own-refresh-2',
        'expires_in': 3600,
      });
    }
    if (request.url.path != '/graphql') return learningResponse([]);
    final body = jsonDecode(request.body) as Map;
    if (body['operationName'] != 'ActivitiesSnapshot') {
      return http.Response('', 503);
    }
    final both = (body['variables'] as Map).containsKey('later');
    expect('${body['query']}'.contains('later'), both);
    asked.add(both);
    if (both) return refusal();
    return learningResponse({
      'data': {
        'previous': <Object>[],
        'recent': <Object>[],
        'upcoming': [due('near', 3)],
      },
    });
  });

  for (final (name, refusal) in [
    ('400', () => http.Response('', 400)),
    ('403', () => http.Response('', 403)),
    ('422', () => http.Response('', 422)),
    (
      'an error about the query',
      () => learningResponse({
        'errors': [
          {'message': 'too much'},
        ],
      }),
    ),
  ]) {
    test('two weeks refused with $name: one week still comes', () async {
      final asked = <bool>[];
      final client = await refusing(refusal, asked);
      final snapshot = client.workSnapshot(now);
      expect([for (final item in await snapshot.items) item.id], ['near']);
      expect(await snapshot.later, isNull);
      expect(asked, [true, false]);

      // And nobody asks for two again in this session.
      final next = client.workSnapshot(now.add(const Duration(hours: 1)));
      expect(await next.items, hasLength(1));
      expect(asked, [true, false, false]);
    });
  }

  test('no answer, too often and an ended session are no refusal', () async {
    for (final status in [503, 401, 408, 429]) {
      final asked = <bool>[];
      final client = await refusing(() => http.Response('', status), asked);
      await expectLater(
        client.workSnapshot(now).items,
        throwsA(isA<AmathubaException>()),
      );
      expect(asked, everyElement(isTrue), reason: '$status');
    }
  });

  test('the feed keeps "due soon" to one week', () async {
    final client = await answering({
      'later': [due('far', 9)],
    });
    final overview = AmathubaOverviewController(client, now: () => now);
    addTearDown(overview.dispose);
    await overview.warmUp();
    final feed = CourseworkFeed();
    addTearDown(feed.dispose);
    feed.publish(
      overview.workPreview!,
      overview.work.synced!,
      later: overview.workLater,
    );
    // Home, the widgets, the tasks and the Amathuba tab read these.
    expect([for (final item in feed.items!) item.id], ['near', 'edge']);
    expect(feed.knownUntil, now.add(const Duration(days: 14)));

    // A list without the second week is known for one.
    feed.publish(feed.items!, now);
    expect(feed.later, isNull);
    expect(feed.knownUntil, now.add(const Duration(days: 7)));

    feed.clear();
    expect(feed.items, isNull);
    expect(feed.later, isNull);
    expect(feed.knownUntil, isNull);

    overview.clear();
    expect(overview.workLater, isNull);
  });
}
