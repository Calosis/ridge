import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/core/device_security.dart';
import 'package:ridge/features/profile/unlock_setting.dart';
import 'package:ridge/features/student/student_login_page.dart';
import 'package:ridge/features/welcome/biometric_gate.dart';
import 'package:ridge/features/welcome/welcome_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gallery.dart';

class _Clock extends CampusClock {
  _Clock([this._at]);

  final DateTime? _at;

  @override
  DateTime get value => _at ?? DateTime.utc(2026, 10, 21, 7, 10);
}

class _Portal extends StudentPortal {
  _Portal()
    : super(
        client: MockClient((_) async => http.Response('', 503)),
        cookieReader: () async => '',
      ) {
    authenticated = true;
    displayName = 'Naledi Mokoena';
  }
}

class _Security extends DeviceSecurity {
  _Security(super.preferences);

  @override
  bool get available => true;

  @override
  Future<void> check() async {}

  @override
  Future<bool> authenticate({String reason = ''}) async => false;
}

/// A phone whose screen lock is gone.
class _Unsecured extends _Security {
  _Unsecured(super.preferences, {this.on = true});

  final bool on;

  @override
  bool get available => false;

  @override
  bool get enabled => on;
}

class _Store extends CampusStore {
  _Store(super.preferences)
    : super(
        client: MockClient((_) async => http.Response('', 503)),
        portal: _Portal(),
      );

  late final _security = _Security(preferences);

  @override
  DeviceSecurity get security => _security;
}

late SharedPreferences _preferences;

Widget _at(Widget child, [DateTime? date]) {
  final clock = _Clock(date);
  addTearDown(clock.dispose);
  return ClockScope(clock: clock, child: child);
}

Widget _welcome({SignInResult result = SignInResult.closed, DateTime? date}) =>
    _at(
      WelcomePage(
        store: _Store(_preferences),
        onFinish: () {},
        openSignIn: (_, _) async => result,
      ),
      date,
    );

Widget _page(String title, List<Widget> children) =>
    RidgePage(title: title, maxWidth: RidgeSpace.maxWide, children: children);

const _some = [
  RidgeBenefit(
    PhosphorIconsDuotone.certificate,
    'New ones as UCT releases them',
    RidgeHue.disa,
  ),
  RidgeBenefit(
    PhosphorIconsDuotone.chartBar,
    'Your average, worked out for you',
    RidgeHue.atlantic,
  ),
  RidgeBenefit(
    PhosphorIconsDuotone.hourglassMedium,
    'Which ones are still to come',
    RidgeHue.erica,
  ),
];

Widget _results({bool ended = false}) => _page('Course results', [
  RidgeSignIn(
    title: 'Your results from every year',
    message: ended ? 'Sign in again to see your course results.' : null,
    scene: DeskScene.results,
    gives: _some,
    ended: ended,
    onSignIn: () {},
  ),
]);

/// UCT's page is a web view, which a test cannot draw. A sheet of its white
/// stands in for it.
Widget _login({VoidCallback? onRestart}) => SignInFrame(
  host: onRestart == null ? 'login.microsoftonline.com' : 'uct.ombiel.co.uk',
  progress: 100,
  onReload: () {},
  onRestart: onRestart,
  child: const ColoredBox(color: Colors.white, child: SizedBox.expand()),
);

/// Every form under each other, as no real page would have them.
Widget _forms() => _page('Sign-in', [
  RidgeSignIn.section(
    title: 'See your next class here',
    message: 'With your exams, notices and mail.',
    onSignIn: () {},
  ),
  const SizedBox(height: RidgeSpace.xl),
  RidgeSignIn.section(
    title: 'When are your books due?',
    message: 'Sign in again to see your loans.',
    ended: true,
    onSignIn: () {},
  ),
  const SizedBox(height: RidgeSpace.xl),
  RidgeOfflineNote(savedAt: DateTime.utc(2026, 10, 21, 4, 12), onRetry: () {}),
  const SizedBox(height: RidgeSpace.m),
  RidgeOfflineNote(waiting: 'Your results', onRetry: () {}),
  const SizedBox(height: RidgeSpace.xl),
  RidgeSignIn(
    title: 'Keep up with your courses',
    scene: DeskScene.courses,
    gives: _some,
    account: RidgeAccount.amathuba,
    signedIn: true,
    onSignIn: () {},
  ),
  const SizedBox(height: RidgeSpace.xl),
  RidgeSignIn(
    title: 'One more step for your mail',
    message: 'Allow Ridge to open your UCT mailbox.',
    scene: DeskScene.mail,
    gives: _some,
    account: RidgeAccount.outlook,
    signedIn: true,
    onSignIn: () {},
  ),
]);

