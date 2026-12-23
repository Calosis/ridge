import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/device_security.dart';
import 'package:ridge/core/screen_privacy.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/features/profile/unlock_setting.dart';
import 'package:ridge/features/student/student_login_page.dart';
import 'package:ridge/features/welcome/biometric_gate.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gallery/gallery.dart' show loadGalleryFonts;
import 'gallery/mail_web_view_fake.dart';

/// A phone, with what it recognises and whether it has a screen lock.
class _Phone extends LocalAuthentication {
  List<BiometricType> types = [];
  bool secured = true;

  /// How the next questions end. Nothing leaves them open.
  Object? answer = true;
  int asked = 0;
  Completer<bool>? open;
  ({bool biometricOnly, bool sensitive, bool persists})? how;
  String? words;

  @override
  Future<List<BiometricType>> getAvailableBiometrics() async => types;

  @override
  Future<bool> isDeviceSupported() async => secured || types.isNotEmpty;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    Iterable<Object?> authMessages = const [],
    bool biometricOnly = false,
    bool sensitiveTransaction = true,
    bool persistAcrossBackgrounding = false,
  }) async {
    asked++;
    words = localizedReason;
    how = (
      biometricOnly: biometricOnly,
      sensitive: sensitiveTransaction,
      persists: persistAcrossBackgrounding,
    );
    if (!secured) refuse(LocalAuthExceptionCode.noCredentialsSet);
    return switch (answer) {
      final bool answer => answer,
      final LocalAuthExceptionCode code => refuse(code),
      final Object error => throw error,
      null => (open = Completer()).future,
    };
  }

  static Never refuse(LocalAuthExceptionCode code) =>
      throw LocalAuthException(code: code);
}

class _Store extends CampusStore {
  _Store(super.preferences, {required this.phone, required super.portal})
    : super(secondarySignOut: () async => _amathuba?.call());

  final _Phone phone;
  late final _security = DeviceSecurity(
    preferences,
    auth: phone,
    now: () => _time,
  );

  /// Instead of the student's own calendar.
  PersonalCalendar? waiting;

  @override
  PersonalCalendar get personal => waiting ?? super.personal;

  /// Something that keeps the student signed in, whatever is tried.
  bool stuck = false;

  @override
  DeviceSecurity get security => _security;

  @override
  Future<void> signOut() async {
    if (stuck) throw StateError('Nothing was signed out');
    await super.signOut();
  }
}

/// Entries from before the sign-in that nobody has decided about.
class _Waiting extends PersonalCalendar {
  _Waiting(super.preferences, super.portal);

  @override
  bool offersVisitorItems = true;

  void answer() => offersVisitorItems = false;
}

var _time = DateTime(2026, 9, 14, 8);

