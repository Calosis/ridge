import 'dart:async';

import 'package:flutter/services.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/core/device_security.dart';
import 'package:ridge/core/screen_privacy.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/features/welcome/biometric_gate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The time on the phone, so that nobody waits for a real absence.
var time = DateTime(2026, 9, 14, 8);

class TestSecurity extends DeviceSecurity {
  TestSecurity(super.preferences) : super(now: () => time);

  int prompts = 0;
  Completer<bool>? pending;

  @override
  Future<void> check() async {}

  @override
  Future<bool> authenticate({String reason = ''}) async {
    if (busy) return false;

    prompts++;
    busy = true;
    notifyListeners();
    final success = await (pending = Completer<bool>()).future;
    if (success) locked = false;
    busy = false;
    notifyListeners();
    return success;
  }
}

class _Portal extends StudentPortal {
  _Portal(this.session) {
    authenticated = session == StudentSession.active;
  }

  @override
  final StudentSession session;
}

class _DelayedBiometrics extends LocalAuthentication {
  final available = Completer<List<BiometricType>>();

  @override
  Future<List<BiometricType>> getAvailableBiometrics() => available.future;
}

class _Biometrics extends LocalAuthentication {
  _Biometrics(this.types);

  final List<BiometricType> types;

  @override
  Future<List<BiometricType>> getAvailableBiometrics() async => types;
}

class TestStore extends CampusStore {
  TestStore(super.preferences, {super.portal});

  late final TestSecurity _security = TestSecurity(preferences);

  @override
  TestSecurity get security => _security;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Disposing device security ignores a late biometric result', () async {
    SharedPreferences.setMockInitialValues({});
    final auth = _DelayedBiometrics();
    final security = DeviceSecurity(
      await SharedPreferences.getInstance(),
      auth: auth,
    );
    var notifications = 0;
    security.addListener(() => notifications++);

    final pending = security.check();
    security.dispose();
    auth.available.complete([BiometricType.face]);
    await pending;

