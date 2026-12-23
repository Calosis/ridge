import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/library/library_client.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/campus_info/library_hours_page.dart';
import 'package:ridge/features/services/library_account.dart';
import 'package:ridge/features/services/library_loans.dart';
import 'package:ridge/features/services/library_page.dart';
import 'package:ridge/features/services/polls_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/campus_info_fixtures.dart';
import 'support/campus_snapshots.dart';

typedef _Reply = Future<http.Response> Function();

Future<http.Response> _json(Object body) async => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

_Reply _status(int code) =>
    () async => http.Response('', code);

Future<http.Response> _never() => Completer<http.Response>().future;

/// UCT and the library behind it, with one synthetic student. Every change that
/// reaches the library is in [changes].
class _Library {
  final loans = [
    for (final (id, title, due, renew) in const [
      ('loan-1', 'First example', '20270110', 'Y'),
      ('loan-2', 'Second example', '20270112', 'Y'),
      ('loan-3', 'Third example', '20270114', 'N'),
    ])
      {'id': id, 'title': title, 'duedate': due, 'renew': renew},
  ];
  final requests = [
    for (final (id, title) in const [
      ('request-1', 'A first request'),
      ('request-2', 'A second request'),
    ])
      {'requestid': id, 'type': 'hold', 'title': title, 'cancel': 'Y'},
  ];

  final changes = <String>[];
  int passes = 0;

  /// Replaces the library's answer to a change, or to reading its lists.
  _Reply? onChange;
  _Reply? onLists;
  String? expiredPass;
  bool uctKnowsStudent = true;
  bool uctMakesSense = true;
  bool uctAnswers = true;
  bool hasSession = true;
  int student = 123;

  void renew(String id) =>
      loans.firstWhere((loan) => loan['id'] == id)['duedate'] = '20270228';

  void cancel(String id) =>
      requests.removeWhere((request) => request['requestid'] == id);

  late final portal = StudentPortal(
    cookieReader: () async => hasSession ? 'session=example' : '',
    cookieWriter: (_, _) async {},
    cookieClearer: () async {},
    client: MockClient((r) async {
      if (!uctAnswers) throw http.ClientException('No signal');
      if (!uctKnowsStudent) return http.Response('', 401);
      if (!uctMakesSense) return _json([]);
      if (r.url.path == '/campusm/sso/state') {
        return _json({
          'personID': student,
          'profileID': '13307',
          'authUserInfo': {'profileGroupId': '11769'},
        });
      }
      return _json({'token': 'example-pass'});
    }),
  );

  Future<http.Response> answer(http.Request r) async {
    final path = r.url.path;
    if (path.endsWith('suprimaLogin')) {
      passes++;
      return http.Response(
        '',
        302,
        headers: {'location': '/discovery/search?jwt=example-$passes'},
      );
    }
    if (path.endsWith('/myaccount')) return _json({});
    if (r.method == 'POST') {
      final body = jsonDecode(r.body) as Map;
      changes.add([path.split('/').last, ...body.values].join(' '));
      if (onChange case final answer?) return answer();
      switch (path.split('/').last) {
        case 'renew_loans':
          renew(body['id'] as String);
          return _json({
            'loans': {
              'loan': [
                {'id': body['id'], 'renewed': 'Y'},
              ],
            },
          });
        case 'cancel_requests':
          cancel(body['request_id'] as String);
          return _json({'status': 'ok'});
        case 'renew_all_loans':
          renew('loan-1');
          renew('loan-2');
          return _json({
            'loans': {
              'loan': [
                {'id': 'loan-1', 'renewed': 'Y'},
                {'id': 'loan-2', 'renewed': 'Y'},
              ],
            },
          });
      }
    }
    if (r.headers['Authorization'] == 'Bearer $expiredPass') {
      return http.Response('', 401);
    }
    if (onLists case final answer?) return answer();
    return switch (path.split('/').last) {
      'loans' => _json({
        'loans': {'loan': loans},
      }),
      'requests' => _json({
        'requests': {'request': requests},
      }),
      _ => _json({}),
    };
  }

