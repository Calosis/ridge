import 'dart:io';
import 'dart:ui' as ui;

import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/features/amathuba/learning_snapshot.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (!const bool.fromEnvironment('RIDGE_SCREENSHOTS')) return;
    for (final font in ['Geist', 'GeistMono', 'Fraunces']) {
      await (FontLoader(
        font,
      )..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final variant in [
    ('day', const Size(390, 500), 1.0, Brightness.light),
    ('night', const Size(390, 500), 1.0, Brightness.dark),
    ('large-text', const Size(320, 800), 1.5, Brightness.light),
  ]) {
    testWidgets(
      'snapshot ${variant.$1} uses semantic colours and accessible working counters',
      (tester) async {
        tester.view.physicalSize = variant.$2;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final semantics = tester.ensureSemantics();
        final boundary = GlobalKey();
        final filters = <AmathubaWorkFilter>[];
        var courses = 0;
        final theme = ridgeTheme(variant.$4),
            colors = variant.$4 == Brightness.light
                ? RidgeColors.day
                : RidgeColors.night;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: MediaQuery(
              data: MediaQueryData(
                size: variant.$2,
                textScaler: TextScaler.linear(variant.$3),
              ),
              child: Scaffold(
                body: RepaintBoundary(
                  key: boundary,
                  child: ColoredBox(
                    color: colors.canvas,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: LearningSnapshot(
                        courses: 10,
                        dueSoon: 0,
                        overdue: 0,
                        undated: 1,
                        onCourses: () => courses++,
                        onWork: filters.add,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('10'), findsOneWidget);
        expect(find.text('0'), findsNWidgets(2));
        expect(find.text('1 activity without a due date'), findsOneWidget);
        expect(
          DefaultTextStyle.of(tester.element(find.text('10'))).style.color,
          colors.ink,
        );
        expect(tester.takeException(), isNull);
        if (const bool.fromEnvironment('RIDGE_SCREENSHOTS')) {
          await tester.runAsync(() async {
            final image =
                await (boundary.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: 2);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await File('/tmp/learning-snapshot-${variant.$1}.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        expect(
          tester.getSemantics(find.bySemanticsLabel('Due soon: 0')),
          matchesSemantics(
            label: 'Due soon: 0',
            isButton: true,
            hasTapAction: true,
          ),
        );
        await tester.tap(find.text('Courses'));
        expect(courses, 1);
        await tester.tap(find.text('Due soon'));
        expect(filters.last, AmathubaWorkFilter.dueSoon);
        await tester.tap(find.text('Overdue'));
        expect(filters.last, AmathubaWorkFilter.overdue);
        await tester.ensureVisible(find.text('View work'));
        await tester.tap(find.text('View work'));
        expect(filters.last, AmathubaWorkFilter.toDo);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      },
    );
  }
  testWidgets(
    'unknown deadlines remain unknown and real next deadlines open work',
    (tester) async {
      final filters = <AmathubaWorkFilter>[];
      Future<void> render({bool loaded = false}) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ridgeTheme(Brightness.light),
            home: Scaffold(
              body: SingleChildScrollView(
                child: LearningSnapshot(
                  courses: loaded ? 10 : null,
                  dueSoon: loaded ? 1 : null,
                  overdue: loaded ? 2 : null,
                  undated: 0,
                  onCourses: () {},
                  onWork: filters.add,
                  nextTitle: loaded ? 'Practical report' : null,
                  nextWhen: loaded ? 'Tomorrow · 12:00' : null,
                  error: loaded
                      ? null
                      : 'Deadlines unavailable. Pull down to retry.',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await render();
      expect(find.text('—'), findsNWidgets(3));
      expect(find.text('0'), findsNothing);
      expect(find.text('Your deadlines haven’t loaded yet.'), findsOneWidget);
      await render(loaded: true);
      expect(find.text('Next deadline'), findsOneWidget);
      expect(find.text('Practical report'), findsOneWidget);
      await tester.tap(find.text('Practical report'));
      expect(filters.single, AmathubaWorkFilter.toDo);
      expect(tester.takeException(), isNull);
    },
  );
}