    expect(notifications, 0);
  });

  group('Ridge names what the phone recognises its owner by', () {
    const android = [BiometricType.weak, BiometricType.strong];
    for (final (name, types, built, way) in [
      ('Face ID', [BiometricType.face], null, UnlockWay.faceId),
      ('Touch ID', [BiometricType.fingerprint], null, UnlockWay.touchId),
      ('a finger only', android, ['fingerprint'], UnlockWay.fingerprint),
      ('a weak face only', [BiometricType.weak], ['face'], UnlockWay.face),
      ('both', android, ['fingerprint', 'face'], UnlockWay.either),
      ('an Android that lists neither', android, <String>[], UnlockWay.either),
      ('an Android that does not answer', android, null, UnlockWay.either),
    ]) {
      test(name, () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(ScreenPrivacy.channel, (call) async {
          if (built == null) throw MissingPluginException();
          expect(call.method, 'unlockWays');
          return built;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(ScreenPrivacy.channel, null),
        );
        SharedPreferences.setMockInitialValues({});
        final security = DeviceSecurity(
          await SharedPreferences.getInstance(),
          auth: _Biometrics(types),
        );
        addTearDown(security.dispose);
        await security.check();
        expect(security.available, isTrue);
        expect(security.way, way);
      });
    }
  });

  for (final (way, words, backup) in [
    (UnlockWay.fingerprint, 'your fingerprint', 'Your phone’s PIN or pattern'),
    (UnlockWay.face, 'your face', 'Your phone’s PIN or pattern'),
    (
      UnlockWay.either,
      'your fingerprint or face',
      'Your phone’s PIN or pattern',
    ),
    (UnlockWay.screenLock, 'your phone’s PIN or pattern', null),
    (UnlockWay.touchId, 'Touch ID', 'Your passcode'),
    (UnlockWay.faceId, 'Face ID', 'Your passcode'),
    (UnlockWay.passcode, 'your passcode', null),
  ]) {
    testWidgets('The offer, its answer and the door name $words', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final store = TestStore(
        await SharedPreferences.getInstance(),
        portal: _Portal(StudentSession.active),
      );
      store.security
        ..available = true
        ..way = way;
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: BiometricGate(
            store: store,
            child: const Scaffold(body: Text('Inside app')),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Lock Ridge?'), findsOneWidget);
      expect(find.text('Inside app'), findsOneWidget, reason: 'behind it');
      final says = tester
          .widget<Text>(find.textContaining('Ridge will ask for'))
          .data!;
      expect(says, startsWith('Ridge will ask for $words when you open it. '));
      expect(
        says,
        backup == null
            ? isNot(contains('works too'))
            : endsWith('$backup works too.'),
      );

      await tester.tap(find.text('Lock Ridge'));
      await tester.pump();
      expect(store.security.enabled, isFalse, reason: 'the phone asks first');
      store.security.pending!.complete(true);
      await tester.pumpAndSettle();
      expect(store.security.enabled, isTrue);
      expect(find.text('Lock Ridge?'), findsNothing);
      expect(find.text('Inside app').hitTestable(), findsOneWidget);
      expect(find.text('Ridge now asks for $words.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));

      store.security.lock();
      await tester.pump();
      expect(find.text('Ridge is locked'), findsOneWidget);
      expect(
        find.text('${words[0].toUpperCase()}${words.substring(1)} opens it.'),
        findsOneWidget,
      );
      expect(find.text('Inside app'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  Future<TestStore> openGate(
    WidgetTester tester, {
    bool enabled = true,
    Widget child = const Text('Inside app'),
  }) async {
    // Tests run one after another in one binding.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    SharedPreferences.setMockInitialValues({'biometricUnlock': enabled});
    final store = TestStore(await SharedPreferences.getInstance());
    store.studentPortal.authenticated = true;
    store.security.locked = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: BiometricGate(
          store: store,
          child: Scaffold(body: child),
        ),
      ),
    );
    return store;
  }

  for (final (session, locks) in [
    (StudentSession.visitor, false),
    (StudentSession.active, true),
    (StudentSession.unconfirmed, true),
    (StudentSession.ended, true),
  ]) {
    testWidgets('What is saved stays behind the lock: ${session.name}', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'biometricUnlock': true});
      final store = TestStore(
        await SharedPreferences.getInstance(),
        portal: _Portal(session),
      );
      store.security.locked = true;
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: BiometricGate(store: store, child: const Text('Inside app')),
        ),
      );
      expect(find.text('Unlock Ridge'), locks ? findsOneWidget : findsNothing);
      expect(find.text('Inside app'), locks ? findsNothing : findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('Entries that moved to a new phone are behind the lock too', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'biometricUnlock': true,
      'personal.space': 'an-account-of-the-old-phone',
    });
    final store = TestStore(
      await SharedPreferences.getInstance(),
      portal: _Portal(StudentSession.visitor),
    );
    store.security.locked = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: BiometricGate(store: store, child: const Text('Inside app')),
      ),
    );
    expect(find.text('Unlock Ridge'), findsOneWidget);
    expect(find.text('Inside app'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  /// What Android reports for one trip, in order.
  void go(WidgetTester tester, List<AppLifecycleState> states) {
    for (final state in states) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  const covered = [AppLifecycleState.inactive];
  const back = [AppLifecycleState.resumed];
  const away = [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ];
  const home = [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ];

  /// Android says that Ridge itself started another screen.
  Future<void> openedOutside(WidgetTester tester) =>
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        ScreenPrivacy.channel.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('openedOutside'),
        ),
        (_) {},
      );

  void expectOpen(WidgetTester tester, TestStore store) {
    expect(store.security.locked, isFalse);
    expect(store.security.prompts, 0);
    expect(find.text('Inside app').hitTestable(), findsOneWidget);
    expect(find.text('Unlock Ridge'), findsNothing);
    expect(find.byType(Icon), findsNothing, reason: 'nothing covers the page');
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('A screenshot or the notification shade changes nothing', (
    tester,
  ) async {
    final store = await openGate(tester);
    go(tester, covered);
    await tester.pump();
    expectOpen(tester, store);

    // Reading a long notification is not leaving either.
    time = time.add(const Duration(minutes: 30));
    go(tester, back);
    await tester.pump(const Duration(seconds: 1));
    expectOpen(tester, store);
    await close(tester);
  });

  testWidgets('Ten minutes in a file picker does not lock', (tester) async {
    final store = await openGate(tester);
    await openedOutside(tester);
    go(tester, away);
    await tester.pump();
    time = time.add(const Duration(minutes: 10));
    go(tester, home);
    await tester.pump(const Duration(seconds: 1));
    expectOpen(tester, store);
    await close(tester);
  });

  testWidgets('An app chosen slowly from the share sheet does not lock', (
    tester,
  ) async {
    final store = await openGate(tester);
    await openedOutside(tester);
    go(tester, covered);
    time = time.add(const Duration(seconds: 40));
    go(tester, [AppLifecycleState.hidden, AppLifecycleState.paused]);
    time = time.add(const Duration(minutes: 10));
    go(tester, home);
    await tester.pump(const Duration(seconds: 1));
    expectOpen(tester, store);

    // The next time Ridge is left, it counts again.
    go(tester, away);
    time = time.add(const Duration(minutes: 6));
    go(tester, home);
    await tester.pump();
    expect(store.security.locked, isTrue);
    await close(tester);
  });

  testWidgets('A link left open for hours does lock', (tester) async {
    final store = await openGate(tester);
    await openedOutside(tester);
    go(tester, away);
    time = time.add(const Duration(minutes: 30));
    go(tester, home);
    await tester.pump(const Duration(seconds: 1));
    expectOpen(tester, store);

    await openedOutside(tester);
    go(tester, away);
    time = time.add(const Duration(minutes: 30, seconds: 1));
    go(tester, home);
    await tester.pump();
    expect(store.security.locked, isTrue);
    await close(tester);
  });

  testWidgets('A link that could not open does not excuse an absence', (
    tester,
  ) async {
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    var asked = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, (
      call,
    ) async {
      asked++;
      return false;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        launcher,
        null,
      ),
    );
    final store = await openGate(
      tester,
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () => openLink(context, 'https://www.example.com'),
          child: const Text('Inside app'),
        ),
      ),
    );
    await tester.tap(find.text('Inside app'));
    await tester.pump();
    expect(asked, greaterThan(0));

    // Straight afterwards, well within the time a real trip needs to start.
    go(tester, away);
    time = time.add(const Duration(minutes: 6));
    go(tester, home);
    await tester.pump();
    expect(store.security.locked, isTrue);
    await tester.pump(const Duration(seconds: 6));
    await close(tester);
  });

  testWidgets('A picker that never opened does not excuse a later absence', (
    tester,
  ) async {
    final store = await openGate(tester);
    await openedOutside(tester);
    time = time.add(const Duration(minutes: 1));
    go(tester, away);
    time = time.add(const Duration(minutes: 6));
    go(tester, home);
    await tester.pump();
    expect(store.security.locked, isTrue);
    await close(tester);
  });

  testWidgets('A short absence does not lock, a long one does', (tester) async {
    final store = await openGate(tester);
    go(tester, away);
    time = time.add(const Duration(minutes: 5));
    go(tester, home);
    await tester.pump(const Duration(seconds: 1));
    expectOpen(tester, store);

    go(tester, away);
    time = time.add(const Duration(minutes: 5, seconds: 1));
    go(tester, home);
    await tester.pump();
    expect(find.text('Unlock Ridge'), findsOneWidget);
    expect(find.text('Inside app').hitTestable(), findsNothing);
    await tester.pump(const Duration(milliseconds: 500));
    expect(store.security.prompts, 1);
    store.security.pending!.complete(true);
    await close(tester);
  });

  testWidgets('The unlock prompt does not lock again', (tester) async {
    final store = await openGate(tester);
    go(tester, away);
    time = time.add(const Duration(minutes: 6));
    go(tester, home);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(store.security.prompts, 1);

    // The prompt itself, first over Ridge and then in front of it for long.
    go(tester, away);
    time = time.add(const Duration(minutes: 6));
    store.security.pending!.complete(true);
    await tester.pump();
    go(tester, home);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(store.security.locked, isFalse);
    expect(store.security.prompts, 1);
    expect(find.text('Inside app').hitTestable(), findsOneWidget);

    // A later genuine absence still locks and asks again.
    go(tester, away);
    time = time.add(const Duration(minutes: 6));
    go(tester, home);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(store.security.locked, isTrue);
    expect(store.security.prompts, 2);
    store.security.pending!.complete(true);
    await close(tester);
  });

  testWidgets('Nothing moves while the phone looks for its owner', (
    tester,
  ) async {
    final store = await openGate(tester);
    go(tester, away);
    time = time.add(const Duration(minutes: 6));
    go(tester, home);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(store.security.busy, isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isFalse);
    store.security.pending!.complete(true);
    await close(tester);
  });

  testWidgets('Asks again after an absence when the question was turned down', (
    tester,
  ) async {
    final store = await openGate(tester);
    go(tester, away);
    time = time.add(const Duration(minutes: 6));
    go(tester, home);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    store.security.pending!.complete(false);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Unlock Ridge'), findsOneWidget);
    expect(store.security.prompts, 1);

    go(tester, away);
    time = time.add(const Duration(minutes: 6));
    go(tester, home);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(store.security.prompts, 2);
    store.security.pending!.complete(true);
    await close(tester);
  });

  testWidgets('Without the lock, no absence covers or locks Ridge', (
    tester,
  ) async {
    final store = await openGate(tester, enabled: false);
    for (final trip in [covered, away]) {
      go(tester, trip);
      time = time.add(const Duration(hours: 2));
      go(tester, trip == covered ? back : home);
      await tester.pump(const Duration(seconds: 1));
      expectOpen(tester, store);
    }
    await close(tester);
  });

  test('A clock that was set back counts as a long absence', () async {
    SharedPreferences.setMockInitialValues({'biometricUnlock': true});
    final security = DeviceSecurity(
      await SharedPreferences.getInstance(),
      now: () => time,
    )..locked = false;
    away.forEach(security.follow);
    time = time.subtract(const Duration(hours: 1));
    home.forEach(security.follow);
    expect(security.locked, isTrue);
  });
}
