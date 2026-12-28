import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/data/campus/subjects.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/subjects/subject_painter.dart';
import 'package:ridge/ui/landscape/subjects/subject_piece.dart';

void main() {
  test('a code belongs to the subject of its department', () {
    for (final (code, subject) in const [
      ('CSC2001F', Subject.computing),
      ('INF2009F', Subject.informationSystems),
      ('MAM1000W', Subject.mathematics),
      ('STA2004F', Subject.statistics),
      ('PHY1004W', Subject.physics),
      ('CEM1000W', Subject.chemistry),
      ('CHE2005W', Subject.chemicalEngineering),
      ('CHM5008W', Subject.health),
      ('GEO1009F', Subject.geology),
      ('EGS1003S', Subject.geography),
      ('ECO1010F', Subject.economics),
      ('EDN4508W', Subject.education),
      ('ACC1006F', Subject.accounting),
      ('PSY1009F', Subject.psychology),
      ('PHI2043S', Subject.philosophy),
      ('PVL1003W', Subject.law),
      ('TDP1027F', Subject.stage),
    ]) {
      expect(Subject.of(code), subject, reason: code);
    }
  });

  test('a code is found however it is written', () {
    expect(Subject.of(' csc2001f'), Subject.computing);
    expect(Subject.of('CSC 2001F'), Subject.computing);
    expect(Subject.of('CSC2001F,LG01'), Subject.computing);
  });

  test('linguistics shares its letters with African Studies', () {
    expect(Subject.of('ASL1300F'), Subject.languages);
    expect(Subject.of('AXL2301S'), Subject.languages);
    expect(Subject.of('ASL1201S'), Subject.society);
    expect(Subject.of('AXL1400F'), Subject.society);
  });

  test('nobody guesses', () {
    for (final code in const [
      '',
      'XYZ1001F',
      // Of a whole faculty, and the study of religions.
      'DOC1103F',
      'DOH1005F',
      'END1019L',
      'REL1012S',
      'Computer Science',
      'CSC',
      'CSCI2001',
      '2001CSC',
    ]) {
      expect(Subject.of(code), isNull, reason: code);
    }
  });

  test('a course keeps its picture, and neighbours take turns', () {
    int of(String code) => Subject.of(code)!.variantOf(code);

    expect(of('CSC2001F'), of('CSC2001F'));
    expect(of('CSC1015F'), of('CSC1015S'));
    expect({of('CSC2001F'), of('CSC2002S'), of('CSC2003S')}, {0, 1, 2});
    expect(of('MAM1000W'), isNot(of('MAM2000W')));
    for (final subject in Subject.values) {
      expect(
        {for (var n = 1000; n < 1012; n++) subject.variantOf('ABC${n}F')},
        {for (var i = 0; i < subject.variants; i++) i},
        reason: subject.name,
      );
    }
  });

  final all = [
    for (final subject in Subject.values)
      for (var variant = 0; variant < subject.variants; variant++)
        (subject, variant),
  ];

  Future<Uint8List> pixels(
    (Subject, int) of,
    Color ground, {
    required bool dark,
  }) async {
    final recorder = ui.PictureRecorder();
    SubjectPainter(
      of.$1,
      variant: of.$2,
      ground: ground,
      dark: dark,
    ).paint(Canvas(recorder), const Size.square(60));
    final picture = recorder.endRecording();
    final image = await picture.toImage(60, 60);
    final bytes = await image.toByteData();
    picture.dispose();
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  testWidgets('every picture stands out on every pigment', (tester) async {
    final weak = <String>[];
    await tester.runAsync(() async {
      for (final brightness in Brightness.values) {
        final colors = ridgeTheme(brightness).extension<RidgeColors>()!;
        for (final hue in RidgeHue.values) {
          final ground = colors.paint(hue).solid;
          final below = ground.computeLuminance() + .05;
          for (final of in all) {
            final seen = await pixels(
              of,
              ground,
              dark: brightness == Brightness.dark,
            );
            var clear = 0;
            for (var i = 0; i < seen.length; i += 4) {
              final over =
                  Color.fromARGB(
                    255,
                    seen[i],
                    seen[i + 1],
                    seen[i + 2],
                  ).computeLuminance() +
                  .05;
              if (over / below >= 2.4 || below / over >= 2.4) clear++;
            }
            // Enough of it to be seen, and enough of the course's own colour.
            final share = clear / (seen.length / 4);
            if (share < .10 || share > .75) {
              weak.add(
                '${of.$1.name} ${of.$2} on ${hue.name}, ${brightness.name}: '
                '${share.toStringAsFixed(2)}',
              );
            }
          }
        }
      }
    });
    expect(weak, isEmpty, reason: weak.join('\n'));
  });

  testWidgets('no two pictures are the same', (tester) async {
    await tester.runAsync(() async {
      final seen = <int, (Subject, int)>{};
      for (final of in all) {
        final hash = Object.hashAll(
          await pixels(of, const Color(0xFF2C5690), dark: false),
        );
        expect(seen[hash], isNull, reason: '$of');
        seen[hash] = of;
      }
    });
  });

  Future<void> show(WidgetTester tester, Widget child, {double text = 1}) =>
      tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(text)),
            child: Scaffold(body: Center(child: child)),
          ),
        ),
      );

  testWidgets('a course without a subject shows its letters on the ridge', (
    tester,
  ) async {
    await show(tester, const SubjectPiece('REL1012S'));
    expect(find.text('REL'), findsOneWidget);

    await show(tester, const SubjectPiece('Orientation'));
    expect(find.text('O'), findsOneWidget);

    await show(tester, const SubjectPiece(''));
    expect(tester.takeException(), isNull);

    await show(tester, const SubjectPiece('CSC2001F'));
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('it is as large as asked, and silent for a screen reader', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    for (final size in const [44.0, 60.0, 72.0]) {
      for (final code in const ['CSC2001F', 'REL1012S']) {
        await show(tester, SubjectPiece(code, size: size));
        expect(tester.getSize(find.byType(SubjectPiece)), Size.square(size));
        expect(find.bySemanticsLabel('REL'), findsNothing);
      }
    }
    semantics.dispose();
  });

  testWidgets('beside very large text there is no room for it', (tester) async {
    for (final (text, fits) in const [(1.0, true), (1.3, true), (1.5, false)]) {
      late bool room;
      await show(
        tester,
        Builder(
          builder: (context) {
            room = SubjectPiece.fits(context);
            return const SizedBox();
          },
        ),
        text: text,
      );
      expect(room, fits, reason: '$text');
    }
  });
}
