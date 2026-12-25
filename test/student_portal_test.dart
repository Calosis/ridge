import 'dart:async';
import 'dart:convert';

import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const signedState = {
  'personID': 123,
  'profileID': '13307',
  'authUserInfo': {'profileGroupId': '11769'},
  'firstname': 'Test',
  'surname': 'Student',
};

http.Response jsonResponse(Object? value, {int status = 200}) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json'},
);

StudentPortal portalWith(
  Future<http.Response> Function(http.Request) handler, {
  Future<void> Function()? clear,
}) => StudentPortal(
  client: MockClient((r) async {
    expect(r.url.scheme, 'https');
    expect(r.url.host, 'uct.ombiel.co.uk');
    expect(r.headers['Cookie'], 'test-session=opaque');
    expect(r.followRedirects, isFalse);
    if (r.url.path == '/campusm/sso/state') return jsonResponse(signedState);
    return handler(r);
  }),
  cookieReader: () async => 'test-session=opaque',
  cookieClearer: clear ?? () async {},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('A stalled portal request times out before response headers', (
    tester,
  ) async {
    var started = false;
    var aborted = false;
    final portal = StudentPortal(
      client: MockClient.streaming((request, _) async {
        started = true;
        await (request as http.AbortableRequest).abortTrigger;
        aborted = true;
        return http.StreamedResponse(const Stream.empty(), 503);
      }),
      cookieReader: () async => 'test-session=opaque',
      requestTimeout: const Duration(seconds: 1),
    )..authenticated = true;
    addTearDown(portal.dispose);

    final expected = expectLater(
      portal.alerts(),
      throwsA(
        isA<PortalException>().having(
          (error) => error.message,
          'message',
          contains('isn’t answering'),
        ),
      ),
    );
    await tester.pump();
    expect(started, isTrue);
    await tester.pump(const Duration(seconds: 1));
    await expected;
    expect(aborted, isTrue);
  });

  test(
    'Session restore reads cookies once and skips HTTP for visitors',
    () async {
      var cookieReads = 0;
      var requests = 0;
      var cookies = '';
      final portal = StudentPortal(
        client: MockClient((request) async {
          requests++;
          expect(request.url.path, '/campusm/sso/state');
          expect(request.headers['Cookie'], cookies);
          return jsonResponse(signedState);
        }),
        cookieReader: () async {
          cookieReads++;
          return cookies;
        },
      );
      addTearDown(portal.dispose);

      expect(await portal.restore(), isFalse);
      expect((cookieReads, requests), (1, 0));

      cookies = 'test-session=opaque';
      expect(await portal.restore(), isTrue);
      expect((cookieReads, requests), (2, 1));
    },
  );

  test(
    'cached exams survive an offline restart and expiry until sign-out',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      var online = true;
      StudentPortal openPortal() => StudentPortal(
        cookieReader: () async => 'test-session=opaque',
        cookieClearer: () async {},
        client: MockClient(
          (_) async =>
              online ? jsonResponse(signedState) : http.Response('', 401),
        ),
      );
      final portal = openPortal();
      expect(await portal.restore(), isTrue);
      final exam = StudentEvent.fromJson({
        'description1': 'ABC1234S Exam',
        'description3': 'Example Hall &amp; Annex, Seat# 23',
        'start': '2026-11-20T09:00:00+02:00',
        'end': '2026-11-20T11:15:00+02:00',
      }, calendar: 'Examinations');
      portal.updateExams([exam]);
      final updated = portal.examsUpdated!.toUtc();
      await Future<void>.delayed(Duration.zero);

      online = false;
      expect(await portal.restore(), isFalse);
      expect(portal.examEvents.single, same(exam));
      portal.dispose();

      final reopened = openPortal();
      expect(await reopened.restore(), isFalse);
      expect(reopened.examsUpdated, updated);
      expect(reopened.examEvents.single.start, exam.start);
      expect(reopened.examEvents.single.end, exam.end);
      expect(reopened.examEvents.single.details, exam.details);
      await reopened.signOut();
      expect(reopened.examEvents, isEmpty);
      expect(await const FlutterSecureStorage().readAll(), isEmpty);
      reopened.dispose();
    },
  );

  test('an answer to the exam rules is kept for one account only', () async {
    FlutterSecureStorage.setMockInitialValues({});
    var account = 123;
    StudentPortal openPortal() => StudentPortal(
      cookieReader: () async => 'test-session=opaque',
      cookieClearer: () async {},
      client: MockClient(
        (_) async => jsonResponse({...signedState, 'personID': account}),
      ),
    );
    final visitor = openPortal()..agreeToExamRules('A made-up sentence');
    expect(visitor.examAgreement, isNull);
    visitor.dispose();

    Future<StudentPortal> start() async {
      final portal = openPortal();
      expect(await portal.restore(), isTrue);
      await portal.examsRestored;
      return portal;
    }

    final first = await start();
    expect(first.examAgreement, isNull);
    first.agreeToExamRules('A made-up sentence');
    await Future<void>.delayed(Duration.zero);
    first.dispose();

    final again = await start();
    expect(again.examAgreement, 'A made-up sentence');

    // Another student has not agreed to anything.
    account = 456;
    expect(await again.restore(), isTrue);
    expect(again.examAgreement, isNull);
    again.dispose();
    final other = await start();
    expect(other.examAgreement, isNull);

    other.agreeToExamRules('A made-up sentence');
    await Future<void>.delayed(Duration.zero);
    await other.signOut();
    expect(other.examAgreement, isNull);
    other.dispose();
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
    final later = await start();
    expect(later.examAgreement, isNull);
    later.dispose();
  });

  test('an account switch invalidates a cached exam timetable', () async {
    FlutterSecureStorage.setMockInitialValues({});
    var account = 123;
    final portal = StudentPortal(
      cookieReader: () async => 'test-session=opaque',
      client: MockClient(
        (_) async => jsonResponse({...signedState, 'personID': account}),
      ),
    );
    expect(await portal.restore(), isTrue);
    portal.updateExams([
      StudentEvent.fromJson({
        'start': '2026-11-20T07:00:00Z',
      }, calendar: 'Examinations'),
    ]);
    account = 456;
    expect(await portal.restore(), isTrue);
    expect(portal.examEvents, isEmpty);
    expect(portal.examsUpdated, isNull);
    // Only who is signed in now is left.
    final kept = await const FlutterSecureStorage().readAll();
    expect(kept.keys, ['uct.account.v1']);
    expect(kept.values.single, isNot(contains('123')));
    portal.dispose();
  });

  test('Legacy alert fields, HTML sanitising, date offsets and unread state parse', () {
    final alerts = parseAlerts({
      'alerts': [
        {
          'code': 'a1',
          'note': 'Exam reminder',
          'dt': '2026-11-11T11:27:00+02:00',
          'message':
              '<p>Bring your card.</p><a href="https://uct.ac.za">Details</a>',
          'read': 'N',
        },
      ],
    });
    expect(alerts.single.title, 'Exam reminder');
    expect(alerts.single.read, isFalse);
    expect(hhmm(alerts.single.date!), '11:27');
    expect(alerts.single.message, contains('Bring your card.'));
    expect(alerts.single.links.single.url, 'https://uct.ac.za');
    expect(hhmm(portalDate('2026-11-11T09:00:00Z')!), '11:00');
    expect(hhmm(portalDate('2026-11-11T09:00:00')!), '09:00');
    expect(
      () => parseAlerts({'error': 'unavailable'}),
      throwsA(isA<PortalException>()),
    );
  });
  group('The text of a notice', () {
    test('keeps the paragraphs, lines and lists of its author', () {
      expect(
        readableText(
          '<h2>Water interruption</h2><p>First\n   paragraph.</p><p>Second.</p>'
          'Loose line<br>and another<br/><br/><br/>After a gap'
          '<ul><li>One</li><li><p>Two</p><p>more of two</p>'
          '<ol start="3"><li>inner</li></ol></li><li> </li></ul>'
          '<ol><li>First</li><li>Then</li></ol><div>End</div>',
        ),
        'Water interruption\n\nFirst paragraph.\n\nSecond.\n\n'
        'Loose line\nand another\n\nAfter a gap\n\n'
        '• One\n• Two\n  more of two\n  3. inner\n\n'
        '1. First\n2. Then\n\nEnd',
      );
      expect(
        readableText(
          '<table><tr><th>Day</th><th>Open</th></tr>'
          '<tr><td>Monday</td><td>09:00</td></tr><tr><td></td><td></td></tr>'
          '</table>',
        ),
        'Day\tOpen\nMonday\t09:00',
      );
    });

    test('is not touched without markup', () {
      const typed = 'Dear students\n\n  - one\n  - two  apart\nKind regards';
      expect(readableText(typed), typed);
      expect(
        readableText('See <a href="https://uct.ac.za">the\nsite</a>\nnow'),
        'See the\nsite\nnow',
      );
      expect(
        readableText('One\n\n\n \nTwo\r\n\r\n\r\nThree'),
        'One\n\nTwo\n\nThree',
      );
      expect(
        readableText('Typed.\n\nTwice.<br>Then a tag.'),
        'Typed.\n\nTwice.\nThen a tag.',
      );
      expect(readableText(null), '');
      expect(readableText(12), '12');
    });

    test('leaves out what nobody was meant to read, and decodes once', () {
      expect(
        readableText(
          '<style>p{color:red}</style><p>Seen</p><script>bad()</script>'
          '<p hidden>no</p><p style="color:red; DISPLAY : none">no</p>'
          '<!-- no --><p>&nbsp;</p><p>Fees &amp;amp; &lt;b&gt; R&nbsp;120</p>',
        ),
        'Seen\n\nFees &amp; <b> R 120',
      );
    });

    test('joins words of one sentence, and only those', () {
      expect(
        readableText('<p>Bring <b>your</b> card<i>.</i>\n<b> Now</b></p>'),
        'Bring your card. Now',
      );
      expect(readableText('<div><p>a</p></div><div>b</div>c'), 'a\n\nb\nc');
    });

    test(
      'changes neither what a notice is known by nor whether it is read',
      () {
        final data = {
          'code': 'a1',
          'title': 'Exam <b>reminder</b>',
          'message':
              '<p>Bring your card.</p><p><a href="https://uct.ac.za">'
              'Details</a></p>',
          'read': 'Y',
        };
        final alert = CampusAlert.fromJson(data);
        expect(alert.code, 'a1');
        expect(alert.title, 'Exam reminder');
        expect(alert.message, 'Bring your card.\n\nDetails');
        expect(alert.read, isTrue);
        expect(alert.links, [(label: 'Details', url: 'https://uct.ac.za')]);
      },
    );
  });
  test('Results use the authenticated CampusM proxy, term selection and no student identifiers', () async {
    final portal = portalWith((r) async {
      expect(r.headers.containsKey('Authorization'), isFalse);
      expect(r.url.queryParameters.keys, isNot(contains('EMPLID')));
      expect(r.url.queryParameters['productInstanceID'], '24522');
      if (r.url.path.endsWith('/getTerms')) {
        return jsonResponse({
          'authGuardFailure': false,
          'errorMsg': null,
          'terms': [
            {'code': '2026', 'description': '2026'},
          ],
        });
      }
      expect(r.url.queryParameters['termId'], '2026');
      return jsonResponse({
        'grades': [
          {
            'termCode': '2026',
            'courseTitle': 'Example course',
            'courseCode': 'TST1000F',
            'gradeFinal': '75',
            'gradeMidterm': '',
            'additionalDetails': 'Published',
          },
        ],
      });
    });
    expect(await portal.restore(), isTrue);
    expect(portal.displayName, 'Test Student');
    final terms = await portal.terms();
    expect((terms['terms'] as List).length, 1);
    final grades = await portal.grades('2026');
    final result = CourseResult.fromJson(
      (grades['grades'] as List).single as Map<String, dynamic>,
    );
    expect(result.finalGrade, '75');
    expect(result.title, 'Example course');
    portal.dispose();
  });
  test('Fees resolve the session-specific service and submit the provided CSRF token', () async {
    final portal = portalWith((r) async {
      if (r.url.path == '/campusm/startupmep/13307') {
        return jsonResponse({
          'aekToolbars': [
            {
              'code': 'AEK71132',
              'items': [
                {'webUIMDCode': 'fee-screen'},
              ],
            },
          ],
          'webUIComponents': [
            {'menuRefCode': 'fee-screen', 'path': '/c/fee-current'},
          ],
        });
      }
      expect(
        r.url.path,
        r.method == 'GET' ? '/c/fee-current' : '/campusm/sso/c/fee-current',
      );
      if (r.method == 'GET') {
        expect(r.headers['Accept'], 'text/html');
        expect(r.headers.containsKey('X-Requested-With'), isFalse);
        return http.Response(
          '<html><body data-t="test-csrf" data-location="/campusm/sso/required/c/fee-current"></body></html>',
          200,
        );
      }
      expect(r.bodyFields, {
        '_ombl_is_ajax': 'yes',
        '_action': 'getPeopleSoftService',
        'ombl_t': 'test-csrf',
      });
      expect(r.headers['Origin'], portalOrigin);
      return jsonResponse({
        'data': {
          'query': {
            'rows': [
              {
                'BUSINESS_UNIT': 'Example unit',
                'EMPLID': 'TEST001',
                'EXP6_3': '123.45',
              },
            ],
          },
        },
      });
    });
    await portal.restore();
    final balances = parseFees(await portal.fees());
    expect(balances.single.balance, '123.45');
    expect(parseFees(null), isEmpty);
    expect(
      () => parseFees({'unexpected': true}),
      throwsA(isA<PortalException>()),
    );
    portal.dispose();
  });
  test(
    'Fees use the catalogue of this session, and ask for it when the address '
    'has moved',
    () async {
      Map<String, dynamic> catalogue(String path) => {
        'aekToolbars': [
          {
            'code': 'AEK71132',
            'items': [
              {'webUIMDCode': 'fee-screen'},
            ],
          },
        ],
        'webUIComponents': [
          {'menuRefCode': 'fee-screen', 'path': path},
        ],
      };
      final asked = <String>[];
      final portal = portalWith((r) async {
        asked.add('${r.method} ${r.url.path}');
        if (r.url.path.endsWith('/startupmep/13307')) {
          return jsonResponse(catalogue('/c/fee-new'));
        }
        if (r.url.path == '/c/fee-gone') return http.Response('', 404);
        if (r.method == 'GET') {
          return http.Response('<html><body data-t="t"></body></html>', 200);
        }
        return jsonResponse({'data': {}});
      });
      await portal.restore();
      asked.clear();

      portal.configureServices(catalogue('/c/fee-current'), current: true);
      await portal.fees();
      expect(asked, ['GET /c/fee-current', 'POST /c/fee-current']);

      // UCT has moved it since.
      asked.clear();
      portal.configureServices(catalogue('/c/fee-gone'), current: true);
      await portal.fees();
      expect(asked, [
        'GET /c/fee-gone',
        'GET /campusm/startupmep/13307',
        'GET /c/fee-new',
        'POST /c/fee-new',
      ]);
      portal.dispose();
    },
  );
  test('Fees do not trust a catalogue that the phone kept', () async {
    final asked = <String>[];
    final portal = portalWith((r) async {
      asked.add(r.url.path);
      return http.Response('', 503);
    });
    await portal.restore();
    asked.clear();
    portal.configureServices({
      'aekToolbars': <Object>[],
      'webUIComponents': <Object>[],
    });
    await expectLater(portal.fees(), throwsA(isA<PortalException>()));
    expect(asked, ['/campusm/startupmep/13307']);
    portal.dispose();
  });
  test(
    'A fee response cannot redirect a POST or cookies to another host',
    () async {
      var posts = 0;
      final portal = portalWith((r) async {
        if (r.url.path.endsWith('/startupmep/13307')) {
          return jsonResponse({
            'aekToolbars': [
              {
                'code': 'AEK71132',
                'items': [
                  {'webUIMDCode': 'fee-screen'},
                ],
              },
            ],
            'webUIComponents': [
              {
                'menuRefCode': 'fee-screen',
                'path': 'https://other.example/fees',
              },
            ],
          });
        }
        if (r.method == 'POST') posts++;
        return jsonResponse({});
      });
      await portal.restore();
      await expectLater(portal.fees(), throwsA(isA<PortalException>()));
      expect(posts, 0);
      portal.dispose();
    },
  );
  test(
    'Timetable queries each configured feed and retains partial service errors',
    () async {
      final paths = <String>[];
      final portal = portalWith((r) async {
        paths.add(r.url.path);
        if (r.url.path.endsWith('/calendars/CAL')) {
          return jsonResponse({
            'calendars': [
              {'calType': 'Timetable PI', 'desc': 'Courses'},
              {'calType': 'Exams', 'desc': 'Exams'},
            ],
          });
        }
        expect(r.url.queryParameters['start'], '2026-11-08T22:00:00.000Z');
        if (r.url.path.endsWith('/Exams')) return jsonResponse({}, status: 503);
        return jsonResponse({
          'events': [
            {
              'description1': 'Example lecture',
              'start': '2026-11-09T09:00:00+02:00',
              'end': '2026-11-09T10:00:00+02:00',
              'locationDescription': 'Example venue',
            },
          ],
        });
      });
      await portal.restore();
      final feed = await portal.timetable(
        DateTime.utc(2026, 11, 8, 22),
        DateTime.utc(2026, 11, 15, 21, 59),
      );
      expect(feed.events.single.title, 'Example lecture');
      expect(hhmm(feed.events.single.start!), '09:00');
      expect(feed.errors.length, 1);
      expect(paths, contains('/campusm/sso/cal2/Timetable%20PI'));
      portal.dispose();
    },
  );
  test('Alert read and delete actions submit exact codes and refresh the unread count', () async {
    final portal = portalWith((r) async {
      expect(r.url.path, '/campusm/alerts/13307');
      if (r.method == 'POST') {
        expect(r.bodyFields.keys.single, anyOf('read[]', 'delete[]'));
        expect(r.bodyFields.values.single, 'a1');
        return jsonResponse({'alerts': []});
      }
      return jsonResponse({
        'alerts': [
          {
            'code': 'a1',
            'note': 'Example alert',
            'read': 'N',
            'message': 'Example message',
          },
        ],
      });
    });
    await portal.restore();
    await portal.alerts();
    expect(portal.unreadAlerts, 1);
    await portal.markAlertRead('a1');
    await portal.deleteAlert('a1');
    portal.dispose();
  });

  test(
    'Overlapping timetable ranges share one calendar directory request',
    () async {
      final directory = Completer<http.Response>();
      var directoryRequests = 0;
      final starts = <String>[];
      final portal = portalWith((request) async {
        if (request.url.path.endsWith('/calendars/CAL')) {
          directoryRequests++;
          return directory.future;
        }
        expect(request.url.path, '/campusm/sso/cal2/Timetable%20PI');
        starts.add(request.url.queryParameters['start']!);
        return jsonResponse({'events': []});
      });
      addTearDown(portal.dispose);
      await portal.restore();

      final earlier = DateTime.utc(2026, 11, 1, 22);
      final later = DateTime.utc(2026, 11, 8, 22);
      final first = portal.timetable(earlier, later);
      final second = portal.timetable(later, DateTime.utc(2026, 11, 15, 22));
      directory.complete(
        jsonResponse({
          'calendars': [
            {'calType': 'Timetable PI', 'desc': 'Classes'},
          ],
        }),
      );

      final feeds = await Future.wait([first, second]);
      expect(directoryRequests, 1);
      expect(
        starts,
        unorderedEquals([earlier.toIso8601String(), later.toIso8601String()]),
      );
      expect(feeds.map((feed) => feed.calendars.single), [
        'Classes',
        'Classes',
      ]);
    },
  );

  test(
    'Overlapping alert reads share one request until a write succeeds',
    () async {
      final originalResponse = Completer<http.Response>();
      final firstRequestStarted = Completer<void>();
      var requests = 0;
      final portal = portalWith((request) async {
        if (request.method == 'POST') return jsonResponse({'alerts': []});
        if (++requests == 1) {
          firstRequestStarted.complete();
          return originalResponse.future;
        }
        return jsonResponse({'alerts': []});
      });
      addTearDown(portal.dispose);
      await portal.restore();

      final first = portal.alerts();
      expect(portal.alerts(), same(first));
      await firstRequestStarted.future;
      await portal.markAlertRead('a1');
      expect(await portal.alerts(), isEmpty);

      originalResponse.complete(
        jsonResponse({
          'alerts': [
            {'code': 'a1', 'note': 'Example alert', 'read': 'N'},
          ],
        }),
      );
      expect(await first, hasLength(1));
      expect(requests, 2);
      expect(portal.unreadAlerts, 0);
    },
  );

  test(
    'An expired session cannot follow a redirect with authentication cookies',
    () async {
      var requests = 0;
      final portal = portalWith((r) async {
        requests++;
        return http.Response(
          '',
          302,
          headers: {'location': 'https://login.microsoftonline.com/'},
        );
      });
      await portal.restore();
      await expectLater(
        portal.terms(),
        throwsA(
          isA<PortalException>().having(
            (e) => e.requiresLogin,
            'requiresLogin',
            true,
          ),
        ),
      );
      expect(requests, 1);
      expect(portal.authenticated, isFalse);
      expect(portal.personId, isNull);
      expect(portal.unreadAlerts, isNull);
      portal.dispose();
    },
  );
  test('Sign-out rejects in-flight responses and clears session cookies even offline', () async {
    final response = Completer<http.Response>();
    var cleared = false;
    final portal = portalWith(
      (r) async {
        if (r.url.path.endsWith('/getGrades')) return response.future;
        return http.Response('', 503);
      },
      clear: () async {
        cleared = true;
      },
    );
    await portal.restore();
    final pending = portal.grades('2026');
    await Future<void>.delayed(Duration.zero);
    await portal.signOut();
    expect(cleared, isTrue);
    expect(portal.authenticated, isFalse);
    response.complete(jsonResponse({'grades': []}));
    await expectLater(pending, throwsA(isA<PortalException>()));
    portal.dispose();
  });
  test('Cookies that arrive after a sign-out are not sent to UCT', () async {
    final asked = <String>[];
    Completer<String>? slow;
    final portal = StudentPortal(
      client: MockClient((r) async {
        asked.add(r.url.path);
        return jsonResponse({
          'personID': 123,
          'profileID': '13307',
          'authUserInfo': {'profileGroupId': '11769'},
          'firstname': 'Naledi',
        });
      }),
      cookieReader: () async => slow?.future ?? 'test-session=opaque',
      cookieClearer: () async {},
    );
    expect(await portal.restore(), isTrue);
    asked.clear();
    slow = Completer();
    final pending = expectLater(
      portal.grades('2026'),
      throwsA(isA<PortalException>()),
    );
    final answer = slow;
    slow = null;
    await portal.signOut();
    answer.complete('test-session=opaque');
    await pending;
    expect(asked, isNot(contains(contains('getGrades'))));
    portal.dispose();
  });
  for (final (late, what) in [('student=first', 'old'), ('', 'no')]) {
    test('Late, $what cookies of one student do nothing to the next', () async {
      final sent = <(String, String?)>[];
      Completer<String>? slow;
      var cookies = 'student=first';
      final portal = StudentPortal(
        client: MockClient((r) async {
          sent.add((r.url.path, r.headers['Cookie']));
          final second = r.headers['Cookie'] == 'student=second';
          return jsonResponse({
            'personID': second ? 456 : 123,
            'profileID': '13307',
            'authUserInfo': {'profileGroupId': '11769'},
            'firstname': second ? 'Second' : 'First',
          });
        }),
        cookieReader: () async => slow?.future ?? cookies,
        cookieClearer: () async => cookies = '',
      );
      expect(await portal.restore(), isTrue);

      // The first student asks for grades, and whether they are signed in.
      final answer = slow = Completer<String>();
      final grades = expectLater(
        portal.grades('2026'),
        throwsA(isA<PortalException>()),
      );
      final restored = portal.restore();
      await pumpEventQueue();
      slow = null;
      await portal.signOut();
      cookies = 'student=second';
      expect(await portal.restore(), isTrue);
      expect(portal.personId, '456');
      sent.clear();

      answer.complete(late);
      await grades;
      expect(await restored, isFalse);
      expect(sent.map((request) => request.$1), everyElement(contains('sso')));
      expect(portal.session, StudentSession.active);
      expect(portal.personId, '456');
      expect(portal.firstName, 'Second');
      portal.dispose();
    });
  }
  test('Rotated cookies preserve Expires commas and stay in the platform cookie store', () async {
    final written = <String>[];
    final portal = StudentPortal(
      cookieReader: () async => 'session=test',
      cookieClearer: () async {},
      cookieWriter: (path, values) async {
        expect(path, '/campusm/sso/state');
        written.addAll(values);
      },
      client: MockClient(
        (r) async => http.Response(
          jsonEncode(signedState),
          200,
          headers: {
            'set-cookie': 'sid=new; Path=/; HttpOnly; Expires=Wed, 18 Nov 2026 00:00:00 GMT, refresh=next; Path=/; Secure',
          },
        ),
      ),
    );
    expect(await portal.restore(), isTrue);
    expect(written, [
      'sid=new; Path=/; HttpOnly; Expires=Wed, 18 Nov 2026 00:00:00 GMT',
      'refresh=next; Path=/; Secure',
    ]);
    portal.dispose();
  });
  test('A guest profile cannot be restored as a student session', () async {
    final portal = StudentPortal(
      client: MockClient(
        (_) async => jsonResponse({
          'personID': 123,
          'profileID': '349',
          'anonUser': '349',
        }),
      ),
      cookieReader: () async => 'guest=opaque',
      cookieClearer: () async {},
    );
    expect(await portal.restore(), isFalse);
    await expectLater(portal.terms(), throwsA(isA<PortalException>()));
    portal.dispose();
  });
}
