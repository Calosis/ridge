import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/mail/outlook_client.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/api/transport/reading.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/app/ridge_shell.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/features/mail/inbox_check.dart';
import 'package:ridge/features/today/pins/pin_board.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/campus_snapshots.dart';

class _Store extends CampusStore {
  _Store(super.preferences, {super.portal, this.mailbox})
    : super(
        client: MockClient((_) async => http.Response('', 503)),
        live: LiveData(
          client: MockClient((_) async => http.Response('', 503)),
          storage: LiveStorage.memory(),
        ),
      );

  /// Outlook, for the test that has some mail.
  final http.Client? mailbox;

  @override
  late final inbox = InboxCheck(
    studentPortal,
    client: OutlookClient(
      portal: studentPortal,
      client: mailbox ?? MockClient((_) async => http.Response('', 503)),
    ),
  );

  @override
  Future<void> refreshShuttleCatalogue() async {}
}

/// Counts what Ridge asks UCT as it is opened, left and opened again.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  useCampusSnapshots();

  late DateTime now;
  late List<String> asked;

  /// UCT answers, is down (null), or cannot be reached at all (throws).
  late Object? Function(String path) uct;

  int count(String path) => asked.where((p) => p.startsWith(path)).length;
  ({int state, int alerts}) counts() =>
      (state: count('/campusm/sso/state'), alerts: count('/campusm/alerts'));

  Object? answers(String path) => switch (path) {
    '/campusm/sso/state' => {
      'personID': 1234567,
      'profileID': '13307',
      'firstname': 'Test',
      'authUserInfo': {'profileGroupId': '11769'},
    },
    _ when path.startsWith('/campusm/alerts') => {'alerts': <Object>[]},
    _ => null,
  };

  setUp(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final (name, reply) in const [
      ('ridge/session', null),
      ('plugins.flutter.io/path_provider', '/tmp/ridge-shell-map-cache'),
    ]) {
      final channel = MethodChannel(name);
      messenger.setMockMethodCallHandler(channel, (_) async => reply);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }
    now = DateTime.now();
    asked = [];
    uct = answers;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
    }
    await tester.pump();
  }

  Future<CampusStore> start(WidgetTester tester, {http.Client? mailbox}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'ridgeWelcomed': true});
    FlutterSecureStorage.setMockInitialValues({
      'uct.account.v1': '{"id":"1234567","first":"Test"}',
    });
    final store = _Store(
      await SharedPreferences.getInstance(),
      mailbox: mailbox,
      portal: StudentPortal(
        client: MockClient((request) async {
          asked.add(request.url.path);
          final answer = uct(request.url.path);
          return answer == null
              ? http.Response('', 503)
              : http.Response(
                  jsonEncode(answer),
                  200,
                  headers: {'content-type': 'application/json'},
                );
        }),
        cookieReader: () async => 'session=test',
      ),
    );
    await tester.runAsync(store.load);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: CampusShell(store: store, now: () => now),
      ),
    );
    await settle(tester);
    return store;
  }

  Future<void> leave(WidgetTester tester) async {
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
  }

  Future<void> comeBack(WidgetTester tester, {required Duration after}) async {
    now = now.add(after);
    for (final state in const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(tester);
  }

  Future<void> close(WidgetTester tester, CampusStore store) async {
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  }

  testWidgets('Home says how much mail is unread without opening Mail', (
    tester,
  ) async {
    uct = (path) => path == '/cmauth/oauth/token'
        ? {'access_token': 'made-up', 'expires_in': 3600}
        : answers(path);
    final outlook = <String>[];
    final store = await start(
      tester,
      mailbox: MockClient((request) async {
        outlook.add('${request.method} ${request.url.path}');
        return http.Response(
          '{"unreadItemCount": 7}',
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    expect(outlook, ['GET /v1.0/me/mailFolders/inbox']);
    expect(
      find.descendant(of: find.byType(PinBoard), matching: find.text('7')),
      findsOneWidget,
    );
    await close(tester, store);
  });

  testWidgets('a start asks once, and a return seconds later nothing', (
    tester,
  ) async {
    final store = await start(tester);
    expect(store.studentPortal.session, StudentSession.active);
    expect(counts(), (state: 1, alerts: 1));

    // The fingerprint prompt covers Ridge, and goes away again.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    now = now.add(const Duration(seconds: 8));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(counts(), (state: 1, alerts: 1));

    await leave(tester);
    await comeBack(tester, after: const Duration(seconds: 10));
    expect(counts(), (state: 1, alerts: 1));
    await close(tester, store);
  });

  testWidgets('a return after two minutes asks once', (tester) async {
    final store = await start(tester);
    await leave(tester);
    await comeBack(tester, after: const Duration(minutes: 2));
    expect(counts(), (state: 2, alerts: 2));

    // And that one counts from now on.
    await leave(tester);
    await comeBack(tester, after: const Duration(seconds: 30));
    expect(counts(), (state: 2, alerts: 2));
    await close(tester, store);
  });

  testWidgets('only an answer counts, not an attempt', (tester) async {
    uct = (_) => null;
    final store = await start(tester);
    expect(store.studentPortal.session, StudentSession.unconfirmed);
    final before = count('/campusm/sso/state');

    // Wi-Fi was switched on.
    uct = answers;
    await leave(tester);
    await comeBack(tester, after: const Duration(seconds: 5));
    expect(count('/campusm/sso/state'), before + 1);
    expect(store.studentPortal.session, StudentSession.active);
    expect(count('/campusm/alerts'), 1);
    await close(tester, store);
  });

  testWidgets('a look that UCT did not answer does not count either', (
    tester,
  ) async {
    final store = await start(tester);
    uct = (_) => null;
    await leave(tester);
    await comeBack(tester, after: const Duration(minutes: 2));
    expect(store.studentPortal.session, StudentSession.active);
    final before = count('/campusm/sso/state');

    uct = answers;
    await leave(tester);
    await comeBack(tester, after: const Duration(seconds: 10));
    expect(count('/campusm/sso/state'), before + 1);
    await close(tester, store);
  });

  testWidgets('notices that did not load are asked for on every return', (
    tester,
  ) async {
    uct = (path) => path.startsWith('/campusm/alerts') ? null : answers(path);
    final store = await start(tester);
    final before = count('/campusm/alerts');
    uct = answers;
    await leave(tester);
    await comeBack(tester, after: const Duration(seconds: 10));
    expect(count('/campusm/alerts'), before + 1);
    await close(tester, store);
  });

  testWidgets('signing out forgets when Ridge last looked', (tester) async {
    final store = await start(tester);
    await tester.runAsync(store.studentPortal.signOut);
    await settle(tester);
    // Nobody is signed in there any more.
    uct = (path) =>
        path == '/campusm/sso/state' ? {'personID': 0} : answers(path);
    final before = counts();
    await leave(tester);
    await comeBack(tester, after: const Duration(seconds: 10));
    expect(store.studentPortal.session, StudentSession.visitor);
    expect(counts(), (state: before.state + 1, alerts: before.alerts));
    await close(tester, store);
  });

  testWidgets('without a connection it asks every 15 seconds, and catches up '
      'when requests get through', (tester) async {
    final store = await start(tester);
    uct = (_) => throw http.ClientException('No connection');
    now = now.add(const Duration(minutes: 1));
    await tester.pump(const Duration(minutes: 1));
    await settle(tester);
    expect(Connection.instance.lost, isTrue);
    expect(
      store.studentPortal.session,
      isNot(StudentSession.ended),
      reason: 'silence is not a sign-out',
    );

    final before = counts();
    uct = answers;
    await tester.pump(const Duration(seconds: 15));
    await settle(tester);
    expect(Connection.instance.lost, isFalse);
    expect(store.studentPortal.session, StudentSession.active);
    expect(counts().alerts, greaterThan(before.alerts));
    expect(store.notices.summary.silent, isEmpty);

    // Nothing is left that keeps asking.
    final after = counts();
    await tester.pump(const Duration(seconds: 40));
    await settle(tester);
    expect(counts(), after);
    await close(tester, store);
  });

  testWidgets('while UCT is out of reach and other pages answer, it asks now '
      'and then, not without end', (tester) async {
    final store = await start(tester);
    uct = (_) => throw http.ClientException('No connection');
    now = now.add(const Duration(minutes: 1));
    await tester.pump(const Duration(minutes: 1));
    await settle(tester);

    final before = asked.length;
    for (var i = 0; i < 60; i++) {
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
    await settle(tester);
    expect(asked.length, greaterThan(before), reason: 'it keeps trying');
    expect(asked.length - before, lessThan(60));
    await close(tester, store);
  });
}