void main() {
  setUpAll(loadGalleryFonts);
  setUp(() async {
    SharedPreferences.setMockInitialValues({'ridgeWelcomed': true});
    _preferences = await SharedPreferences.getInstance();
  });

  galleryTest('Sign-in forms', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      _at(_forms()),
      brightness: brightness,
      size: const Size(412, 1840),
    );
    await shoot(tester, 'forms-$look');
  });

  galleryDeviceTest('signin', _results);
  galleryDeviceTest('signin-ended', () => _results(ended: true));

  galleryDeviceTest(
    'welcome',
    _welcome,
    visit: (tester, device) async {
      final view = tester.view.physicalSize / tester.view.devicePixelRatio;
      final signIn = tester.getRect(find.text('Sign in with UCT'));
      expect(signIn.bottom, lessThan(view.height));
      // Both ways are there from the start, on every one of them.
      final visit = tester.getRect(find.text('Look around without signing in'));
      expect(visit.bottom, lessThan(view.height - 8));
    },
  );
  for (final (name, date) in [
    ('dawn', DateTime.utc(2026, 10, 21, 6, 2)),
    ('morning', DateTime.utc(2026, 10, 21, 10, 20)),
    ('sunset', DateTime.utc(2026, 10, 21, 18, 40)),
    ('dusk', DateTime.utc(2026, 10, 21, 19, 5)),
    ('late', DateTime.utc(2026, 10, 21, 22)),
    ('new-moon', DateTime.utc(2026, 11, 9, 22)),
  ]) {
    galleryTest('Welcome at $name', (tester, brightness, look) async {
      WelcomePage.opened = true;
      await pumpGallery(
        tester,
        _welcome(date: date),
        brightness: brightness,
        size: const Size(384, 832),
      );
      await shoot(tester, 'welcome-at-$name-$look');
    });
  }
  galleryTest('The opening of the welcome page', (
    tester,
    brightness,
    look,
  ) async {
    // The first frame, without the wait for the end.
    WelcomePage.opened = true;
    await pumpGallery(
      tester,
      const SizedBox(),
      brightness: brightness,
      size: const Size(384, 832),
    );
    WelcomePage.opened = false;
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ridgeTheme(brightness),
        home: _welcome(date: DateTime.utc(2026, 10, 21, 10, 20)),
      ),
    );
    for (final (i, wait) in const [380, 420, 420, 380].indexed) {
      await tester.pump(Duration(milliseconds: wait));
      await shoot(tester, 'welcome-opening-${i + 1}-$look');
    }
    await tester.pumpAndSettle();
  });
  galleryDeviceTest(
    'welcome-offline',
    () => _welcome(result: SignInResult.unreachable),
    visit: (tester, device) async {
      await tester.tap(find.text('Sign in with UCT'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('UCT’s sign-in page didn’t load'),
        findsOneWidget,
      );
    },
  );
  galleryDeviceTest(
    'login',
    _login,
    // The usernames come once the page waits for somebody to type.
    visit: (tester, device) async {
      await tester.pump(SignInHelp.patience);
      // On its side or in half a screen, UCT's form needs the whole height.
      expect(
        find.textContaining('@myuct.ac.za'),
        tester.view.physicalSize.height / tester.view.devicePixelRatio < 450
            ? findsNothing
            : findsOneWidget,
      );
    },
  );
  galleryDeviceTest('login-stalled', () => _login(onRestart: () {}));
  galleryDeviceTest('gate-locked', () {
    // Written to memory at once; the future only confirms it.
    _preferences.setBool('biometricUnlock', true);
    final store = _Store(_preferences);
    store.security.locked = true;
    return _at(BiometricGate(store: store, child: const SizedBox()));
  });
  for (final (name, saved, trouble) in [
    ('gate-lost', {'unlockLostScreenLock': true}, null),
    ('gate-tries', <String, bool>{}, UnlockTrouble.tooManyTries),
  ]) {
    galleryDeviceTest(name, () {
      _preferences.setBool('biometricUnlock', true);
      saved.forEach(_preferences.setBool);
      final store = _Store(_preferences);
      store.security
        ..locked = true
        ..trouble = trouble;
      return _at(BiometricGate(store: store, child: const SizedBox()));
    });
  }
  galleryDeviceTest('unlock-setting', () {
    _preferences.setBool('biometricUnlock', true);
    return _page('Security', [
      UnlockSetting(security: _Security(_preferences)),
      const SizedBox(height: RidgeSpace.xl),
      UnlockSetting(security: _Unsecured(_preferences)),
      const SizedBox(height: RidgeSpace.xl),
      UnlockSetting(security: _Unsecured(_preferences, on: false)),
    ]);
  });
  for (final (name, way) in [
    ('gate-offer', UnlockWay.either),
    ('gate-offer-pin', UnlockWay.screenLock),
    ('gate-offer-finger', UnlockWay.fingerprint),
    ('gate-offer-face', UnlockWay.faceId),
  ]) {
    galleryDeviceTest(
      name,
      () {
        final store = _Store(_preferences);
        store.security.way = way;
        return _at(BiometricGate(store: store, child: _page('Home', const [])));
      },
      visit: (tester, device) async {
        // It lets the page under it settle first.
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        final view = tester.view.physicalSize / tester.view.devicePixelRatio;
        final no = tester.getRect(find.text('No thanks'));
        expect(
          no.bottom,
          lessThan(view.height),
          reason: 'both answers in sight',
        );
        expect(find.text('Lock Ridge?').hitTestable(), findsOneWidget);
      },
    );
  }
}
