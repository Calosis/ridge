import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/study/study_desk.dart';
import 'package:ridge/features/notices/notices_feed.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Never finishes clearing up.
class _StuckNotices extends NoticesFeed {
  _StuckNotices({required super.portal, required super.preferences});

  @override
  Future<void> signedOut() => Completer<void>().future;
}

class _BrokenStudy extends StudyDesk {
  _BrokenStudy(super.preferences, super.portal);

  @override
  Future<void> signedOut() => throw StateError('Synthetic failure');
}

class _Portal extends StudentPortal {
  _Portal(List<String> events)
    : super(
        cookieReader: () async => '',
        cookieClearer: () async => events.add('portal'),
        client: MockClient((_) async => http.Response('{}', 200)),
      ) {
    authenticated = true;
    displayName = 'Test Student';
    personId = 'TEST001';
  }

  void speakUp() => notifyListeners();
}

void main() {
  setUp(() {
    // The phone answers at once, in fake time too.
    for (final name in [
      'ridge/session',
      'plugins.it_nomads.com/flutter_secure_storage',
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
  });

  testWidgets('Signing out reaches UCT when one step throws and one hangs', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final events = <String>[];
    final portal = _Portal(events);
    final store = CampusStore(
      preferences,
      portal: portal,
      secondarySignOut: () async => events.add('amathuba'),
      notices: _StuckNotices(portal: portal, preferences: preferences),
      study: _BrokenStudy(preferences, portal),
    )..onSignedOut = () => events.add('routes');
    addTearDown(store.dispose);
    expect(store.personal.isVisitor, isFalse);

    var done = false;
    unawaited(store.signOut().then((_) => done = true));
    await tester.pump();
    expect(portal.authenticated, isTrue, reason: 'still clearing up');
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();

    expect(done, isTrue);
    expect(events, ['amathuba', 'portal', 'routes']);
    expect(portal.authenticated, isFalse);
    expect(portal.personId, isNull);
    expect(store.personal.isVisitor, isTrue);
  });

  testWidgets('A sign-in left in Amathuba is reported after UCT is closed', (
    tester,
  ) async {
    for (final (disconnect, expected) in <(Future<void> Function(), Matcher)>[
      (() async => throw StateError('Synthetic failure'), isStateError),
      (() => Completer<void>().future, isA<TimeoutException>()),
    ]) {
      SharedPreferences.setMockInitialValues({});
      final events = <String>[];
      final portal = _Portal(events);
      final store = CampusStore(
        await SharedPreferences.getInstance(),
        portal: portal,
        secondarySignOut: disconnect,
      )..onSignedOut = () => events.add('routes');

      Object? problem;
      unawaited(
        store.signOut().then((_) {}, onError: (Object e) => problem = e),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 3));

      expect(problem, expected);
      expect(events, ['portal', 'routes']);
      expect(portal.authenticated, isFalse);
      store.dispose();
    }
  });

  testWidgets('News from UCT while signing out does not reopen the '
      'student’s own data', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final portal = _Portal([]);
    final store = CampusStore(
      preferences,
      portal: portal,
      notices: _StuckNotices(portal: portal, preferences: preferences),
      secondarySignOut: () async {},
    );
    addTearDown(store.dispose);
    expect(store.personal.isVisitor, isFalse);
    expect(store.study, isNotNull);
    expect(preferences.getString('study.owner'), isNotNull);

    unawaited(store.signOut());
    await tester.pump(const Duration(seconds: 1));
    // A late reply, while the notices are still being cleared.
    portal.speakUp();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();

    expect(portal.authenticated, isFalse);
    expect(store.personal.isVisitor, isTrue);
    expect(preferences.getString('study.owner'), isNull);
  });
}
