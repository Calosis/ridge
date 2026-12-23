import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/core/exam_celebrations.dart';
import 'package:ridge/features/exams/exam_completion.dart';
import 'package:ridge/features/exams/exam_widgets.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'exam_celebrations_test.dart' show paper;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final variant in [
    ('day', false, const Size(390, 844), 1.0, Brightness.light),
    ('night', false, const Size(390, 844), 1.0, Brightness.dark),
    ('large', false, const Size(320, 900), 1.6, Brightness.light),
    ('reduced', true, const Size(390, 844), 1.0, Brightness.light),
  ]) {
    final reduced = variant.$2;
    testWidgets('completed exam acknowledges once; ${variant.$1}', (
      tester,
    ) async {
      tester.view.physicalSize = variant.$3;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final portal = StudentPortal()
        ..authenticated = true
        ..personId = 'example-account';
      final celebrations = ExamCelebrations(prefs, portal);
      final clock = CampusClock()..value = DateTime.utc(2027, 12, 10, 10);
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(variant.$5),
          builder: (context, child) => ExamCelebrationScope(
            celebrations: celebrations,
            child: ClockScope(
              clock: clock,
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  disableAnimations: reduced,
                  textScaler: TextScaler.linear(variant.$4),
                ),
                child: child!,
              ),
            ),
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => showExamDetail(context, paper()),
                  child: const Text('Open past exam'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open past exam'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Exam complete.'), findsOneWidget);
      expect(find.text('Well done.'), findsOneWidget);
      final painter =
          tester
                  .widget<CustomPaint>(
                    find.byKey(const ValueKey('exam-summit')),
                  )
                  .painter!
              as ExamSummitPainter;
      expect(painter.progress, reduced ? 1 : inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CustomPaint>(find.byKey(const ValueKey('exam-summit')))
            .painter,
        isA<ExamSummitPainter>(),
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open past exam'));
      await tester.pumpAndSettle();
      expect(find.text('Exam complete.'), findsNothing);
      expect(find.byKey(const ValueKey('exam-summit')), findsNothing);
      expect(
        find.descendant(
          of: find.byType(RidgeSheet),
          matching: find.byType(ExamPlace),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      clock.dispose();
      portal.dispose();
    });
  }
  testWidgets('a future exam never shows a completion message', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final portal = StudentPortal()
      ..authenticated = true
      ..personId = 'example-account';
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => ExamCelebrationScope(
          celebrations: ExamCelebrations(prefs, portal),
          child: child!,
        ),
        home: Scaffold(
          body: ExamCompletionMoment(
            event: paper(),
            instant: DateTime.utc(2027, 12, 8, 6),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Exam complete.'), findsNothing);
    expect(prefs.getKeys(), isEmpty);
    await tester.pumpWidget(const SizedBox());
    portal.dispose();
  });
}
