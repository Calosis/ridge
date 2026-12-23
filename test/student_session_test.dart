import 'dart:async';
import 'dart:convert';
import 'dart:io' show HandshakeException, SocketException;

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/portal/student_models.dart';

http.Response _json(Object? value, {int status = 200}) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json'},
);

http.Response _signedIn({int person = 123, String first = 'Naledi'}) => _json({
  'personID': person,
  'profileID': '13307',
  'authUserInfo': {'profileGroupId': '11769'},
  'firstname': first,
  'surname': 'Mokoena',
});

/// What UCT answers when it knows nobody.
http.Response _nobody() => _json({'orgCode': '283'});

Never _noSignal() => throw const SocketException('No route to host');

class _Uct {
  FutureOr<http.Response> Function(http.Request request) answer = (_) =>
      _signedIn();
  var cookies = 'test-session=opaque';
  final asked = <String>[];
  int cleared = 0;

  /// Ridge as it starts, with whatever the phone still has.
  StudentPortal start() {
    final portal = StudentPortal(
      cookieReader: () async => cookies,
      cookieClearer: () async {
        cleared++;
        cookies = '';
      },
      requestTimeout: const Duration(milliseconds: 200),
      client: MockClient((request) async {
        asked.add(request.url.path);
        return await answer(request);
      }),
    );
    addTearDown(portal.dispose);
    return portal;
  }
}