  late final account = LibraryAccount(
    LibraryClient(
      portal,
      baseUrl: 'https://uct.primo.exlibrisgroup.com',
      vid: '27UCT_INST:27UCT',
      client: MockClient(answer),
    ),
  );
}

Future<_Library> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final library = _Library();
  // The portal is made here, outside the clock of the test.
  await tester.runAsync(() => library.portal.restore());
  unawaited(library.account.load());
  await tester.pumpWidget(
    MaterialApp(
      theme: ridgeTheme(Brightness.light),
      home: Scaffold(
        body: SingleChildScrollView(
          child: LibraryAccountView(account: library.account, onSignIn: () {}),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.text('First example'), findsOneWidget);
  expect(find.text('A second request'), findsOneWidget);
  return library;
}

Future<void> _close(WidgetTester tester, _Library library) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox());
  library.account.dispose();
  library.account.client.dispose();
  library.portal.dispose();
  await tester.pump(const Duration(minutes: 1));
}

/// The button that belongs to the request at [index].
Finder _cancelButton(int index) => find.text('Cancel request').at(index);

/// Asks to cancel the second request and confirms it.
Future<void> _cancelSecond(WidgetTester tester) async {
  await tester.tap(_cancelButton(1));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Cancel request').last);
  await tester.pump();
}

/// Lets work finish that began outside the clock of the test, as everything
/// does that follows from UCT's answer about the session.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

/// Long enough for a request to be given up.
Future<void> _wait(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 26));
  await tester.pump(const Duration(milliseconds: 500));
}

const _secondRequest = ['cancel_requests request-2 hold'];
const _firstLoan = ['renew_loans loan-1'];

