import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/features/amathuba/reading/folded_prose.dart';
import 'package:ridge/features/amathuba/reading/learning_prose.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_viewer.dart';

import 'support/lecturer_texts.dart';

void main() {
  final opened = <String>[];

  setUp(() {
    opened.clear();
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(launcher, (call) async {
      if (call.method == 'launch') {
        opened.add((call.arguments as Map)['url'] as String);
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
  });

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    double width = 390,
    double text = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 3000);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(brightness),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: RidgeCard(child: child),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets('links and files are rows that say where they lead', (
    tester,
  ) async {
    await show(tester, const LearningProse(longBrief));
    expect(find.text('Fork and join tutorial'), findsOneWidget);
    // A bare address is shown without what nobody reads aloud.
    expect(find.text('example.test/amdahl'), findsOneWidget);
    expect(find.text('DOCX · Amathuba'), findsOneWidget);

    await tester.ensureVisible(find.text('sample report.docx'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('sample report.docx'));
    await tester.pumpAndSettle();
    // Amathuba gives it only to its own students, and a browser would ask for
    // that sign-in again. So it opens here.
    expect(opened, isEmpty);
    expect(
      tester.widget<RidgeViewer>(find.byType(RidgeViewer)).title,
      'sample report.docx',
    );
  });

  testWidgets('only a link that leaves Ridge has the arrow pointing out', (
    tester,
  ) async {
    await show(
      tester,
      const LearningProse(
        '<p><a href="https://www.uct.ac.za/files/rules.pdf">Exam rules</a></p>'
        '<p><a href="https://example.test/amdahl">Amdahl</a></p>',
      ),
    );
    for (final (label, arrow) in [
      ('Exam rules', PhosphorIconsRegular.caretRight),
      ('Amdahl', PhosphorIconsRegular.arrowUpRight),
    ]) {
      expect(
        find.descendant(
          of: find.widgetWithText(RidgePress, label),
          matching: find.byIcon(arrow),
        ),
        findsOneWidget,
        reason: label,
      );
    }
  });

  testWidgets('a wide table keeps its columns, a narrow page gets records', (
    tester,
  ) async {
    // Every letter of the test font is a square, so wide means very wide.
    await show(tester, const LearningProse(longBrief), width: 1200);
    expect(find.text('What we look for'), findsOneWidget);

    await show(tester, const LearningProse(longBrief), width: 320, text: 2);
    expect(find.text('What we look for'), findsNWidgets(4));
    expect(find.text('Correctness'), findsOneWidget);
    // Nothing has to be scrolled sideways.
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is SingleChildScrollView &&
            widget.scrollDirection == Axis.horizontal,
      ),
      findsNothing,
    );
  });

  testWidgets('every text fits at every width, by day and by night', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      for (final (width, text) in [(320.0, 1.0), (320.0, 2.0), (800.0, 1.0)]) {
        for (final body in [
          wordAnnouncement,
          longBrief,
          longFeedback,
          longPost,
          houseRules,
        ]) {
          await show(
            tester,
            LearningProse(body),
            width: width,
            text: text,
            brightness: brightness,
          );
        }
      }
    }
  });

  testWidgets('a lecturer’s colour becomes one that can be read', (
    tester,
  ) async {
    const warning =
        '<p><span style="color:#ff0000">Not later than Friday</span></p>';
    for (final (brightness, colors) in [
      (Brightness.light, RidgeColors.day),
      (Brightness.dark, RidgeColors.night),
    ]) {
      await show(tester, const LearningProse(warning), brightness: brightness);
      final text = tester.widget<RichText>(
        find.byWidgetPredicate(
          (widget) =>
              widget is RichText &&
              widget.text.toPlainText() == 'Not later than Friday',
        ),
      );
      final colours = <Color?>{};
      text.text.visitChildren((span) {
        if (span.toPlainText().isNotEmpty) colours.add(span.style?.color);
        return true;
      });
      expect(colours, contains(colors.signal));
    }
  });

  testWidgets('a long text shows its opening and unfolds in place', (
    tester,
  ) async {
    await show(tester, const FoldedProse(longPost));
    final folded = tester.getSize(find.byType(RidgeCard)).height;
    expect(folded, lessThan(300));

    await tester.tap(find.text('Read more'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(RidgeCard)).height, greaterThan(600));
    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(RidgeCard)).height, folded);

    await show(tester, const FoldedProse('<p>Short.</p>'));
    expect(find.text('Read more'), findsNothing);
  });

  testWidgets('nothing of the next line shows under a folded text', (
    tester,
  ) async {
    // Between two pixels, as on most phones.
    for (final top in [0.0, .3, .5, .7]) {
      final paper = GlobalKey();
      await show(
        tester,
        RepaintBoundary(
          key: paper,
          child: ColoredBox(
            color: ridgeTheme(Brightness.light)
                .extension<RidgeColors>()!
                .surface,
            child: Padding(
              padding: EdgeInsets.only(top: top),
              child: const FoldedProse(longPost),
            ),
          ),
        ),
      );
      final box = tester.renderObject<RenderRepaintBoundary>(find.byKey(paper));
      final surface = tester.element(find.byKey(paper)).rc.surface;
      final end =
          tester.getRect(find.byType(RidgeResize)).bottom -
          tester.getRect(find.byKey(paper)).top;
      final width = box.size.width.floor();
      final bytes = await tester.runAsync(() async {
        final image = await box.toImage();
        final data = await image.toByteData();
        final wide = image.width;
        image.dispose();
        return (data!, wide);
      });
      final (data, wide) = bytes!;
      for (var y = end.floor() - 6; y <= end.ceil(); y++) {
        for (var x = 0; x < width; x++) {
          final at = (y * wide + x) * 4;
          expect(
            (data.getUint8(at) - surface.r * 255).abs(),
            lessThan(6),
            reason: 'at $x, $y with $top above',
          );
        }
      }
    }
  });

  testWidgets('links inside a sentence open through the same check', (
    tester,
  ) async {
    await show(
      tester,
      const LearningProse(
        '<p><a href="https://example.test/a">Read</a> this.</p>',
      ),
    );
    final text = tester.widget<RichText>(find.byType(RichText).first);
    TapGestureRecognizer? tap;
    text.text.visitChildren((span) {
      if (span is TextSpan && span.recognizer is TapGestureRecognizer) {
        tap = span.recognizer! as TapGestureRecognizer;
      }
      return true;
    });
    tap!.onTap!();
    await tester.pump();
    expect(opened, ['https://example.test/a']);
  });
}