/// What goes wrong while Amathuba is disconnected.
void Function()? _amathuba;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late _Phone phone;
  late List<String> native;
  var settingsOpen = true;

  setUpAll(loadGalleryFonts);
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    phone = _Phone();
    native = [];
    settingsOpen = true;
    messenger.setMockMethodCallHandler(ScreenPrivacy.channel, (call) async {
      native.add(call.method);
      return switch (call.method) {
        'unlockWays' => ['fingerprint'],
        'setScreenLock' => settingsOpen,
        _ => null,
      };
    });
  });
  // Takes the alerts of the account away from Android when it signs out.
  const session = MethodChannel('ridge/session');
  setUp(() => messenger.setMockMethodCallHandler(session, (_) async => null));
  tearDown(() {
    messenger.setMockMethodCallHandler(ScreenPrivacy.channel, null);
    messenger.setMockMethodCallHandler(session, null);
  });

  Future<DeviceSecurity> security([
    Map<String, Object> saved = const {},
  ]) async {
    SharedPreferences.setMockInitialValues(saved);
    final security = DeviceSecurity(
      await SharedPreferences.getInstance(),
      auth: phone,
      now: () => _time,
    );
    addTearDown(security.dispose);
    return security;
  }

  const on = {'biometricUnlock': true, 'biometricAsked': true};

  group('What the phone has', () {
    for (final (name, platform, types, secured, way, available) in [
      (
        'Android with a finger',
        TargetPlatform.android,
        [BiometricType.weak, BiometricType.strong],
        true,
        UnlockWay.fingerprint,
        true,
      ),
      (
        'Android with a screen lock only, or a face that apps may not use',
        TargetPlatform.android,
        <BiometricType>[],
        true,
        UnlockWay.screenLock,
        true,
      ),
      (
        'Android without any lock',
        TargetPlatform.android,
        <BiometricType>[],
        false,
        UnlockWay.screenLock,
        false,
      ),
      (
        'iPhone with Face ID',
        TargetPlatform.iOS,
        [BiometricType.face],
        true,
        UnlockWay.faceId,
        true,
      ),
      (
        'iPhone where Face ID is not allowed for Ridge',
        TargetPlatform.iOS,
        <BiometricType>[],
        true,
        UnlockWay.passcode,
        true,
      ),
      (
        'iPhone without a passcode',
        TargetPlatform.iOS,
        <BiometricType>[],
        false,
        UnlockWay.passcode,
        false,
      ),
    ]) {
      test(name, () async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        phone
          ..types = types
          ..secured = secured;
        final lock = await security();
        expect(lock.available, isNull, reason: 'not asked yet');
        await lock.check();
        expect(lock.available, available);
        expect(lock.way, way);
      });
    }
  });

  test('The phone asks for a finger or a face, and for its own lock', () async {
    final lock = await security(on);
    expect(lock.locked, isTrue);
    expect(await lock.authenticate(), isTrue);
    expect(lock.locked, isFalse);
    expect(phone.how, (
      biometricOnly: false,
      sensitive: false,
      persists: false,
    ));
  });

  test('The phone says what it asks for', () async {
    expect(await (await security({})).enable(), isTrue);
    expect(phone.words, 'Lock Ridge');
    expect(await (await security(on)).authenticate(), isTrue);
    expect(phone.words, 'Unlock Ridge');
  });

  for (final (code, trouble) in [
    (LocalAuthExceptionCode.temporaryLockout, UnlockTrouble.tooManyTries),
    (LocalAuthExceptionCode.biometricLockout, UnlockTrouble.tooManyTries),
    (LocalAuthExceptionCode.userCanceled, null),
    (LocalAuthExceptionCode.userRequestedFallback, null),
    (LocalAuthExceptionCode.timeout, null),
    (LocalAuthExceptionCode.systemCanceled, null),
    (LocalAuthExceptionCode.authInProgress, UnlockTrouble.failed),
    (LocalAuthExceptionCode.uiUnavailable, UnlockTrouble.failed),
    (LocalAuthExceptionCode.noBiometricsEnrolled, UnlockTrouble.failed),
    (LocalAuthExceptionCode.deviceError, UnlockTrouble.failed),
    (LocalAuthExceptionCode.unknownError, UnlockTrouble.failed),
  ]) {
    test('Stays locked, and can be asked again: ${code.name}', () async {
      phone.answer = code;
      final lock = await security(on);
      expect(await lock.authenticate(), isFalse);
      expect(lock.locked, isTrue);
      expect(lock.trouble, trouble);
      expect(lock.lost, isFalse);
      expect(lock.busy, isFalse);

      phone.answer = true;
      expect(await lock.authenticate(), isTrue);
      expect(lock.locked, isFalse);
      expect(lock.trouble, isNull);
    });
  }

  test('A plugin that is missing or breaks never opens Ridge', () async {
    for (final answer in [
      false,
      MissingPluginException(),
      PlatformException(code: 'x'),
    ]) {
      phone.answer = answer;
      final lock = await security(on);
      expect(await lock.authenticate(), isFalse);
      expect(lock.locked, isTrue);
      expect(lock.trouble, UnlockTrouble.failed);
    }
  });

  test('A screen lock that was removed leaves only UCT, for good', () async {
    phone.secured = false;
    final lock = await security(on);
    expect(await lock.authenticate(), isFalse);
    expect(lock.locked, isTrue);
    expect(lock.lost, isTrue);

    // Whoever holds the phone sets a lock of their own, and starts Ridge again.
    phone.secured = true;
    expect(await lock.authenticate(), isFalse);
    final again = DeviceSecurity(lock.preferences, auth: phone);
    addTearDown(again.dispose);
    expect(await again.authenticate(), isFalse);
    expect(again.locked, isTrue);
    expect(phone.asked, 1);

    // After the way through UCT, Ridge offers its lock once more.
    await again.disable();
    expect(again.locked, isFalse);
    expect(again.lost, isFalse);
    expect(again.asked, isFalse);
  });

  test('A phone without a lock while Ridge is open loses nothing', () async {
    final lock = await security(on);
    await lock.authenticate();
    phone.secured = false;
    await lock.check();
    expect(lock.available, isFalse);
    expect(lock.lost, isFalse);

    // A new one before Ridge has to ask is fine.
    phone.secured = true;
    lock.lock();
    expect(await lock.authenticate(), isTrue);
  });

  test('Only who had the lock before is told about the wider rule', () async {
    final before = await security(on);
    expect(before.enabled, isTrue);
    expect(before.widened, isTrue);
    await before.understood();
    expect(before.widened, isFalse);

    final fresh = await security();
    expect(fresh.widened, isFalse);
    expect(await fresh.enable(), isTrue);
    expect(fresh.widened, isFalse);
  });

  // The door, where it hangs in the app: above the pages.
  Future<_Store> door(
    WidgetTester tester, {
    Map<String, Object> saved = on,
    StudentPortal? portal,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    FakeMailWebView.install();
    SharedPreferences.setMockInitialValues(saved);
    final store = _Store(
      await SharedPreferences.getInstance(),
      phone: phone,
      portal:
          portal ??
          (StudentPortal(
            client: MockClient((_) async => http.Response('', 503)),
            cookieReader: () async => '',
            cookieClearer: () async {},
          )..authenticated = true),
    );
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        navigatorKey: navigator,
        builder: (_, child) =>
            BiometricGate(store: store, navigator: navigator, child: child!),
        home: const Scaffold(body: Text('Inside app')),
      ),
    );
    await tester.pump();
    return store;
  }

  Future<void> asks(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  void go(WidgetTester tester, List<AppLifecycleState> states) =>
      states.forEach(tester.binding.handleAppLifecycleStateChanged);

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

  void expectShut(_Store store) {
    expect(store.security.locked, isTrue);
    expect(find.text('Inside app'), findsNothing);
  }

  Future<void> throughUct(WidgetTester tester, String button) async {
    await tester.tap(find.text(button));
    await tester.pump();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  testWidgets('The way back through UCT leads to its sign-in page', (
    tester,
  ) async {
    phone.answer = LocalAuthExceptionCode.userCanceled;
    final store = await door(tester);
    await asks(tester);
    expectShut(store);

    await throughUct(tester, 'Sign in with UCT instead');
    expect(tester.takeException(), isNull);
    expect(store.studentPortal.session, StudentSession.visitor);
    expect(store.security.enabled, isFalse);
    expect(find.byType(StudentLoginPage), findsOneWidget);
    await close(tester);
  });

  testWidgets('It works while the phone’s own question is lost somewhere', (
    tester,
  ) async {
    phone.answer = null;
    final store = await door(tester);
    await asks(tester);
    expect(store.security.busy, isTrue);

    await throughUct(tester, 'Sign in with UCT instead');
    expect(store.studentPortal.session, StudentSession.visitor);
    expect(find.byType(StudentLoginPage), findsOneWidget);
    phone.open!.complete(false);
    await close(tester);
  });

  testWidgets('A sign-out that fails does not open Ridge', (tester) async {
    phone.answer = LocalAuthExceptionCode.userCanceled;
    final store = await door(tester)
      ..stuck = true;
    await asks(tester);
    await throughUct(tester, 'Sign in with UCT instead');
    expectShut(store);
    expect(store.security.enabled, isTrue);
    expect(find.byType(StudentLoginPage), findsNothing);
    expect(find.text('Unlock Ridge'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Amathuba that stays connected keeps the lock on until the '
      'password was right', (tester) async {
    _amathuba = () => throw PlatformException(code: 'storage');
    addTearDown(() => _amathuba = null);
    phone.answer = LocalAuthExceptionCode.userCanceled;
    final store = await door(tester);
    await asks(tester);
    await throughUct(tester, 'Sign in with UCT instead');
    expect(store.studentPortal.session, StudentSession.visitor);
    expect(store.security.enabled, isTrue);
    expect(find.byType(StudentLoginPage), findsOneWidget);

    Navigator.of(tester.element(find.byType(StudentLoginPage))).pop(true);
    await tester.pumpAndSettle();
    expect(store.security.enabled, isFalse);
    await close(tester);
  });

  testWidgets('Cookies that stay behind lead nobody to the sign-in page', (
    tester,
  ) async {
    phone.answer = LocalAuthExceptionCode.userCanceled;
    final store = await door(
      tester,
      portal: StudentPortal(
        client: MockClient((_) async => http.Response('', 503)),
        cookieReader: () async => 'session=left',
        cookieClearer: () async => throw PlatformException(code: 'cookies'),
      )..authenticated = true,
    );
    await asks(tester);
    await throughUct(tester, 'Sign in with UCT instead');
    expect(store.studentPortal.cookiesLeft, isTrue);
    expect(store.security.enabled, isTrue);
    expect(find.byType(StudentLoginPage), findsNothing);

    // The old session would come back: the door is shut again.
    store.studentPortal.authenticated = true;
    store.studentPortal.notifyListeners();
    await tester.pump();
    expectShut(store);
    await close(tester);
  });

  testWidgets('A removed screen lock says so and leaves one button', (
    tester,
  ) async {
    phone.secured = false;
    final store = await door(tester);
    await asks(tester);
    expectShut(store);
    expect(find.textContaining('no screen lock any more'), findsOneWidget);
    expect(find.text('Unlock Ridge'), findsNothing);
    expect(find.text('Sign in with UCT instead'), findsNothing);

    // A new screen lock does not open it, and Ridge does not ask for it.
    phone.secured = true;
    go(tester, away);
    _time = _time.add(const Duration(hours: 1));
    go(tester, home);
    await tester.pump();
    await asks(tester);
    expectShut(store);
    expect(phone.asked, 1);

    await throughUct(tester, 'Sign in with UCT');
    expect(store.studentPortal.session, StudentSession.visitor);
    expect(store.security.enabled, isFalse);
    expect(find.byType(StudentLoginPage), findsOneWidget);
    await close(tester);
  });

  testWidgets('The reason shows in a low window too', (tester) async {
    phone.secured = false;
    await door(tester, size: const Size(390, 420));
    await asks(tester);
    expect(find.textContaining('no screen lock any more'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Too many tries are named, and Ridge stays shut', (tester) async {
    phone.answer = LocalAuthExceptionCode.temporaryLockout;
    final store = await door(tester);
    await asks(tester);
    expectShut(store);
    expect(find.text(UnlockTrouble.tooManyTries.words), findsOneWidget);

    phone.answer = true;
    await tester.tap(find.text('Unlock Ridge'));
    await tester.pumpAndSettle();
    expect(find.text('Inside app'), findsOneWidget);
    await close(tester);
  });

  testWidgets('A question the phone took back is asked again on return', (
    tester,
  ) async {
    phone.answer = null;
    final store = await door(tester);
    await asks(tester);
    expect(phone.asked, 1);

    go(tester, away);
    phone.open!.completeError(
      const LocalAuthException(code: LocalAuthExceptionCode.systemCanceled),
    );
    await tester.pump();
    await asks(tester);
    expect(phone.asked, 1, reason: 'nobody is looking');

    phone.answer = true;
    go(tester, home);
    await tester.pump();
    await asks(tester);
    expect(phone.asked, 2);
    await tester.pumpAndSettle();
    expect(store.security.locked, isFalse);
    await close(tester);
  });

  testWidgets('A question the student closed is not', (tester) async {
    phone.answer = null;
    final store = await door(tester);
    await asks(tester);

    // Up to Android 10 the PIN is asked on a page over Ridge.
    go(tester, away);
    phone.open!.completeError(
      const LocalAuthException(code: LocalAuthExceptionCode.userCanceled),
    );
    await tester.pump();
    go(tester, home);
    await tester.pump();
    await asks(tester);
    expect(phone.asked, 1);
    expectShut(store);
    expect(find.text('Unlock Ridge'), findsOneWidget);
    await close(tester);
  });

  /// The offer lets Home settle first.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  final offer = find.text('Lock Ridge?');

  testWidgets('The offer is there with a screen lock alone, not without', (
    tester,
  ) async {
    await door(tester, saved: const {});
    await settle(tester);
    expect(offer, findsOneWidget);
    expect(
      find.textContaining('ask for your phone’s PIN or pattern when you open'),
      findsOneWidget,
    );
    await close(tester);

    phone.secured = false;
    await door(tester, saved: const {});
    await settle(tester);
    expect(offer, findsNothing);
    expect(find.text('Inside app'), findsOneWidget);
    await close(tester);
  });

  testWidgets('The offer waits for every page and sheet that is open', (
    tester,
  ) async {
    final store = await door(tester, saved: const {});
    final pages = tester.state<NavigatorState>(find.byType(Navigator).first);
    pages.push(
      MaterialPageRoute<void>(builder: (_) => const Text('UCT’s sign-in')),
    );
    await settle(tester);
    await tester.pump(const Duration(minutes: 5));
    expect(offer, findsNothing);

    // Another one replaces it, and a sheet opens as soon as that has closed.
    pages.pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const Text('Microsoft')),
    );
    await settle(tester);
    expect(offer, findsNothing);
    pages.pop();
    await tester.pump(const Duration(milliseconds: 500));
    showRidgeSheet<void>(
      pages.context,
      title: 'Another sheet',
      builder: (_) => const Text('Something first'),
    );
    await settle(tester);
    expect(find.text('Something first'), findsOneWidget);
    expect(offer, findsNothing);

    pages.pop();
    await settle(tester);
    expect(offer, findsOneWidget);
    expect(store.security.asked, isFalse, reason: 'nobody has answered');
    await close(tester);
  });

  testWidgets('The offer never comes before the welcome page is over', (
    tester,
  ) async {
    final portal = StudentPortal(
      client: MockClient((_) async => http.Response('', 503)),
      cookieReader: () async => '',
      cookieClearer: () async {},
    );
    final store = await door(tester, saved: const {}, portal: portal);
    portal
      ..authenticated = true
      ..notifyListeners();
    await settle(tester);
    expect(offer, findsNothing);
    await store.completeWelcome();
    await settle(tester);
    expect(offer, findsOneWidget);
    await close(tester);
  });

  testWidgets('What was added before the sign-in is asked about first', (
    tester,
  ) async {
    final portal = StudentPortal(
      client: MockClient((_) async => http.Response('', 503)),
      cookieReader: () async => '',
      cookieClearer: () async {},
    );
    final store = await door(
      tester,
      saved: const {'ridgeWelcomed': true},
      portal: portal,
    );
    final own = store.waiting = _Waiting(store.preferences, portal);
    portal
      ..authenticated = true
      ..notifyListeners();
    await settle(tester);
    expect(offer, findsNothing);
    own.answer();
    portal.notifyListeners();
    await settle(tester);
    expect(offer, findsOneWidget);
    await close(tester);
  });

  for (final (way, leave) in <(String, Future<void> Function(WidgetTester))>[
    ('Back', (tester) async => tester.binding.handlePopRoute()),
    ('A tap beside it', (tester) => tester.tapAt(const Offset(200, 40))),
    (
      'A swipe down',
      (tester) => tester.fling(offer, const Offset(0, 500), 2000),
    ),
  ]) {
    testWidgets('$way is a no, said once and kept', (tester) async {
      final store = await door(tester, saved: const {});
      await settle(tester);
      await leave(tester);
      await tester.pumpAndSettle();
      expect(offer, findsNothing);
      expect(store.security.asked, isTrue);
      expect(store.security.enabled, isFalse);
      expect(phone.asked, 0);
      expect(find.text('Inside app'), findsOneWidget);
      expect(
        find.text('You can lock Ridge in You, under Security.'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 10));

      go(tester, away);
      _time = _time.add(const Duration(days: 1));
      go(tester, home);
      await settle(tester);
      expect(offer, findsNothing);
      await close(tester);
      await door(tester, saved: const {'biometricAsked': true});
      await settle(tester);
      expect(offer, findsNothing, reason: 'nor at the next start');
      await close(tester);
    });
  }

  testWidgets('“No thanks” is kept without another word', (tester) async {
    final store = await door(tester, saved: const {});
    await settle(tester);
    await tester.tap(find.text('No thanks'));
    await tester.pumpAndSettle();
    expect(store.security.asked, isTrue);
    expect(store.security.enabled, isFalse);
    expect(find.byType(SnackBar), findsNothing);
    await close(tester);
  });

  testWidgets('A tapped notification closes the offer without an answer', (
    tester,
  ) async {
    final store = await door(tester, saved: const {});
    await settle(tester);
    // What the shell does with every link from outside.
    final pages = tester.state<NavigatorState>(find.byType(Navigator).first)
      ..popUntil((route) => route.isFirst)
      ..push(MaterialPageRoute<void>(builder: (_) => const Text('Your exam')));
    await settle(tester);
    expect(find.text('Your exam'), findsOneWidget);
    expect(offer, findsNothing);
    expect(store.security.asked, isFalse);
    pages.pop();
    await settle(tester);
    expect(offer, findsOneWidget);
    await close(tester);
  });

  testWidgets('Signing out takes the offer along, and is no answer', (
    tester,
  ) async {
    final store = await door(tester, saved: const {});
    await settle(tester);
    store.studentPortal
      ..authenticated = false
      ..notifyListeners();
    await tester.pumpAndSettle();
    expect(offer, findsNothing);
    expect(store.security.asked, isFalse);
    expect(find.text('Inside app'), findsOneWidget);
    await close(tester);
  });

  testWidgets('A phone that does not recognise its owner locks nothing', (
    tester,
  ) async {
    phone.answer = LocalAuthExceptionCode.userCanceled;
    final store = await door(tester, saved: const {});
    await settle(tester);
    await tester.tap(find.text('Lock Ridge'));
    await tester.pumpAndSettle();
    expect(offer, findsOneWidget, reason: 'the question is still there');
    expect(store.security.enabled, isFalse);

    phone.answer = LocalAuthExceptionCode.temporaryLockout;
    await tester.tap(find.text('Lock Ridge'));
    await tester.pumpAndSettle();
    expect(find.text(UnlockTrouble.tooManyTries.words), findsOneWidget);
    expect(store.security.enabled, isFalse);
    expect(store.security.asked, isFalse);

    phone.answer = true;
    await tester.tap(find.text('Lock Ridge'));
    await tester.pumpAndSettle();
    expect(offer, findsNothing);
    expect(store.security.enabled, isTrue);
    expect(store.security.locked, isFalse, reason: 'just recognised');
    await close(tester);
  });

  testWidgets('A screen reader hears the question, then the answers', (
    tester,
  ) async {
    await door(tester, saved: const {});
    await settle(tester);
    final heard = [
      for (final node in tester.semantics.simulatedAccessibilityTraversal())
        node.label,
    ];
    expect(
      heard.where((label) => label.isNotEmpty && label != 'Scrim').toList(),
      [
        'Lock Ridge?',
        startsWith('Ridge will ask for your phone’s PIN or pattern'),
        'Lock Ridge',
        'No thanks',
        'You can change this in You, under Security.',
      ],
    );
    await close(tester);
  });

  group('The switch in You', () {
    Future<DeviceSecurity> setting(
      WidgetTester tester, [
      Map<String, Object> saved = const {},
    ]) async {
      final lock = await security(saved);
      await lock.check();
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: Scaffold(
            body: SingleChildScrollView(child: UnlockSetting(security: lock)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return lock;
    }

    testWidgets('says who can open Ridge, at any text size', (tester) async {
      phone.types = [BiometricType.strong];
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await setting(tester);
      final line = find.textContaining(
        'Anyone who knows your phone’s PIN or pattern can open Ridge.',
      );
      expect(line, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: line, matching: find.byType(RichText)),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
    });

    testWidgets('tells a student who had the lock once', (tester) async {
      phone.types = [BiometricType.strong];
      final lock = await setting(tester, on);
      expect(find.textContaining('New: when your fingerprint'), findsOneWidget);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      await tester.tap(find.byTooltip('Close message'));
      await tester.pumpAndSettle();
      expect(find.textContaining('New:'), findsNothing);
      expect(lock.enabled, isTrue);
      expect(lock.widened, isFalse);
    });

    testWidgets('asks for a screen lock first and leads to it', (tester) async {
      phone.secured = false;
      await setting(tester);
      expect(find.byType(Switch), findsNothing);
      expect(
        find.text('To lock Ridge, your phone needs a screen lock first.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Open phone settings'));
      await tester.pumpAndSettle();
      expect(native, contains('setScreenLock'));
      expect(find.byType(SnackBar), findsNothing);

      settingsOpen = false;
      await tester.tap(find.text('Open phone settings'));
      await tester.pumpAndSettle();
      expect(find.textContaining('to set a screen lock'), findsOneWidget);
    });

    testWidgets('has no button on an iPhone, which has no address for it', (
      tester,
    ) async {
      phone.secured = false;
      await setting(tester);
      expect(find.textContaining('first set a passcode'), findsOneWidget);
      expect(find.text('Open phone settings'), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('stays, and warns, when the screen lock is gone', (
      tester,
    ) async {
      phone.secured = false;
      final lock = await setting(tester, on);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      expect(find.textContaining('no screen lock any more'), findsOneWidget);
      expect(find.textContaining('New:'), findsNothing);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(lock.enabled, isFalse);
    });

    testWidgets('says why it could not be turned on', (tester) async {
      phone.answer = LocalAuthExceptionCode.temporaryLockout;
      final lock = await setting(tester);
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(lock.enabled, isFalse);
      expect(find.textContaining('Not turned on.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
    });
  });
}