final _exam = StudentEvent.fromJson({
  'description1': 'ABC1234S Exam',
  'start': '2026-11-20T09:00:00+02:00',
}, calendar: 'Examinations');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Uct uct;
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    uct = _Uct();
  });

  Future<Map<String, String>> stored() async {
    await pumpEventQueue();
    return const FlutterSecureStorage().readAll();
  }

  /// Signed in and synced once, then closed.
  Future<void> signedInBefore() async {
    final portal = uct.start();
    expect(await portal.restore(), isTrue);
    portal.updateExams([_exam]);
    await pumpEventQueue();
    uct.asked.clear();
  }

  test('Nobody signed in here is a visitor, online or not', () async {
    uct.cookies = '';
    final portal = uct.start();
    expect(portal.session, StudentSession.visitor);
    expect(await portal.restore(), isFalse);
    expect(portal.session, StudentSession.visitor);
    expect(portal.offline, isFalse);
    expect(portal.account, isNull);
    expect(await stored(), isEmpty);

    // Cookies of a visitor's web page prove nothing either.
    uct
      ..cookies = 'guest=opaque'
      ..answer = (_) => _noSignal();
    expect(await portal.restore(), isFalse);
    expect(portal.session, StudentSession.visitor);
    uct.answer = (_) => _nobody();
    expect(await portal.restore(), isFalse);
    expect(portal.session, StudentSession.visitor);
  });

  test('A start without a network keeps the student and asks for nothing '
      'personal', () async {
    await signedInBefore();
    uct.answer = (_) => _noSignal();

    final portal = uct.start();
    await portal.recall();
    // Known before anything is asked, so nothing flashes past.
    expect(portal.session, StudentSession.unconfirmed);
    expect(portal.offline, isFalse);
    expect(uct.asked, isEmpty);

    var heard = 0;
    portal.addListener(() => heard++);
    expect(await portal.restore(), isFalse);
    expect(portal.session, StudentSession.unconfirmed);
    expect(portal.offline, isTrue);
    expect(heard, greaterThan(0));
    expect(portal.authenticated, isFalse);
    expect(portal.personId, isNull);
    expect(portal.account, '123');
    expect(portal.firstName, 'Naledi');
    expect(portal.examEvents.single.start, _exam.start);

    uct.asked.clear();
    for (final request in [
      () => portal.terms(),
      () => portal.alerts(),
      () => portal.markAlertRead('1'),
      () => portal.timetable(DateTime(2026), DateTime(2027)),
      () => portal.outlookAuthorization(),
    ]) {
      await expectLater(
        request(),
        throwsA(
          isA<PortalException>()
              .having((e) => e.requiresLogin, 'requiresLogin', isFalse)
              .having((e) => e.message, 'message', contains('connect')),
        ),
      );
    }
    expect(uct.asked, isEmpty);
    // And nothing can be saved in their name.
    portal.updateExams([]);
    expect(portal.examEvents, hasLength(1));
  });

  for (final (name, answer) in <(String, FutureOr<http.Response> Function())>[
    ('no network', _noSignal),
    (
      'a Wi-Fi sign-in page in between',
      () => throw const HandshakeException('CERTIFICATE_VERIFY_FAILED'),
    ),
    ('a timeout', () => Completer<http.Response>().future),
    ('500', () => http.Response('', 500)),
    ('503', () => http.Response('', 503)),
    ('429', () => http.Response('', 429)),
    ('a page instead of data', () => http.Response('<html></html>', 200)),
    ('data of another shape', () => _json([])),
    ('an error UCT reports', () => _json({'type': 'E'})),
  ]) {
    test('Not an answer about the session: $name', () async {
      await signedInBefore();
      uct.answer = (_) => answer();
      final portal = uct.start();
      expect(await portal.restore(), isFalse);
      expect(portal.session, StudentSession.unconfirmed);
      expect(portal.offline, isTrue);
      expect((await stored())['uct.account.v1'], isNot(contains('ended')));
    });
  }

  test(
    'A senseless answer to an open session does not leave it waiting',
    () async {
      final portal = uct.start();
      expect(await portal.restore(), isTrue);
      uct.answer = (_) => _json([]);
      expect(await portal.restore(), isFalse);
      expect(portal.session, StudentSession.unconfirmed);
      expect(portal.offline, isTrue);
    },
  );

  for (final (name, answer) in <(String, http.Response Function())>[
    ('nobody', _nobody),
    ('401', () => http.Response('', 401)),
    ('403', () => http.Response('', 403)),
    ('302', () => http.Response('', 302)),
    ('noSSOSession', () => _json({'noSSOSession': true})),
    ('authGuardFailure', () => _json({'authGuardFailure': true})),
    (
      'a guest',
      () => _json({'personID': 123, 'profileID': '349', 'anonUser': '349'}),
    ),
    (
      'another profile',
      () => _json({
        'personID': 123,
        'profileID': '13307',
        'authUserInfo': {'profileGroupId': '1'},
      }),
    ),
  ]) {
    test('UCT ends the session: $name', () async {
      final portal = uct.start();
      await portal.restore();
      final generation = portal.generation;
      var heard = 0;
      portal.addListener(() => heard++);

      uct.answer = (_) => answer();
      expect(await portal.restore(), isFalse);
      expect(portal.session, StudentSession.ended);
      expect(portal.authenticated, isFalse);
      expect(portal.personId, isNull);
      expect(portal.generation, greaterThan(generation));
      expect(heard, 1);

      // It stays ended after a start without a network.
      await pumpEventQueue();
      uct.answer = (_) => _noSignal();
      final reopened = uct.start();
      expect(await reopened.restore(), isFalse);
      expect(reopened.session, StudentSession.ended);
      expect(reopened.offline, isFalse);

      // Until the student signs in again.
      uct.answer = (_) => _signedIn();
      expect(await reopened.restore(), isTrue);
      expect(reopened.session, StudentSession.active);
      expect((await stored())['uct.account.v1'], isNot(contains('ended')));
    });
  }

  group('A session UCT renews while other requests are open', () {
    /// The first request is answered with a new cookie. The second was sent
    /// with the old one, and [refusal] comes after the first answer.
    Future<(StudentPortal, List<String>, Future<Object?>)> renewed(
      http.Response Function() refusal, {
      http.Response Function()? again,
      Future<Object?> Function(StudentPortal portal)? ask,
    }) async {
      final sent = <String>[];
      final held = Completer<void>();
      final portal = StudentPortal(
        cookieReader: () async => uct.cookies,
        cookieClearer: () async => uct.cookies = '',
        cookieWriter: (_, values) async =>
            uct.cookies = values.single.split(';').first,
        client: MockClient((request) async {
          final cookie = request.headers['Cookie'] ?? '';
          if (request.url.path == '/campusm/sso/state') return _signedIn();
          if (request.url.path.endsWith('/first')) {
            return http.Response(
              '{}',
              200,
              headers: {'set-cookie': 'test-session=renewed; Path=/'},
            );
          }
          sent.add(cookie);
          if (sent.length > 1) return (again ?? () => _json({'fine': true}))();
          await held.future;
          return refusal();
        }),
      );
      addTearDown(portal.dispose);
      expect(await portal.restore(), isTrue);

      final second = (ask ?? (portal) => portal.productValue('/x/second'))(
        portal,
      ).then<Object?>((value) => value, onError: (Object error) => error);
      await pumpEventQueue();
      await portal.productValue('/x/first');
      held.complete();
      return (portal, sent, second);
    }

    final refusals = <(String, http.Response Function())>[
      ('a redirect', () => http.Response('', 302)),
      ('401', () => http.Response('', 401)),
      ('no session', () => _json({'noSSOSession': true})),
      ('a guard', () => _json({'authGuardFailure': true})),
    ];
    for (final (name, refusal) in refusals) {
      test('is asked again with the new cookie: $name', () async {
        final (portal, sent, second) = await renewed(refusal);
        expect(await second, {'fine': true});
        expect(sent, ['test-session=opaque', 'test-session=renewed']);
        expect(portal.session, StudentSession.active);
      });
    }

    test('is over when the new cookie is refused too, asked once', () async {
      http.Response refusal() => http.Response('', 401);
      final (portal, sent, second) = await renewed(refusal, again: refusal);
      expect(await second, isA<PortalException>());
      expect(sent, hasLength(2));
      expect(portal.session, StudentSession.ended);
    });

    test('never sends a change twice', () async {
      final (_, sent, second) = await renewed(
        () => http.Response('', 401),
        ask: (portal) => portal.productValue('/x/second', body: {'a': 1}),
      );
      expect(await second, isA<PortalException>());
      expect(sent, ['test-session=opaque']);
    });
  });

  test('The same cookie is not asked with twice', () async {
    final portal = uct.start();
    await portal.restore();
    uct.asked.clear();
    uct.answer = (_) => http.Response('', 401);
    await expectLater(
      portal.productValue('/x/second'),
      throwsA(isA<PortalException>()),
    );
    expect(uct.asked, ['/x/second']);
    expect(portal.session, StudentSession.ended);
  });

  test('A phone that cannot keep a cookie still has the answer', () async {
    for (final error in [
      PlatformException(code: 'busy'),
      MissingPluginException(),
    ]) {
      final portal = StudentPortal(
        cookieReader: () async => uct.cookies,
        cookieClearer: () async {},
        cookieWriter: (_, _) async => throw error,
        client: MockClient((_) async {
          final answer = _signedIn();
          return http.Response(
            answer.body,
            200,
            headers: {'set-cookie': 'test-session=renewed; Path=/'},
          );
        }),
      );
      addTearDown(portal.dispose);
      expect(await portal.restore(), isTrue);
    }
  });

  test('Without a session cookie there is nothing left to ask with', () async {
    await signedInBefore();
    uct.cookies = '';
    final portal = uct.start();
    expect(await portal.restore(), isFalse);
    expect(uct.asked, isEmpty);
    expect(portal.session, StudentSession.ended);
  });

  test('Losing the network while in use changes nothing', () async {
    final portal = uct.start();
    await portal.restore();
    portal.updateExams([_exam]);
    final generation = portal.generation;
    var heard = 0;
    portal.addListener(() => heard++);

    uct.answer = (_) => _noSignal();
    expect(await portal.restore(), isFalse);
    await expectLater(
      portal.alerts(),
      throwsA(
        isA<PortalException>().having(
          (e) => e.requiresLogin,
          'requiresLogin',
          isFalse,
        ),
      ),
    );
    expect(portal.session, StudentSession.active);
    expect(portal.generation, generation);
    expect(portal.examEvents, hasLength(1));
    expect(heard, 0);
  });

  test('The network comes back and the session is still good', () async {
    await signedInBefore();
    uct.answer = (_) => _noSignal();
    final portal = uct.start();
    await portal.restore();
    final generation = portal.generation;

    uct.answer = (_) => _signedIn();
    expect(await portal.restore(), isTrue);
    expect(portal.session, StudentSession.active);
    expect(portal.offline, isFalse);
    // Pages load again.
    expect(portal.generation, greaterThan(generation));
    expect(portal.examEvents, hasLength(1));
  });

  test('The network comes back and the session ended meanwhile', () async {
    await signedInBefore();
    uct.answer = (_) => _noSignal();
    final portal = uct.start();
    await portal.restore();
    expect(portal.session, StudentSession.unconfirmed);
    var heard = 0;
    portal.addListener(() => heard++);

    uct.answer = (_) => _nobody();
    expect(await portal.restore(), isFalse);
    expect(portal.session, StudentSession.ended);
    expect(heard, 1);
    // What was saved stays until the student signs out.
    expect(portal.examEvents, hasLength(1));
  });

  test('Someone else signs in after a start without a network', () async {
    await signedInBefore();
    uct.answer = (_) => _noSignal();
    final portal = uct.start();
    await portal.restore();
    expect(portal.examEvents, hasLength(1));
    final generation = portal.generation;

    uct.answer = (_) => _signedIn(person: 456, first: 'Sipho');
    expect(await portal.restore(), isTrue);
    expect(portal.account, '456');
    expect(portal.firstName, 'Sipho');
    expect(portal.examEvents, isEmpty);
    expect(portal.generation, greaterThan(generation));
    final kept = await stored();
    expect(kept.keys, ['uct.account.v1']);
    expect(kept['uct.account.v1'], isNot(contains('Naledi')));
  });

  test('Exams saved for another account are not shown', () async {
    await signedInBefore();
    FlutterSecureStorage.setMockInitialValues({
      ...await stored(),
      'uct.account.v1': '{"id":"456","first":"Sipho"}',
    });
    uct.answer = (_) => _noSignal();
    final portal = uct.start();
    await portal.restore();
    expect(portal.account, '456');
    expect(portal.examEvents, isEmpty);
  });

  test('Signing out without a network leaves no trace', () async {
    await signedInBefore();
    uct.answer = (_) => _noSignal();
    final portal = uct.start();
    await portal.restore();

    final leaving = portal.signOut();
    // At once, whatever still has to be tidied up.
    expect(portal.session, StudentSession.visitor);
    expect(portal.examEvents, isEmpty);
    await leaving;
    expect(portal.account, isNull);
    expect(portal.firstName, isNull);
    expect(uct.cleared, 1);
    expect(await stored(), isEmpty);

    final reopened = uct.start();
    await reopened.restore();
    expect(reopened.session, StudentSession.visitor);
  });

  test('A late reply about the last account does not touch the next', () async {
    await signedInBefore();
    for (final late in [
      http.Response('', 401),
      _json({'noSSOSession': true}),
      _nobody(),
      _signedIn(),
    ]) {
      final slow = Completer<http.Response>();
      uct
        ..cookies = 'test-session=opaque'
        ..answer = (_) => slow.future;
      final portal = uct.start();
      final asked = portal.restore();
      await pumpEventQueue();
      uct.answer = (_) => http.Response('', 302);
      await portal.signOut();

      uct
        ..cookies = 'test-session=second'
        ..answer = (_) => _signedIn(person: 456, first: 'Sipho');
      expect(await portal.restore(), isTrue);
      slow.complete(late);
      expect(await asked, isFalse);
      await pumpEventQueue();
      expect(portal.session, StudentSession.active);
      expect(portal.personId, '456');
      expect((await stored())['uct.account.v1'], contains('Sipho'));
    }
  });

  test('Asking twice at the same time asks UCT once', () async {
    await signedInBefore();
    final portal = uct.start();
    expect(await Future.wait([portal.restore(), portal.restore()]), [
      true,
      true,
    ]);
    expect(uct.asked, ['/campusm/sso/state']);
  });

  test(
    'An older version that saved only exams still knows the student',
    () async {
      await signedInBefore();
      final exams = (await stored())['uct.exam-timetable.v1']!;
      FlutterSecureStorage.setMockInitialValues({
        'uct.exam-timetable.v1': exams,
      });
      uct.answer = (_) => _noSignal();
      final portal = uct.start();
      await portal.restore();
      expect(portal.session, StudentSession.unconfirmed);
      expect(portal.account, '123');
      expect(portal.firstName, isNull);
      expect(portal.examEvents, hasLength(1));
    },
  );

  test('A phone that cannot read its cookies says nothing about UCT', () async {
    await signedInBefore();
    final portal = StudentPortal(
      cookieReader: () async => throw PlatformException(code: 'busy'),
      client: MockClient((_) async => fail('Asked without cookies')),
    );
    addTearDown(portal.dispose);
    expect(await portal.restore(), isFalse);
    expect(portal.session, StudentSession.unconfirmed);
  });

  test('Damaged memory is the same as none', () async {
    for (final saved in ['', '[]', '{"id":7}', '{"id":"0"}', '{"id":"x"}']) {
      FlutterSecureStorage.setMockInitialValues({'uct.account.v1': saved});
      final portal = uct.start();
      await portal.recall();
      expect(portal.session, StudentSession.visitor, reason: saved);
    }
  });
}
