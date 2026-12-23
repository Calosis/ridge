import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/desk_scene.dart';
import 'package:ridge/ui/ridge_components.dart';

import 'gallery/gallery.dart' show loadGalleryFonts;

void main() {
  setUpAll(loadGalleryFonts);

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(384, 832),
    double text = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(brightness),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: child,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  const gives = [
    RidgeBenefit(PhosphorIconsDuotone.bell, 'The first thing', RidgeHue.disa),
    RidgeBenefit(PhosphorIconsDuotone.clock, 'The second one', RidgeHue.kelp),
    RidgeBenefit(PhosphorIconsDuotone.chats, 'And a third', RidgeHue.erica),
    RidgeBenefit(PhosphorIconsDuotone.copy, 'And the last', RidgeHue.fynbos),
  ];

  RidgeSignIn courses({bool signedIn = false, VoidCallback? onSignIn}) =>
      RidgeSignIn(
        title: 'Keep up with your courses',
        account: RidgeAccount.amathuba,
        scene: DeskScene.courses,
        gives: gives,
        signedIn: signedIn,
        onSignIn: onSignIn ?? () {},
      );

  group('Usernames', () {
    // They stand on UCT's page, where somebody types. Nowhere else in Ridge.
    test('stand only in the frame around UCT’s own page', () {
      final typed = RegExp(r'''['"](?:student|staff)number['"@]''');
      final wrong = <String>[], frames = <String>[];
      for (final file
          in Directory('lib')
              .listSync(recursive: true)
              .whereType<File>()
              .where((file) => file.path.endsWith('.dart'))) {
        final name = file.path.split('/').last;
        if (name == 'sign_in_help.dart') continue;
        final code = [
          for (final line in file.readAsLinesSync())
            if (!line.trimLeft().startsWith('//')) line,
        ].join('\n');
        if (typed.hasMatch(code)) wrong.add(file.path);
        if (code.contains('SignInHelp(')) frames.add(name);
      }
      expect(wrong, isEmpty);
      expect(frames..sort(), [
        'amathuba_sign_in.dart',
        'outlook_web_page.dart',
        'student_login_page.dart',
      ]);
    });

    Widget frame(String? host, [RidgeAccount account = RidgeAccount.uct]) =>
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: SignInHelp(
            account: account,
            host: host,
            builder: (_, help) => Material(child: help ?? const Text('quiet')),
          ),
        );
    const asks = 'login.microsoftonline.com';

    testWidgets('wait until the page really asks', (tester) async {
      await tester.pumpWidget(frame(null));
      expect(find.text('quiet'), findsOneWidget);
      // With an earlier sign-in the page goes by on its own.
      await tester.pumpWidget(frame(asks));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpWidget(frame(null));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('quiet'), findsOneWidget);
      await tester.pumpWidget(frame('uct.ombiel.co.uk'));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('quiet'), findsOneWidget);

      await tester.pumpWidget(frame(asks));
      await tester.pump(SignInHelp.patience);
      expect(find.textContaining('@myuct.ac.za'), findsOneWidget);
      expect(find.textContaining('@wf.uct.ac.za'), findsOneWidget);
      // On the way to the page for the password, and there.
      await tester.pumpWidget(frame(null));
      expect(find.textContaining('@myuct.ac.za'), findsOneWidget);
      await tester.pumpWidget(frame('adfs.uct.ac.za'));
      expect(find.textContaining('@myuct.ac.za'), findsOneWidget);
      await tester.pumpWidget(frame('uct.ombiel.co.uk'));
      expect(find.text('quiet'), findsOneWidget);
    });

    testWidgets('are Amathuba’s own on the way to Amathuba', (tester) async {
      await tester.pumpWidget(frame(asks, RidgeAccount.amathuba));
      await tester.pump(SignInHelp.patience);
      expect(find.textContaining('@wf.uct.ac.za'), findsNWidgets(2));
      expect(find.textContaining('@myuct.ac.za'), findsNothing);
    });

    testWidgets('leave the form its room on a small screen', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 250);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(frame(asks));
      await tester.pump(SignInHelp.patience);
      expect(find.text('quiet'), findsOneWidget);
    });
  });

  group('A page that needs an account', () {
    testWidgets('says what one gets, with the button in sight', (tester) async {
      var asked = 0;
      await show(tester, courses(signedIn: true, onSignIn: () => asked++));
      for (final benefit in gives) {
        expect(find.text(benefit.words), findsOneWidget);
      }
      expect(find.text('Uses your UCT sign-in'), findsOneWidget);
      // The header of a tab and the bar at the bottom take about 290.
      final card = tester.getSize(find.byType(RidgeCard));
      expect(card.height, lessThan(832 - 290));
      await tester.tap(find.text('Sign in to Amathuba'));
      expect(asked, 1);
    });

    testWidgets('names the UCT sign-in only when there is one', (tester) async {
      await show(tester, courses());
      expect(find.text('Uses your UCT sign-in'), findsNothing);
    });

    testWidgets('only says what comes back after an ended sign-in', (
      tester,
    ) async {
      const back = 'Sign in again to see your course results.';
      await show(
        tester,
        RidgeSignIn(
          title: 'Your results',
          message: back,
          scene: DeskScene.results,
          gives: gives,
          ended: true,
          onSignIn: () {},
        ),
      );
      expect(find.text('Your UCT sign-in ended'), findsOneWidget);
      expect(find.text(back), findsOneWidget);
      expect(find.text('Sign in again'), findsOneWidget);
      expect(find.text('Your results'), findsNothing);
      expect(find.text(gives.first.words), findsNothing);
    });

    testWidgets('reads in order, without the picture', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester, courses());
      expect(
        tester.semantics.simulatedAccessibilityTraversal().map(
          (node) => node.label,
        ),
        [
          'Keep up with your courses',
          for (final benefit in gives) benefit.words,
          'Sign in to Amathuba',
        ],
      );
      semantics.dispose();
    });

    for (final (name, size, text) in const [
      ('320 dp', Size(320, 568), 1.0),
      ('320 dp with text at 200%', Size(320, 568), 2.0),
      ('text at 200%', Size(384, 832), 2.0),
      ('a phone on its side', Size(832, 384), 1.0),
      ('a tablet', Size(1024, 768), 1.0),
      ('a tablet with large text', Size(800, 1280), 1.6),
    ]) {
      testWidgets('fits $name', (tester) async {
        for (final brightness in Brightness.values) {
          await show(
            tester,
            Column(
              spacing: 24,
              children: [
                RidgeSignIn(
                  title: 'Your student number, always with you',
                  message: 'One more sentence that says something useful.',
                  scene: DeskScene.card,
                  gives: gives,
                  signedIn: true,
                  onSignIn: () {},
                ),
                RidgeSignIn(
                  ended: true,
                  scene: DeskScene.fees,
                  onSignIn: () {},
                ),
                RidgeSignIn.section(
                  title: '12 saved items come back when you sign in',
                  message: 'One more line.',
                  scene: DeskScene.services,
                  onSignIn: () {},
                ),
              ],
            ),
            size: size,
            text: text,
            brightness: brightness,
          );
          expect(tester.takeException(), isNull);
        }
      });
    }

    testWidgets('has a small card with its words beside the picture', (
      tester,
    ) async {
      var asked = 0;
      const title = 'Your classes, marks and mail';
      await show(
        tester,
        RidgeSignIn.section(title: title, onSignIn: () => asked++),
      );
      final picture = tester.getRect(
        find.byWidgetPredicate(
          (widget) => widget is CustomPaint && widget.painter is DeskPainter,
        ),
      );
      expect(
        tester.getRect(find.text(title)).right,
        lessThanOrEqualTo(picture.left),
      );
      expect(tester.getSize(find.byType(RidgeCard)).height, lessThan(190));
      expect(
        tester.getSize(find.byType(RidgeButton)).height,
        greaterThanOrEqualTo(44),
      );
      await tester.tap(find.text('Sign in with UCT'));
      expect(asked, 1);
    });
  });

  test('every desk can be painted, whatever its room', () {
    for (final scene in DeskScene.values) {
      for (final dark in [false, true]) {
        for (final close in [false, true]) {
          for (final size in const [Size(344, 150), Size(120, 300)]) {
            final recorder = ui.PictureRecorder();
            DeskPainter(
              scene,
              dark: dark,
              close: close,
            ).paint(Canvas(recorder), size);
            recorder.endRecording().dispose();
          }
        }
      }
    }
  });
}