void main() {
  useCampusSnapshots();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('cancelling a request', () {
    testWidgets('asks first, and keeping it sends nothing', (tester) async {
      final library = await _open(tester);
      await tester.tap(_cancelButton(1));
      await tester.pumpAndSettle();
      expect(find.text('Cancel this request?'), findsOneWidget);
      expect(find.text('A second request'), findsNWidgets(2));
      expect(library.changes, isEmpty);

      await tester.tap(find.text('Keep request'));
      await tester.pumpAndSettle();
      expect(find.text('Cancel this request?'), findsNothing);

      await tester.tap(_cancelButton(1));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Cancel this request?'), findsNothing);
      expect(library.changes, isEmpty);
      expect(find.text('A second request'), findsOneWidget);
      await _close(tester, library);
    });

    testWidgets('a double tap sends one request, for the right item', (
      tester,
    ) async {
      final library = await _open(tester);
      final answer = Completer<void>();
      library.onChange = () async {
        await answer.future;
        library.cancel('request-2');
        return _json({'status': 'ok'});
      };
      await tester.tap(_cancelButton(1));
      await tester.tap(_cancelButton(1), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Cancel this request?'), findsOneWidget);
      final confirm = tester.getCenter(find.text('Cancel request').last);
      await tester.tapAt(confirm);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(confirm);
      await tester.pumpAndSettle();
      expect(find.text('Cancel this request?'), findsNothing);
      expect(find.text('Cancelling'), findsOneWidget);
      expect(find.text('Cancel request'), findsOneWidget);
      await tester.tap(find.text('Cancelling'));
      await tester.pumpAndSettle();
      expect(find.text('Cancel this request?'), findsNothing);
      expect(library.changes, _secondRequest);

      answer.complete();
      await tester.pumpAndSettle();
      expect(find.text('Request cancelled'), findsOneWidget);
      expect(find.text('A second request'), findsNothing);
      expect(find.text('A first request'), findsOneWidget);
      expect(library.changes, _secondRequest);
      await _close(tester, library);
    });

    testWidgets('a request the library keeps is not called cancelled', (
      tester,
    ) async {
      final library = await _open(tester);
      library.onChange = () => _json({'status': 'ok'});
      await _cancelSecond(tester);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'The library still lists this request, so it may not be cancelled',
        ),
        findsOneWidget,
      );
      expect(find.text('Request cancelled'), findsNothing);
      expect(find.text('A second request'), findsOneWidget);

      library.onChange = _status(400);
      await _cancelSecond(tester);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'The library couldn’t do this. The request is still on your list.',
        ),
        findsOneWidget,
      );
      expect(find.text('Cancel request'), findsNWidgets(2));
      expect(library.changes, hasLength(2));
      await _close(tester, library);
    });

    testWidgets('after a timeout the library’s own list decides', (
      tester,
    ) async {
      final library = await _open(tester);
      library.onChange = _never;
      await _cancelSecond(tester);
      await _wait(tester);
      expect(
        find.text(
          'The library didn’t answer in time. The request is still on your list.',
        ),
        findsOneWidget,
      );
      expect(library.changes, _secondRequest);

      // This time it did cancel, and only the answer was lost.
      library.onChange = () {
        library.cancel('request-2');
        return _never();
      };
      await _cancelSecond(tester);
      await _wait(tester);
      expect(find.text('Request cancelled'), findsOneWidget);
      expect(find.text('A second request'), findsNothing);
      await _close(tester, library);
    });

    testWidgets('without any answer it says that it does not know', (
      tester,
    ) async {
      final library = await _open(tester);
      library
        ..onChange = _never
        ..onLists = _status(503);
      await _cancelSecond(tester);
      await _wait(tester);
      expect(
        find.text(
          'The library didn’t answer. Check whether the request was cancelled.',
        ),
        findsOneWidget,
      );
      expect(find.text('Your requests didn’t load.'), findsOneWidget);

      library
        ..cancel('request-2')
        ..onLists = null;
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();
      expect(find.text('A second request'), findsNothing);
      expect(find.text('A first request'), findsOneWidget);
      expect(library.changes, _secondRequest);

      library
        ..onChange = null
        ..onLists = _status(503);
      await tester.tap(_cancelButton(0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel request').last);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Cancellation sent. Your requests didn’t load, so it isn’t confirmed.',
        ),
        findsOneWidget,
      );
      await _close(tester, library);
    });

    testWidgets('an expired library sign-in changes nothing and says so', (
      tester,
    ) async {
      final library = await _open(tester);
      final passes = library.passes;
      library.onChange = _status(401);
      await _cancelSecond(tester);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Your library sign-in had ended, so the request wasn’t cancelled. Try again.',
        ),
        findsOneWidget,
      );
      expect(find.text('A second request'), findsOneWidget);
      expect(library.changes, _secondRequest);
      expect(library.passes, passes + 1, reason: 'Signed in again by itself');

      library.onChange = null;
      await _cancelSecond(tester);
      await tester.pumpAndSettle();
      expect(find.text('Request cancelled'), findsOneWidget);
      await _close(tester, library);
    });

    testWidgets('when UCT ended the sign-in it asks for that', (tester) async {
      final library = await _open(tester);
      library
        ..onChange = _status(401)
        ..uctKnowsStudent = false;
      await _cancelSecond(tester);
      await _settle(tester);
      expect(find.text('Your UCT sign-in ended'), findsOneWidget);
      expect(
        find.text('Your UCT sign-in had ended, so nothing was changed'),
        findsOneWidget,
      );
      expect(find.text('A second request'), findsNothing);
      expect(find.textContaining('Outlook'), findsNothing);
      await _close(tester, library);
    });

    testWidgets('without word from UCT the loans stay, and nothing is sent', (
      tester,
    ) async {
      final library = await _open(tester);
      library.uctMakesSense = false;
      await tester.runAsync(library.portal.restore);
      await _settle(tester);
      expect(library.portal.session, StudentSession.unconfirmed);
      expect(find.textContaining('Updated '), findsOneWidget);
      expect(find.text('First example'), findsOneWidget);
      expect(find.text('A second request'), findsOneWidget);
      expect(find.textContaining('Sign in'), findsNothing);
      for (final action in ['Renew', 'Renew all', 'Cancel request']) {
        expect(find.text(action), findsNothing, reason: action);
      }

      library
        ..uctMakesSense = true
        ..cancel('request-2');
      await tester.runAsync(library.portal.restore);
      await _settle(tester);
      expect(find.text('First example'), findsOneWidget);
      expect(find.text('A second request'), findsNothing);
      expect(find.text('Cancel request'), findsOneWidget);
      expect(library.changes, isEmpty);
      await _close(tester, library);
    });

    testWidgets('never acts for whoever signs in next', (tester) async {
      final library = await _open(tester);
      await tester.tap(_cancelButton(1));
      await tester.pumpAndSettle();
      // Somebody else's list arrives while the question is open.
      library
        ..student = 456
        ..cancel('request-2');
      await tester.runAsync(library.portal.restore);
      await _settle(tester);
      await tester.tap(find.text('Cancel request').last);
      await _settle(tester);
      expect(library.changes, isEmpty);

      final answer = Completer<http.Response>();
      library.onChange = () => answer.future;
      await tester.tap(_cancelButton(0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel request').last);
      await tester.pump();
      expect(library.changes, hasLength(1));
      library.student = 789;
      await tester.runAsync(library.portal.restore);
      await _settle(tester);
      answer.complete(await _json({'status': 'ok'}));
      await _settle(tester);
      expect(find.text('Cancelling'), findsNothing);
      expect(find.textContaining('cancelled'), findsNothing);
      expect(find.text('A first request'), findsOneWidget);
      await _close(tester, library);
    });
  });

  group('renewing a loan', () {
    testWidgets('a double tap sends one request, for the right loan', (
      tester,
    ) async {
      final library = await _open(tester);
      final answer = Completer<void>();
      library.onChange = () async {
        await answer.future;
        library.renew('loan-1');
        return _json({
          'loans': {
            'loan': [
              {'id': 'loan-1', 'renewed': 'Y'},
            ],
          },
        });
      };
      // The third loan cannot be renewed, so it has no button.
      expect(find.text('Renew'), findsNWidgets(2));
      final first = tester.getCenter(find.text('Renew').first);
      await tester.tapAt(first);
      await tester.tapAt(first);
      await tester.pump();
      await tester.tapAt(first);
      await tester.pump(const Duration(milliseconds: 100));
      expect(library.changes, _firstLoan);
      await tester.tap(find.text('Renew all'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(library.changes, _firstLoan);

      answer.complete();
      await tester.pumpAndSettle();
      expect(find.text('Loan renewed'), findsOneWidget);
      expect(find.text('28'), findsOneWidget);
      expect(library.changes, _firstLoan);
      await _close(tester, library);
    });

    testWidgets('a refusal keeps the library’s reason by the loan', (
      tester,
    ) async {
      final library = await _open(tester);
      library.onChange = () => _json({
        'loans': {
          'loan': {
            'id': 'loan-1',
            'renewed': 'N',
            'renewmessage': 'Another reader is waiting for it.',
          },
        },
      });
      await tester.tap(find.text('Renew').first);
      await tester.pumpAndSettle();
      expect(find.text('The library didn’t renew this loan'), findsOneWidget);
      expect(
        find.text('Not renewed. Another reader is waiting for it.'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(
        find.text('Not renewed. Another reader is waiting for it.'),
        findsOneWidget,
      );
      expect(find.text('10'), findsOneWidget);

      library.onChange = _status(500);
      await tester.tap(find.text('Renew').first);
      await tester.pumpAndSettle();
      expect(
        find.text('Not renewed. Another reader is waiting for it.'),
        findsNothing,
      );
      expect(
        find.text(
          'The library couldn’t do this. The loan is still due 10 January '
          '2027.',
        ),
        findsOneWidget,
      );
      await _close(tester, library);
    });

    testWidgets('after a timeout the due date decides', (tester) async {
      final library = await _open(tester);
      library.onChange = _never;
      await tester.tap(find.text('Renew').first);
      await _wait(tester);
      expect(
        find.text(
          'The library didn’t answer in time. The loan is still due 10 January 2027.',
        ),
        findsOneWidget,
      );
      expect(library.changes, _firstLoan);

      library.onChange = () {
        library.renew('loan-1');
        return _never();
      };
      await tester.tap(find.text('Renew').first);
      await _wait(tester);
      expect(find.text('Loan renewed'), findsOneWidget);

      library.onLists = _never;
      await tester.tap(find.text('Renew').first);
      await _wait(tester);
      await _wait(tester);
      expect(
        find.text(
          'The library didn’t answer. Check whether the loan was renewed.',
        ),
        findsOneWidget,
      );
      await _close(tester, library);
    });

    testWidgets('a renewal counts even if the new date does not load', (
      tester,
    ) async {
      final library = await _open(tester);
      library.onLists = _status(503);
      await tester.tap(find.text('Renew').first);
      await tester.pumpAndSettle();
      expect(
        find.text('Loan renewed. The new due date didn’t load.'),
        findsOneWidget,
      );
      expect(find.text('First example'), findsOneWidget);
      await _close(tester, library);
    });

    testWidgets('an expired library sign-in renews nothing and says so', (
      tester,
    ) async {
      final library = await _open(tester);
      library.onChange = _status(403);
      await tester.tap(find.text('Renew').first);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Your library sign-in had ended, so the loan wasn’t renewed. Try again.',
        ),
        findsOneWidget,
      );
      expect(library.changes, _firstLoan);
      library.onChange = null;
      await tester.tap(find.text('Renew').first);
      await tester.pumpAndSettle();
      expect(find.text('Loan renewed'), findsOneWidget);
      await _close(tester, library);
    });
  });

  group('renewing every loan', () {
    const all = ['renew_all_loans en'];

    testWidgets('a double tap sends one request', (tester) async {
      final library = await _open(tester);
      final answer = Completer<void>();
      library.onChange = () async {
        await answer.future;
        library
          ..renew('loan-1')
          ..renew('loan-2');
        return _json({
          'loans': {
            'loan': [
              {'id': 'loan-1', 'renewed': 'Y'},
              {'id': 'loan-2', 'renewed': 'Y'},
            ],
          },
        });
      };
      await tester.tap(find.text('Renew all'));
      await tester.tap(find.text('Renew all'));
      await tester.pump();
      expect(find.text('Renewing'), findsOneWidget);
      expect(find.text('Renew'), findsNothing, reason: 'Both are under way');
      await tester.tap(find.text('Renewing'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(library.changes, all);

      answer.complete();
      await tester.pumpAndSettle();
      expect(find.text('Both loans renewed'), findsOneWidget);
      expect(library.changes, all);
      await _close(tester, library);
    });

    testWidgets('tells which loans were not renewed', (tester) async {
      final library = await _open(tester);
      library.onChange = () {
        library.renew('loan-2');
        return _json({
          'loans': {
            'loan': [
              {
                'id': 'loan-1',
                'renewed': 'N',
                'renewmessage': 'Renewed too many times.',
              },
              {'id': 'loan-2', 'renewed': 'Y'},
              {'id': 'loan-3', 'renewed': 'N'},
            ],
          },
        });
      };
      await tester.tap(find.text('Renew all'));
      await tester.pumpAndSettle();
      expect(find.text('1 of 3 loans renewed'), findsOneWidget);
      Finder inLoan(String id, String text) => find.descendant(
        of: find.byKey(ValueKey(id)),
        matching: find.text(text),
      );
      expect(
        inLoan('loan-1', 'Not renewed. Renewed too many times.'),
        findsOneWidget,
      );
      expect(inLoan('loan-1', '10'), findsOneWidget);
      expect(inLoan('loan-2', '28'), findsOneWidget);
      expect(inLoan('loan-2', 'Not renewed'), findsNothing);
      expect(inLoan('loan-3', 'Not renewed'), findsOneWidget);

      library.onChange = () => _json({
        'loans': {
          'loan': [
            {'id': 'loan-1', 'renewed': 'N'},
            {'id': 'loan-2', 'renewed': 'N'},
          ],
        },
      });
      await tester.tap(find.text('Renew all'));
      await tester.pumpAndSettle();
      expect(
        find.text('The library didn’t renew any of your loans'),
        findsOneWidget,
      );
      expect(find.textContaining('Renewed too many times.'), findsNothing);
      await _close(tester, library);
    });

    testWidgets('without a usable answer the due dates decide', (tester) async {
      final library = await _open(tester);
      library.onChange = () {
        library.renew('loan-2');
        return _never();
      };
      await tester.tap(find.text('Renew all'));
      await _wait(tester);
      expect(find.text('1 of 2 loans renewed'), findsOneWidget);

      library.onChange = _never;
      await tester.tap(find.text('Renew all'));
      await _wait(tester);
      expect(
        find.text(
          'The library didn’t answer in time. Your due dates haven’t changed.',
        ),
        findsOneWidget,
      );

      // An answer without any loan in it claims nothing either.
      library.onChange = () => _json({
        'loans': {'loan': []},
      });
      await tester.tap(find.text('Renew all'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'The library couldn’t do this. Your due dates haven’t changed.',
        ),
        findsOneWidget,
      );

      library
        ..onChange = _never
        ..onLists = _status(503);
      await tester.tap(find.text('Renew all'));
      await _wait(tester);
      expect(
        find.text(
          'The library didn’t answer. Check whether your loans were renewed.',
        ),
        findsOneWidget,
      );
      await _close(tester, library);
    });

    testWidgets('an expired library sign-in renews nothing and says so', (
      tester,
    ) async {
      final library = await _open(tester);
      library.onChange = _status(401);
      await tester.tap(find.text('Renew all'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Your library sign-in had ended, so no loans were renewed. Try again.',
        ),
        findsOneWidget,
      );
      expect(library.changes, all);
      await _close(tester, library);
    });
  });

  test('a renewal keeps every page of loans on the list', () async {
    final portal = _Library().portal;
    await portal.restore();
    final offsets = <String?>[];
    final account = LibraryAccount(
      LibraryClient(
        portal,
        baseUrl: 'https://uct.primo.exlibrisgroup.com',
        vid: '27UCT_INST:27UCT',
        client: MockClient((r) async {
          if (r.url.path.endsWith('suprimaLogin')) {
            return http.Response(
              '',
              302,
              headers: {'location': '/discovery/search?jwt=example'},
            );
          }
          if (r.url.path.endsWith('/myaccount')) return _json({});
          if (r.method == 'POST') {
            return _json({
              'loans': {
                'loan': [
                  {'id': 'loan-21', 'renewed': 'Y'},
                ],
              },
            });
          }
          final offset = r.url.queryParameters['offset'];
          offsets.add(offset);
          return _json({
            'loans': {
              'showmore': offset == '41' ? 'N' : 'Y',
              'loan': [
                {'id': 'loan-$offset', 'renew': 'Y', 'duedate': '20270110'},
              ],
            },
          });
        }),
      ),
    );
    await account.loadSection(account.loans);
    await account.loadSection(account.loans, append: true);
    expect(account.loans.rows.map((loan) => loan['id']), ['loan-1', 'loan-21']);
    final outcome = await account.renew(account.loans.rows.last);
    expect(outcome?.message, 'Loan renewed');
    expect(offsets, ['1', '21', '1', '21']);
    expect(account.loans.rows.map((loan) => loan['id']), ['loan-1', 'loan-21']);
    expect(account.loans.more, isTrue);
    account.dispose();
    account.client.dispose();
    portal.dispose();
  });

  group('Libraries', () {
    Future<void> inLibraries(
      WidgetTester tester,
      _Library library,
      Future<void> Function() body, {
      DateTime? now,
    }) async {
      final at = now ?? campusInfoNow;
      tester.view.physicalSize = const Size(400, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = (await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({'contentProfile': '13307'});
        return CampusStore(
          await SharedPreferences.getInstance(),
          portal: library.portal,
          live: campusInfoLive(
            now: () => at.subtract(const Duration(hours: 2)),
          ),
        );
      }))!;
      await http.runWithClient(() async {
        await tester.pumpWidget(
          ClockScope(
            clock: StoppedClock(at),
            child: MaterialApp(
              theme: ridgeTheme(Brightness.light),
              home: LibraryPage(store: store),
            ),
          ),
        );
        await _settle(tester);
        await body();
      }, () => MockClient(library.answer));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 1));
      store.dispose();
    }

    testWidgets('tells an ended sign-in from never having one', (tester) async {
      final library = _Library()..hasSession = false;
      await inLibraries(tester, library, () async {
        expect(find.text('When are your books due?'), findsOneWidget);
        expect(find.text('Sign in with UCT'), findsOneWidget);
        expect(find.text('Your UCT sign-in ended'), findsNothing);

        library.hasSession = true;
        await tester.runAsync(library.portal.restore);
        await _settle(tester);
        expect(find.text('First example'), findsOneWidget);

        library
          ..onLists = _status(401)
          ..uctKnowsStudent = false;
        await tester.drag(find.text('First example'), const Offset(0, 400));
        await _settle(tester);
        await _settle(tester);
        expect(find.text('First example'), findsNothing);
        expect(find.text('Your UCT sign-in ended'), findsOneWidget);
        expect(find.text('Sign in again to see your loans.'), findsOneWidget);
      });
    });

    testWidgets('gives the opening hours, and says when today is different', (
      tester,
    ) async {
      final guest = _Library()..hasSession = false;
      await inLibraries(tester, guest, () async {
        expect(find.text('Opening hours'), findsOneWidget);
        expect(find.textContaining('today'), findsNothing);
      });
      final other = _Library()..hasSession = false;
      await inLibraries(
        tester,
        other,
        now: DateTime.utc(2027, 3, 25, 9),
        () async {
          expect(find.text('Libraries close at 12:30 today'), findsOneWidget);
          await tester.tap(find.text('Opening hours'));
          await _settle(tester);
          expect(find.byType(LibraryHoursPage), findsOneWidget);
        },
      );
    });

    testWidgets('reading starts a new library sign-in by itself', (
      tester,
    ) async {
      final library = _Library();
      await tester.runAsync(() => library.portal.restore());
      await inLibraries(tester, library, () async {
        expect(find.text('First example'), findsOneWidget);
        final passes = library.passes;
        library.expiredPass = 'example-$passes';
        await tester.drag(find.text('First example'), const Offset(0, 400));
        await _settle(tester);
        expect(library.passes, passes + 1);
        expect(find.text('First example'), findsOneWidget);
        expect(find.textContaining('didn’t open'), findsNothing);
      });
    });

    testWidgets('loans stay, and only a pull in vain is worth a word', (
      tester,
    ) async {
      final library = _Library();
      await tester.runAsync(() => library.portal.restore());
      await inLibraries(
        tester,
        library,
        now: uctTime(DateTime.now()),
        () async {
          expect(find.textContaining('Updated '), findsOneWidget);
          library.onLists = _status(503);
          await tester.drag(find.text('First example'), const Offset(0, 400));
          await _settle(tester);
          expect(find.text('First example'), findsOneWidget);
          expect(find.textContaining('Not updated. '), findsOneWidget);
          expect(find.textContaining('Couldn’t load'), findsNothing);
          expect(find.textContaining('didn’t load'), findsNothing);
          expect(find.textContaining('Updated '), findsOneWidget);
        },
      );
    });

    testWidgets('a start without signal asks nobody to sign in', (
      tester,
    ) async {
      FlutterSecureStorage.setMockInitialValues({
        'uct.account.v1': jsonEncode({'id': '123', 'first': 'Test'}),
      });
      final library = _Library()..uctAnswers = false;
      await inLibraries(tester, library, () async {
        expect(library.portal.session, StudentSession.unconfirmed);
        expect(find.text('Couldn’t load your loans'), findsOneWidget);
        expect(find.text(Trouble.offline.words()), findsOneWidget);
        expect(find.textContaining('Sign in'), findsNothing);

        library.uctAnswers = true;
        await tester.tap(find.text('Try again'));
        await _settle(tester);
        expect(find.text('Couldn’t load your loans'), findsNothing);
        expect(find.text('First example'), findsOneWidget);
      });
    });
  });

  group('Quick polls', () {
    Future<_PollsPortal> open(WidgetTester tester, StudentSession start) async {
      final portal = _PollsPortal(start);
      final store = (await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({'contentProfile': '13307'});
        return CampusStore(
          await SharedPreferences.getInstance(),
          portal: portal,
        );
      }))!;
      addTearDown(store.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: QuickPollsPage(store: store),
        ),
      );
      await tester.pumpAndSettle();
      return portal;
    }

    testWidgets('leave the screen when UCT ends the sign-in', (tester) async {
      final portal = await open(tester, StudentSession.active);
      expect(find.text('Which option?'), findsOneWidget);

      // UCT's own ending of a session is one notification, not two.
      portal.move(StudentSession.ended);
      await tester.pumpAndSettle();
      expect(find.text('Which option?'), findsNothing);
      expect(find.text('Your UCT sign-in ended'), findsOneWidget);
      expect(find.text('Sign in again'), findsOneWidget);
      expect(portal.asked, 1);

      portal.move(StudentSession.active);
      await tester.pumpAndSettle();
      expect(find.text('Which option?'), findsOneWidget);
      expect(portal.asked, 2);

      // Anything else the portal has to say is no reason to load again.
      portal.move(StudentSession.active, newGeneration: false);
      await tester.pumpAndSettle();
      expect(portal.asked, 2);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('stay while UCT gives no answer about the same student', (
      tester,
    ) async {
      final portal = await open(tester, StudentSession.active);
      portal.move(StudentSession.unconfirmed);
      await tester.pumpAndSettle();
      expect(find.textContaining('Updated '), findsOneWidget);
      expect(find.text('Which option?'), findsOneWidget);
      expect(find.textContaining('Sign in'), findsNothing);

      portal
        ..student = '456'
        ..question = 'What does the next student think?'
        ..move(StudentSession.active);
      await tester.pumpAndSettle();
      expect(find.text('Which option?'), findsNothing);
      expect(find.text('What does the next student think?'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('without an account say what it is for', (tester) async {
      await open(tester, StudentSession.visitor);
      expect(find.text('Answer UCT’s quick polls'), findsOneWidget);
      expect(find.text('Sign in with UCT'), findsOneWidget);
      expect(find.text('Your UCT sign-in ended'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a start without signal asks nobody to sign in', (
      tester,
    ) async {
      final portal = await open(tester, StudentSession.unconfirmed);
      expect(find.text('Couldn’t load UCT’s polls'), findsOneWidget);
      expect(find.textContaining('Sign in'), findsNothing);
      expect(portal.asked, 0);
      portal.onRestore = StudentSession.active;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Which option?'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}

/// A portal whose session changes on request, with one notification for each
/// change, and with one open poll.
class _PollsPortal extends StudentPortal {
  _PollsPortal(this._session)
    : super(cookieReader: () async => '', cookieClearer: () async {}) {
    authenticated = _session == StudentSession.active;
  }

  StudentSession _session;
  int _moves = 0;
  String student = '123';
  String question = 'Which option?';
  int asked = 0;

  /// What asking UCT leads to.
  StudentSession? onRestore;

  void move(StudentSession session, {bool newGeneration = true}) {
    _session = session;
    authenticated = session == StudentSession.active;
    if (newGeneration) _moves++;
    notifyListeners();
  }

  @override
  StudentSession get session => _session;
  @override
  bool get offline => _session == StudentSession.unconfirmed;
  @override
  int get generation => _moves;
  @override
  String? get account => _session == StudentSession.visitor ? null : student;
  @override
  String? get personId => authenticated ? student : null;

  @override
  Future<bool> restore() async {
    if (onRestore case final next?) move(next);
    return authenticated;
  }

  @override
  Future<dynamic> productValue(
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    bool secondary = false,
  }) async {
    asked++;
    return [
      {
        'pollId': 5,
        'pollOccurrenceId': 7,
        'enabled': true,
        'selectedAnswer': null,
        'poll': {
          'question': question,
          'responseType': 'SingleSelection',
          'pollAnswers': [
            {'answerId': 2, 'answerOrder': 1, 'answer': 'First'},
            {'answerId': 3, 'answerOrder': 2, 'answer': 'Second'},
          ],
        },
      },
    ];
  }
}
