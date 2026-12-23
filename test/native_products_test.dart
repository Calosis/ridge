import 'dart:async';
import 'dart:convert';

import 'package:ridge/api/library/library_client.dart';
import 'package:ridge/api/polls/poll_client.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/content_json.dart';
import 'package:ridge/data/services/uct_products.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response jsonReply(Object data) => http.Response(
  jsonEncode(data),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

StudentPortal session(Future<http.Response> Function(http.Request) handler) =>
    StudentPortal(
      cookieReader: () async => 'own-cookie=test',
      cookieWriter: (_, _) async {},
      client: MockClient((r) async {
        if (r.url.path == '/campusm/sso/state') {
          return jsonReply({
            'personID': 123,
            'profileID': '13307',
            'firstname': 'Test',
            'authUserInfo': {'profileGroupId': '11769'},
          });
        }
        return handler(r);
      }),
    );

const pollFixture = {
  'pollId': 5,
  'pollOccurrenceId': 7,
  'enabled': true,
  'selectedAnswer': null,
  'poll': {
    'question': 'Which option?',
    'responseType': 'SingleSelection',
    'pollAnswers': [
      {'answerId': 2, 'answerOrder': 1, 'answer': 'First'},
      {'answerId': 3, 'answerOrder': 2, 'answer': 'Second'},
    ],
  },
};
final bookFixture = {
  'pnx': {
    'control': {
      'recordid': ['alma123'],
    },
    'display': {
      'title': ['A real catalogue record'],
      'creator': ['Author'],
      'creationdate': ['2026'],
      'type': ['book'],
    },
  },
  'delivery': {
    'link': [
      {
        'linkType': 'linktorsrc',
        'linkURL': 'https://library.uct.ac.za/resource',
        'displayLabel': 'Read online',
      },
    ],
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('native product cache retains published FAQ and library settings, excludes vendor secrets', () {
    final data = publishedProducts({
      'products': {
        'product': [
          {
            'name': 'LIST',
            'instances': {
              'instance': {
                'id': '28023',
                'config': jsonEncode({
                  'vendor': {
                    'apiKey': 'never-cache',
                    'configItems': {
                      'categories': [
                        {
                          'categoryTitle': 'Funding',
                          'itemsArray': [
                            {
                              'itemTitle': 'New question',
                              'description': 'Updated answer',
                              'url': 'https://uct.ac.za',
                            },
                          ],
                        },
                      ],
                    },
                  },
                }),
              },
            },
          },
          {
            'name': 'PRIMO',
            'instances': {
              'instance': {
                'id': '2062',
                'config': {
                  'general': {
                    'baseUrl': 'https://uct.primo.exlibrisgroup.com',
                    'vid': 'new:vid',
                    'secret': 'never-cache',
                  },
                },
              },
            },
          },
        ],
      },
    });
    expect(
      FaqEntry.parse(object(data['28023'])).single.description,
      'Updated answer',
    );
    expect(data['2062']['vid'], 'new:vid');
    expect(jsonEncode(data), isNot(contains('never-cache')));
    final old = FaqEntry.parse(object(data['28023'])).single;
    data['28023']['categories'][0]['items'][0]['description'] = 'Latest answer';
    expect(
      FaqEntry.parse(object(data['28023'])).single.id,
      old.id,
      reason: 'Answer updates preserve bookmarks',
    );
  });
  test('polls use original user-code contract and native JSON submission; history omits open-only code', () async {
    expect(pollUserCode('123'), '1484742757#123');
    var submits = 0;
    final portal = session((r) async {
      expect(r.headers['Cookie'], 'own-cookie=test');
      if (r.method == 'POST') {
        submits++;
        expect(r.url.path, '/cmrest/polls/addPollResponse/283');
        expect(r.headers['content-type'], 'application/json');
        expect(jsonDecode(r.body), {
          'answerId': [2],
          'pollOccurrenceId': 7,
          'pollId': 5,
          'freeTextResponse': '',
          'code': pollUserCode('123'),
        });
        return jsonReply(1);
      }
      if (r.url.path.endsWith('/1')) {
        expect(r.url.queryParameters['code'], pollUserCode('123'));
      } else {
        expect(r.url.queryParameters.containsKey('code'), isFalse);
      }
      return jsonReply([pollFixture]);
    });
    await portal.restore();
    final client = PollClient(portal);
    final polls = await client.load();
    expect(polls.single.question, 'Which option?');
    await expectLater(
      client.respond(polls.single, answers: {'99'}),
      throwsA(isA<PortalException>()),
    );
    expect(submits, 0);
    await client.respond(polls.single, answers: {'2'});
    expect(submits, 1);
    expect(await client.load(history: true), isEmpty);
    portal.dispose();
  });
  test('library searches real JSON model and private account delegation never receives UCT cookies', () async {
    var delegations = 0;
    final metadataStarted = Completer<void>();
    final metadataReady = Completer<void>();
    final portal = session((r) async {
      delegations++;
      expect(r.url.path, '/cmauth/almaprimo/token');
      expect(r.url.queryParameters['productInstanceId'], '2062');
      return jsonReply({'token': 'synthetic-delegation'});
    });
    await portal.restore();
    final calls = <http.Request>[];
    final library = LibraryClient(
      portal,
      baseUrl: 'https://uct.primo.exlibrisgroup.com',
      vid: '27UCT_INST:27UCT',
      client: MockClient((r) async {
        calls.add(r);
        expect(r.headers['Cookie'] ?? '', isNot(contains('own-cookie')));
        expect(r.followRedirects, isFalse);
        if (r.url.path.endsWith('suprimaLogin')) {
          return http.Response(
            '',
            302,
            headers: {
              'location': 'https://uct.primo.exlibrisgroup.com/discovery/search?loginId=synthetic-login',
              'set-cookie': 'JSESSIONID=primo-only; Secure; HttpOnly',
            },
          );
        }
        if (r.url.path == '/primaws/rest/pub/loginJwtCache/synthetic-login') {
          expect(r.headers['Cookie'], 'JSESSIONID=primo-only');
          return http.Response('synthetic-library-token', 200);
        }
        if (r.url.path == '/primaws/rest/priv/myaccount') {
          if (!metadataStarted.isCompleted) metadataStarted.complete();
          await metadataReady.future;
          return jsonReply({
            'loans': {'path': '/primaws/rest/priv/myaccount/loans'},
            'requests': {'path': '/primaws/rest/priv/myaccount/requests'},
          });
        }
        if (r.url.path.endsWith('/renew_loans')) {
          expect(r.method, 'POST');
          expect(jsonDecode(r.body), {'id': 'loan-1'});
          return jsonReply({
            'loans': {
              'loan': [
                {'id': 'loan-1', 'renewed': 'Y'},
              ],
            },
          });
        }
        if (r.url.path.endsWith('/renew_all_loans')) {
          expect(r.method, 'POST');
          expect(jsonDecode(r.body), {'lang': 'en'});
          return jsonReply({
            'loans': {'loan': []},
          });
        }
        if (r.url.path.contains('/priv/')) {
          expect(r.headers['Authorization'], 'Bearer synthetic-library-token');
          return jsonReply({
            'loans': {'loan': []},
          });
        }
        expect(r.headers.containsKey('Authorization'), isFalse);
        expect(r.url.queryParameters['q'], 'title,contains,Table Mountain');
        return jsonReply({
          'info': {'total': 1},
          'docs': [bookFixture],
        });
      }),
    );
    final results = await library.search('Table Mountain', field: 'title');
    expect(results.total, 1);
    expect(results.records.single.links.single.label, 'Read online');
    final loans = library.account('loans');
    final fines = library.account('fines');
    await metadataStarted.future;
    final requests = library.account('requests');
    await pumpEventQueue();
    final callsDuringConnect = calls
        .where((request) => request.url.path.contains('/priv/'))
        .length;
    metadataReady.complete();
    final sections = await Future.wait([loans, fines, requests]);
    expect(callsDuringConnect, 1);
    expect(sections.first['loans']['loan'], isEmpty);
    expect(delegations, 1);
    expect(
      calls.where((r) => r.url.path.endsWith('suprimaLogin')),
      hasLength(1),
    );
    expect((await library.renew('loan-1'))['loans']['loan'][0]['renewed'], 'Y');
    await library.renewAll();
    library.dispose();
    portal.dispose();
  });
  test('library rejects credentials to an untrusted service origin', () async {
    final portal = session((_) async => jsonReply({}));
    expect(
      () => LibraryClient(portal, baseUrl: 'https://example.com', vid: 'x'),
      throwsFormatException,
    );
    portal.dispose();
  });
}
