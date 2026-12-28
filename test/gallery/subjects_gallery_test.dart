import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/data/campus/subjects.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/subjects/subject_painter.dart';
import 'package:ridge/ui/landscape/subjects/subject_piece.dart';
import 'package:ridge/ui/ridge_components.dart';

import 'gallery.dart';

/// The small pictures of the subjects, at their real size and three times the
/// pixels.
///
///     flutter test test/gallery/subjects_gallery_test.dart \
///       --dart-define=RIDGE_SCREENSHOTS=true
void main() {
  setUpAll(loadGalleryFonts);

  /// Every picture there is.
  final all = [
    for (final subject in Subject.values)
      for (var variant = 0; variant < subject.variants; variant++)
        (subject, variant),
  ];

  Widget piece(
    BuildContext context,
    (Subject, int) of,
    RidgeHue hue, [
    double size = 60,
  ]) => ClipPath(
    clipper: ShapeBorderClipper(
      shape: ridgeShape(RidgeRadius.tile * size / 60),
    ),
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: SubjectPainter(
          of.$1,
          variant: of.$2,
          ground: context.rc.paint(hue).solid,
          dark: context.isNight,
        ),
      ),
    ),
  );

  Future<void> sheet(
    WidgetTester tester,
    Brightness brightness,
    Size size,
    WidgetBuilder build, {
    double pixels = 3,
  }) async {
    await pumpGallery(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => ColoredBox(
            color: context.rc.surface,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: build(context),
            ),
          ),
        ),
      ),
      brightness: brightness,
      size: size,
      insets: EdgeInsets.zero,
    );
    tester.view
      ..devicePixelRatio = pixels
      ..physicalSize = size * pixels;
    await tester.pumpAndSettle();
  }

  galleryTest('all subjects at their size', (tester, brightness, look) async {
    const across = 8;
    final rows = (all.length / across).ceil();
    await sheet(
      tester,
      brightness,
      Size(across * 72 + 12, rows * 72 + 12),
      (context) => Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final (i, of) in all.indexed)
            piece(context, of, RidgeHue.values[(i * 3 + i ~/ 8) % 7]),
        ],
      ),
    );
    await shoot(tester, 'subjects-all-$look');
  });

  galleryTest('every subject on every pigment', (
    tester,
    brightness,
    look,
  ) async {
    await sheet(
      tester,
      brightness,
      Size(7 * 72.0 + 12, all.length * 72.0 + 12),
      pixels: 2,
      (context) => Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final of in all)
            for (final hue in RidgeHue.values) piece(context, of, hue),
        ],
      ),
    );
    await shoot(tester, 'subjects-pigments-$look');
  });

  galleryTest('from close by', (tester, brightness, look) async {
    const across = 5;
    final rows = (all.length / across).ceil();
    await sheet(
      tester,
      brightness,
      Size(across * 212 + 12, rows * 212 + 12),
      pixels: 1.5,
      (context) => Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final (i, of) in all.indexed)
            piece(context, of, RidgeHue.values[(i * 3 + i ~/ 8) % 7], 200),
        ],
      ),
    );
    await shoot(tester, 'subjects-close-$look');
  });

  // Made-up marks of nobody.
  const science = [
    ('Computer Science 2001', 'CSC2001F', 74),
    ('Computer Science 2002', 'CSC2002S', 68),
    ('Computer Science 3003', 'CSC3003S', 81),
    ('Systems Analysis', 'INF2009F', 71),
    ('Mathematics 1000', 'MAM1000W', 66),
    ('Mathematical Statistics I', 'STA1000S', 77),
    ('Microeconomics', 'ECO1010F', 72),
    ('Financial Accounting', 'ACC1021F', 63),
    ('Physics A', 'PHY1004W', 58),
    ('Chemistry 1000', 'CEM1000W', 69),
  ];
  const others = [
    ('Introduction to Psychology', 'PSY1009F', 74),
    ('Foundations of South African Law', 'PVL1003W', 68),
    ('Law of Persons', 'PVL1004F', 71),
    ('Human Biology', 'HUB1006F', 77),
    ('Introduction to Anthropology', 'ANS1401S', 66),
    ('Engineering Dynamics', 'MEC1003F', 59),
    ('Structural Engineering', 'CIV2031S', 72),
    ('Music and Society', 'MUZ1322F', 80),
    ('The Earth and its Oceans', 'SEA2004F', 65),
    ('Something of its own', 'XYZ1001F', 70),
  ];
  String word(int mark) => mark >= 75
      ? 'First'
      : mark >= 70
      ? 'Upper second'
      : mark >= 60
      ? 'Lower second'
      : 'Third';

  Widget rows(List<(String, String, int)> courses) => Scaffold(
    body: Builder(
      builder: (context) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 48, 20, 20),
        children: [
          RidgeGroup(
            inset: SubjectPiece.fits(context) ? 88 : 16,
            children: [
              for (final (title, code, mark) in courses)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 18, 12),
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final under = box.maxWidth < 280;
                      final figure = Text(
                        '$mark',
                        style: context.type.figure(30, tabular: true),
                      );
                      final band = Text(word(mark), style: context.type.micro);
                      return Row(
                        spacing: 14,
                        children: [
                          if (SubjectPiece.fits(context)) SubjectPiece(code),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(title, style: context.type.lead),
                                const SizedBox(height: 2),
                                Text(code, style: context.type.code),
                                if (under)
                                  Wrap(
                                    spacing: 10,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [figure, band],
                                  ),
                              ],
                            ),
                          ),
                          if (!under)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [figure, band],
                            ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  for (final (name, courses) in [('science', science), ('others', others)]) {
    galleryTest('as rows of a list, $name', (tester, brightness, look) async {
      final size = Size(412, 90 + courses.length * 86);
      await pumpGallery(
        tester,
        rows(courses),
        brightness: brightness,
        size: size,
      );
      tester.view
        ..devicePixelRatio = 3
        ..physicalSize = size * 3;
      await tester.pumpAndSettle();
      await shoot(tester, 'subjects-rows-$name-$look');
    });
  }

  for (final (name, text) in const [
    ('small', 1.0),
    ('small-large-text', 1.5),
  ]) {
    galleryTest('as rows on a small phone, $name', (
      tester,
      brightness,
      look,
    ) async {
      await pumpGallery(
        tester,
        rows(others),
        brightness: brightness,
        size: smallPhone,
        textScale: text,
      );
      await shoot(tester, 'subjects-rows-$name-$look');
    });
  }
}
