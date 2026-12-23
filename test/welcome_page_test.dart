import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/features/student/student_login_page.dart';
import 'package:ridge/features/welcome/welcome_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/campus_sky.dart';
import 'package:ridge/ui/landscape/ridge_word.dart';
import 'package:ridge/ui/landscape/welcome_scene.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gallery/gallery.dart';

class _Clock extends CampusClock {
  @override
  DateTime get value => DateTime.utc(2026, 10, 21, 7, 10);
}

void main() {
  // Flutter's test font is far wider than the app's own.
  setUpAll(loadGalleryFonts);

  late CampusStore store;
  late List<Completer<SignInResult>> visits;
  late int finished;

  /// Without [settled] the page is on its first frame.
  Future<void> open(WidgetTester tester, {bool settled = true}) async {
    SharedPreferences.setMockInitialValues({});
    store = CampusStore(
      await SharedPreferences.getInstance(),
      client: MockClient((_) async => http.Response('', 503)),
    );
    visits = [];
    finished = 0;
    final clock = _Clock();
    addTearDown(clock.dispose);
    await tester.pumpWidget(
      ClockScope(
        clock: clock,
        child: MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: WelcomePage(
            store: store,
            onFinish: () => finished++,
            openSignIn: (_, _) {
              visits.add(Completer());
              return visits.last.future;
            },
          ),
        ),
      ),
    );
    if (settled) await tester.pump(const Duration(seconds: 5));
  }

  double opening(WidgetTester tester) =>
      tester.widget<WelcomeScene>(find.byType(WelcomeScene)).opening.value;

  void turnOffMotion(WidgetTester tester) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }

  setUp(() => WelcomePage.opened = false);

  Future<void> signIn(WidgetTester tester, SignInResult result) async {
    await tester.tap(find.text('Sign in with UCT'));
    await tester.pump();
    visits.last.complete(result);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  final failed = find.textContaining('UCT’s sign-in page didn’t load');

  testWidgets('Looking around needs no account', (tester) async {
    await open(tester);
    await tester.ensureVisible(find.text('Look around without signing in'));
    await tester.tap(find.text('Look around without signing in'));
    await tester.pump();
    expect(finished, 1);
    expect(visits, isEmpty);
    expect(store.preferences.getBool('ridgeWelcomed'), isTrue);
  });

  for (final (size, insets) in const [
    (Size(320, 568), EdgeInsets.only(top: 20)),
    (Size(360, 640), EdgeInsets.only(top: 24, bottom: 48)),
    (Size(360, 712), EdgeInsets.only(top: 24, bottom: 48)),
    (Size(375, 667), EdgeInsets.only(top: 20)),
    (Size(360, 760), EdgeInsets.only(top: 32, bottom: 24)),
  ]) {
    testWidgets('Both buttons fit on a phone of $size', (tester) async {
      final covered = FakeViewPadding(top: insets.top, bottom: insets.bottom);
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1
        ..padding = covered
        ..viewPadding = covered;
      addTearDown(tester.view.reset);
      await open(tester);
      for (final label in [
        'Sign in with UCT',
        'Look around without signing in',
      ]) {
        // The quiet one has no edge, so its words count.
        expect(
          tester.getRect(find.text(label)).bottom,
          lessThanOrEqualTo(size.height - insets.bottom - 12),
        );
      }
    });
  }

  testWidgets('Signing in opens the app', (tester) async {
    await open(tester);
    await signIn(tester, SignInResult.signedIn);
    expect(finished, 1);
    expect(store.preferences.getBool('ridgeWelcomed'), isTrue);
  });

  testWidgets('A cancelled sign-in comes back to both ways, without a word', (
    tester,
  ) async {
    await open(tester);
    await signIn(tester, SignInResult.closed);
    expect(finished, 0);
    expect(failed, findsNothing);
    expect(find.text('Sign in with UCT'), findsOneWidget);
    expect(find.text('Look around without signing in'), findsOneWidget);
    // Next time Ridge starts, the choice is still open.
    expect(store.preferences.getBool('ridgeWelcomed'), isNot(true));
  });

  testWidgets('Offline, it says so and both ways stay open', (tester) async {
    await open(tester);
    await signIn(tester, SignInResult.unreachable);
    expect(failed, findsOneWidget);
    expect(finished, 0);

    // The next try starts clean.
    await signIn(tester, SignInResult.closed);
    expect(failed, findsNothing);

    await signIn(tester, SignInResult.unreachable);
    await tester.ensureVisible(find.text('Look around without signing in'));
    await tester.tap(find.text('Look around without signing in'));
    await tester.pump();
    expect(finished, 1);
  });

  testWidgets('A second tap does not open a second sign-in', (tester) async {
    await open(tester);
    await tester.tap(find.text('Sign in with UCT'));
    await tester.tap(find.text('Sign in with UCT'));
    await tester.pump();
    expect(visits, hasLength(1));
  });

  group('The opening', () {
    testWidgets('takes less than two seconds and then rests', (tester) async {
      await open(tester, settled: false);
      expect(opening(tester), 0);
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(seconds: 2));
      expect(opening(tester), 1);
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('has the buttons from the first frame', (tester) async {
      await open(tester, settled: false);
      await tester.tap(find.text('Sign in with UCT'));
      expect(visits, hasLength(1));
    });

    testWidgets('ends at a tap', (tester) async {
      await open(tester, settled: false);
      await tester.pump(const Duration(milliseconds: 200));
      expect(opening(tester), lessThan(.5));
      await tester.tapAt(const Offset(200, 60));
      expect(opening(tester), 1);
    });

    testWidgets('comes once in a session', (tester) async {
      await open(tester);
      await tester.pumpWidget(const SizedBox());
      await open(tester, settled: false);
      expect(opening(tester), 1);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('is left out without motion', (tester) async {
      turnOffMotion(tester);
      await open(tester, settled: false);
      expect(opening(tester), 1);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('repaints nothing but the line of the ridge', (tester) async {
      final painted = <String, int>{};
      debugOnProfilePaint = (object) {
        if (object is RenderCustomPaint && object.painter != null) {
          final name = '${object.painter.runtimeType}';
          painted[name] = (painted[name] ?? 0) + 1;
        }
      };
      try {
        await open(tester, settled: false);
        expect(painted['_Layer'], 8);
        painted.clear();
        for (var frame = 0; frame < 125; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(opening(tester), 1);
        expect(painted.keys, ['_RidgeDrawn']);
      } finally {
        debugOnProfilePaint = null;
      }
    });
  });

  testWidgets('A screen reader hears the name, the line and the two ways', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(tester, settled: false);
    final heard = [
      for (final node in tester.semantics.simulatedAccessibilityTraversal())
        node.label,
    ];
    expect(heard, [
      'Ridge',
      'What’s next, what’s due,\nand when the Jammie leaves.',
      'Sign in with UCT',
      'Look around without signing in',
    ]);
    handle.dispose();
  });

  group('The name', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
    }

    for (final look in Brightness.values) {
      test('is easy to read at every minute of the year (${look.name})', () {
        for (var month = 1; month <= 12; month++) {
          for (var minute = 0; minute < 1440; minute++) {
            final at = DateTime.utc(2026, month, 21, 0, minute);
            final sky = CampusSky.at(at).forAppearance(look);
            final ink = RidgeWord.ink(sky);
            // The letters stand between half way up the sky and the ridge.
            for (final down in const [.45, .7, 1.0]) {
              expect(
                contrast(ink, Color.lerp(sky.top, sky.mid, down)!),
                greaterThanOrEqualTo(4.5),
                reason: '$at, $down',
              );
            }
          }
        }
      });
    }

    test('has a dot in every night, also at new moon', () {
      for (var day = 0; day < 30; day++) {
        final hour = WelcomeHour(
          DateTime.utc(2026, 11, 1 + day, 23),
          Brightness.dark,
          Colors.black,
        );
        expect(hour.moon, isNotNull);
        expect(
          contrast(moonShade(hour.sky), hour.sky.mid),
          greaterThanOrEqualTo(3),
        );
      }
    });

    test('and the mountain have the light from the dot of the i', () {
      for (var minute = 0; minute < 1440; minute += 20) {
        final hour = WelcomeHour(
          DateTime.utc(2026, 10, 21, 0, minute),
          Brightness.light,
          Colors.white,
        );
        // Devil's Peak stands left of it, and the table right of it.
        expect(hour.look(left: false).light.rim, greaterThanOrEqualTo(0));
        expect(hour.look(left: true).light.rim, lessThanOrEqualTo(0));
      }
    });
  });
}
