import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/data/amathuba/amathuba_learning.dart';
import 'package:ridge/features/amathuba/courses/course_cover.dart';
import 'package:ridge/theme/ridge_theme.dart';

const _titles = [
  'Parallel and concurrent programming',
  'Electromagnetism',
  'Internationalisation of education',
  'Ethics',
];

void main() {
  setUpAll(() async {
    for (final font in const ['Literata', 'HankenGrotesk']) {
      await (FontLoader(
        font,
      )..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });

  for (final (width, scale) in const [
    (320.0, 1.0),
    (384.0, 1.0),
    (384.0, 2.0),
  ]) {
    testWidgets('No word on a cover is broken, $width wide, text $scale', (
      tester,
    ) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = Size(width, 1600);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 1600),
              textScaler: TextScaler.linear(scale),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(RidgeSpace.l),
                child: CourseGrid(
                  children: [
                    for (final title in _titles)
                      CourseCover(
                        key: ValueKey(title),
                        course: AmathubaCourse.fromJson({
                          'organization': {
                            'id': title,
                            'name': 'ABC1000F 2026 | $title',
                          },
                        }),
                        tag: title,
                        onOpen: () {},
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      for (final title in _titles) {
        final text = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.text(title),
            matching: find.byType(RichText),
          ),
        );
        for (final word in RegExp(r'\S+').allMatches(title)) {
          final boxes = text.getBoxesForSelection(
            TextSelection(baseOffset: word.start, extentOffset: word.end),
          );
          expect(boxes, hasLength(1), reason: '"${word[0]}" is on two lines');
        }
      }
    });
  }
}
