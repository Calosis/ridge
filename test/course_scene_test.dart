import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/data/campus/subjects.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/components/ridge_cover.dart';
import 'package:ridge/ui/landscape/subjects/course_scene.dart';

void main() {
  final all = <(Subject?, int)>[
    for (final subject in Subject.values)
      for (var variant = 0; variant < subject.variants; variant++)
        (subject, variant),
    (null, 0),
  ];

  CourseScenePainter scene(
    (Subject?, int) of,
    Color ground, {
    bool dark = false,
    double words = 0,
    double crop = .4,
  }) => CourseScenePainter(
    subject: of.$1,
    variant: of.$2,
    letters: of.$1 == null ? 'REL' : '',
    crop: crop,
    ground: ground,
    dark: dark,
    words: words,
  );

  Future<Uint32List> pixels(CourseScenePainter painter, Size size) async {
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder), size);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      size.width.round(),
      size.height.round(),
    );
    final bytes = await image.toByteData();
    picture.dispose();
    image.dispose();
    return bytes!.buffer.asUint32List();
  }

  /// The least contrast of [ink] on any of [seen], which has few colours.
  double worst(Iterable<int> seen, Color ink) {
    var least = double.infinity;
    for (final pixel in seen.toSet()) {
      // In memory red comes first.
      final wall = Color.fromARGB(
        255,
        pixel & 0xff,
        pixel >> 8 & 0xff,
        pixel >> 16 & 0xff,
      );
      final a = wall.computeLuminance() + .05;
      final b = Color.alphaBlend(ink, wall).computeLuminance() + .05;
      least = math.min(least, math.max(a, b) / math.min(a, b));
    }
    return least;
  }

  // On a cover, in the header of a phone and in that of a tablet: how large it
  // is, and how much of it the words have.
  const boxes = [
    (Size(174, 214), 104.0),
    (Size(412, 330), 196.0),
    (Size(900, 300), 150.0),
  ];

  for (final brightness in Brightness.values) {
    testWidgets('words can be read on every scene and every pigment, '
        '${brightness.name}', (tester) async {
      final weak = <String>[];
      final colors = ridgeTheme(brightness).extension<RidgeColors>()!;
      await tester.runAsync(() async {
        for (final hue in RidgeHue.values) {
          final paint = colors.paint(hue);
          for (final (n, of) in all.indexed) {
            final (size, words) = boxes[(n + hue.index) % boxes.length];
            final seen = await pixels(
              scene(
                of,
                paint.solid,
                dark: brightness == Brightness.dark,
                words: words,
                crop: (n * 7 + hue.index * 13) % 97 / 96,
              ),
              size,
            );
            final calm = seen.take((size.width * words).round());
            for (final ink in [paint.onSolid, paint.onSolid2]) {
              final contrast = worst(calm, ink);
              if (contrast < 4.5) {
                weak.add(
                  '${of.$1?.name} ${of.$2} on ${hue.name} at $size: '
                  '${contrast.toStringAsFixed(2)}',
                );
              }
            }
          }
        }
      });
      expect(weak, isEmpty, reason: weak.join('\n'));
    });
  }

  testWidgets('no two scenes are the same, also when only the course differs', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final seen = <int, String>{};
      Future<void> look(CourseScenePainter painter, String name) async {
        final hash = Object.hashAll(
          await pixels(painter, const Size(174, 214)),
        );
        expect(seen[hash], isNull, reason: '$name looks like ${seen[hash]}');
        seen[hash] = name;
      }

      for (final of in all) {
        await look(scene(of, const Color(0xFF2C5690), words: 104), '$of');
      }
      // The same number, so the same thing in front, in two departments of law.
      for (final code in const ['PVL1003W', 'PBL1003W', 'CML1003W']) {
        final subject = Subject.of(code);
        await look(
          scene(
            (subject, subject!.variantOf(code)),
            const Color(0xFF2C5690),
            words: 104,
            crop: RidgeCover.cropFor(code),
          ),
          code,
        );
      }
    });
  });

  testWidgets('the wall above the picture goes on without an edge', (
    tester,
  ) async {
    await tester.runAsync(() async {
      for (final of in all) {
        final seen = await pixels(
          scene(of, const Color(0xFF2C5690), words: 104),
          const Size(174, 214),
        );
        // At the top there is nothing but the wall and the light on it.
        expect(seen.take(174 * 96).toSet().length, lessThan(60), reason: '$of');
      }
    });
  });

  test('a course that nobody can place has the letters of its code', () {
    expect(sceneLetters('REL1012S'), 'REL');
    expect(sceneLetters('Orientation'), 'O');
    expect(sceneLetters(''), '');
  });

  testWidgets('it fills its box and is silent for a screen reader', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    for (final size in const [Size(174, 214), Size(200, 125), Size(780, 260)]) {
      for (final code in const ['CSC2001F', 'REL1012S', '']) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ridgeTheme(Brightness.light),
            home: Center(
              child: SizedBox.fromSize(
                size: size,
                child: CourseScene(code, words: 60),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(CourseScene)), size);
      }
    }
    expect(find.bySemanticsLabel('REL'), findsNothing);
    semantics.dispose();
  });
}
