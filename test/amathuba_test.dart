import 'dart:async';
import 'dart:convert';

import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/amathuba_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test('PKCE requests are tenant specific and reject mismatched callbacks', () {
    final request = AmathubaAuthRequest();
    expect(
      request.url.queryParameters['tenant_id'],
      AmathubaAuthRequest.tenantId,
    );
    expect(request.url.queryParameters['code_challenge_method'], 'S256');
    expect(
      request.url.queryParameters['code_challenge'],
      isNot(request.verifier),
    );
    expect(
      () => request.codeFrom(
        Uri.parse('brightspacepulse://auth?code=test&state=wrong'),
      ),
      throwsA(isA<AmathubaException>()),
    );
    expect(
      () => request.codeFrom(
        Uri.parse('https://example.com/?code=test&state=${request.state}'),
      ),
      throwsA(isA<AmathubaException>()),
    );
  });
  test(
    'exchanges own code then fetches cross-course activities with bearer token',
    () async {
      final auth = AmathubaAuthRequest();
      var calls = 0;
      final client = AmathubaClient(
        httpClient: MockClient((request) async {
          calls++;
          if (request.url.path == '/core/connect/token') {
            expect(
              Uri.splitQueryString(request.body)['code_verifier'],
              auth.verifier,
            );
            return http.Response(
              jsonEncode({
                'access_token': 'test-access',
                'refresh_token': 'test-refresh',
                'expires_in': 3600,
              }),
              200,
            );
          }
          expect(request.url.host, 'usergraph.api.brightspace.com');
          expect(request.headers['Authorization'], 'Bearer test-access');
          final body = jsonDecode(request.body) as Map;
          expect(body['operationName'], 'Activities');
          final variables = body['variables'] as Map;
          expect(
            DateTime.parse(variables['end'] as String)
                .difference(DateTime.parse(variables['start'] as String))
                .inDays,
            lessThanOrEqualTo(7),
          );
          return http.Response(
            jsonEncode({
              'data': {
                'activities': [
                  {
                    'id': '1',
                    'completed': false,
                    'dueDate': '2026-11-20T10:00:00Z',
                    'source': {
                      'name': 'Essay',
                      'organization': {'name': 'History'},
                    },
                  },
                  {
                    'id': '2',
                    'completed': true,
                    'dueDate': null,
                    'source': {
                      'name': 'Quiz',
                      'organization': {'name': 'Maths'},
                    },
                  },
                ],
              },
            }),
            200,
          );
        }),
      );
      await client.signIn(
        auth,
        Uri.parse('brightspacepulse://auth?state=${auth.state}&code=test'),
      );
      final items = await client.activities(now: DateTime.utc(2026, 11, 15));
      expect(items.first.title, 'Essay');
      expect(items.last.completed, true);
      expect(calls, 7);
      await client.disconnect();
      expect(client.connected, false);
    },
  );
  test('refreshes once on 401 and surfaces GraphQL errors', () async {
    final auth = AmathubaAuthRequest();
    var tokens = 0, queries = 0;
    final client = AmathubaClient(
      httpClient: MockClient((request) async {
        if (request.url.path == '/core/connect/token') {
          tokens++;
          return http.Response(
            jsonEncode({
              'access_token': 'access-$tokens',
              'refresh_token': 'refresh',
              'expires_in': 3600,
            }),
            200,
          );
        }
        queries++;
        if (queries == 1) return http.Response('', 401);
        return http.Response('{"errors":[{"message":"denied"}]}', 200);
      }),
    );
    await client.signIn(
      auth,
      Uri.parse('brightspacepulse://auth?state=${auth.state}&code=test'),
    );
    await expectLater(client.activities(), throwsA(isA<AmathubaException>()));
    expect(tokens, 2);
    // All six independent windows start together; only the 401 is retried.
    expect(queries, 7);
  });
  test('the log says how long a feed took, and nothing out of it', () async {
    final lines = <String>[];
    final client = await learningClient(
      (r) async => learningResponse(
        r.url.path == '/graphql'
            ? {
                'data': {'grade': 'secret'},
              }
            : [],
      ),
    );
    await runZoned(
      () async {
        await client.graphql(r'query Grade($id: String) { grade(id: $id) }', {
          'id': 'secret',
        }, operationName: 'Grade');
        await client.lms(
          'GET',
          '/d2l/api/le/1.95/4711/dropbox/folders/815/submissions/?name=secret',
        );
      },
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) =>
            lines.add(line.replaceAll(RegExp(r'\d+ms'), 'Nms')),
      ),
    );
    // Silent, unless the app was built to find what is slow.
    expect(
      lines,
      const bool.fromEnvironment('RIDGE_LOG')
          ? [
              'RIDGE answer request Grade: 200, began after Nms, '
                  'ended after Nms, 27 bytes, attempt 1',
              'RIDGE answer decoding Grade: Nms',
              'RIDGE answer request le/#/#/dropbox/folders/#/submissions: 200, '
                  'began after Nms, ended after Nms, 2 bytes, attempt 1',
            ]
          : isEmpty,
    );
  });
  test(
    'a late 401 reuses the token already renewed by another request',
    () async {
      final requestStarted = Completer<void>();
      final late401 = Completer<http.Response>();
      var renewals = 0;
      final client = await learningClient((r) async {
        if (r.url.path == '/core/connect/token') {
          renewals++;
          return learningResponse({
            'access_token': 'renewed',
            'expires_in': 3600,
          });
        }
        final token = r.headers['Authorization'];
        if (token == 'Bearer renewed') {
          return learningResponse(
            r.url.path == '/graphql'
                ? {
                    'data': {'user': 'current'},
                  }
                : [],
          );
        }
        if (r.url.path == '/graphql') {
          requestStarted.complete();
          return late401.future;
        }
        return http.Response('', 401);
      });
      final graph = client.graphql(
        'query User { user }',
        {},
        operationName: 'User',
      );
      await requestStarted.future;
      await client.lms('GET', '/d2l/api/le/1.95/123/discussions/forums/');
      late401.complete(http.Response('', 401));
      expect(await graph, {'user': 'current'});
      expect(renewals, 1);
    },
  );
  test(
    'restores stored connection and refreshes expired access before querying',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'amathuba.mobile.oauth.v1': jsonEncode({
          'access': 'expired',
          'refresh': 'refresh-value',
          'expires': '2020-01-01T00:00:00Z',
        }),
      });
      var calls = 0;
      final client = AmathubaClient(
        httpClient: MockClient((request) async {
          calls++;
          if (request.url.path == '/core/connect/token') {
            expect(
              Uri.splitQueryString(request.body)['grant_type'],
              'refresh_token',
            );
            return http.Response(
              '{"access_token":"renewed","expires_in":3600}',
              200,
            );
          }
          expect(request.headers['Authorization'], 'Bearer renewed');
          return http.Response('{"data":{"activities":[]}}', 200);
        }),
      );
      await client.restore();
      expect(client.connected, true);
      expect(await client.activities(), isEmpty);
      expect(calls, 7);
      await client.disconnect();
      final restored = AmathubaClient();
      await restored.restore();
      expect(restored.connected, false);
    },
  );
  test(
    'invalid refresh clears connection instead of displaying an empty list',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'amathuba.mobile.oauth.v1': jsonEncode({
          'access': 'expired',
          'refresh': 'revoked',
          'expires': '2020-01-01T00:00:00Z',
        }),
      });
      final client = AmathubaClient(
        httpClient: MockClient(
          (_) async => http.Response('{"error":"invalid_grant"}', 400),
        ),
      );
      await client.restore();
      await expectLater(client.activities(), throwsA(isA<AmathubaException>()));
      expect(client.connected, false);
    },
  );
}
