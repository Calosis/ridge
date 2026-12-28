import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/icons/icon_painter.dart';
import 'package:ridge/ui/landscape/icons/icon_paper.dart';
import 'package:ridge/ui/ridge_components.dart';

const _looks = {'day': RidgeColors.day, 'night': RidgeColors.night};

/// The colours that pages give to a tile, as a wash and in full colour.
Map<String, IconLook> _tiles(RidgeColors colors) => {
  for (final hue in RidgeHue.values) ...{
    hue.name: IconLook.of(colors, colors.paint(hue).tone),
    '${hue.name}, solid': IconLook.of(
      colors,
      colors.paint(hue).tone,
      solid: colors.paint(hue).solid,
    ),
  },
  'ink2': IconLook.of(colors, colors.ink2),
  'link': IconLook.of(colors, colors.link),
  'signal': IconLook.of(colors, colors.signal),
  'amber': IconLook.of(colors, colors.amber),
  'Campus Protection': IconLook.of(
    colors,
    colors.signal,
    solid: RidgeColors.safetyRed,
  ),
};

double _contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

const _side = 40;

/// Every picture once, next to each other, each [_side] pixels wide.
Future<Uint8List> _sheet(List<PaintIcon> pictures, IconLook look) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  for (final (i, painting) in pictures.indexed) {
    canvas
      ..save()
      ..translate(i * _side * 1.0, 0)
      ..clipRect(const Rect.fromLTWH(0, 0, _side * 1.0, _side * 1.0))
      ..scale(_side / SubjectPaper.side);
    painting(IconPaper(canvas, look));
    canvas.restore();
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(pictures.length * _side, _side);
  final bytes = await image.toByteData();
  image.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}

void main() {
  final pictures = paintedIcons.values.toSet().toList();
  String nameOf(int index) {
    final icon = paintedIcons.entries
        .firstWhere((entry) => entry.value == pictures[index])
        .key;
    return 'picture $index (0x${icon.codePoint.toRadixString(16)})';
  }

  for (final MapEntry(key: name, value: colors) in _looks.entries) {
    test('what lies on a tile stands out from it ($name)', () {
      for (final MapEntry(key: tile, value: look) in _tiles(colors).entries) {
        final paper = IconPaper(Canvas(ui.PictureRecorder()), look);
        final cream = paper.own(IconPaper.cream);
        void reaches(String what, Color a, Color b, double least) => expect(
          _contrast(a, b),
          greaterThanOrEqualTo(least),
          reason: '$what, $tile',
        );
        reaches('the thing on the tile', look.main, look.tile, 3);
        reaches('thin parts on the tile', look.stand, look.tile, 3.4);
        reaches('marks on the thing', paper.own(look.onMain), look.main, 3);
        reaches('the pigment on paper', look.ink, cream, 4);
        // By day it is light on light. Its shadow and what is written on it
        // carry it, and the next test counts those.
        reaches('paper on the tile', cream, look.tile, 1.4);
      }
    });

    test('every picture is clear, and stays on its tile ($name)', () async {
      final inside = ridgeShape(_side * .3).getOuterPath(
        const Rect.fromLTWH(0, 0, _side * 1.0, _side * 1.0).inflate(.6),
      );
      final outside = [
        for (var y = 0; y < _side; y++)
          for (var x = 0; x < _side; x++)
            if (!inside.contains(Offset(x + .5, y + .5))) (x, y),
      ];
      final weak = <String>[];
      for (final MapEntry(key: tile, value: look) in _tiles(colors).entries) {
        final bytes = await _sheet(pictures, look);
        int at(int picture, int x, int y) =>
            (y * pictures.length * _side + picture * _side + x) * 4;
        for (var i = 0; i < pictures.length; i++) {
          for (final (x, y) in outside) {
            expect(
              bytes[at(i, x, y) + 3],
              0,
              reason: '${nameOf(i)} leaves its tile at $x, $y',
            );
          }
          var clear = 0;
          for (var y = 0; y < _side; y++) {
            for (var x = 0; x < _side; x++) {
              final pixel = at(i, x, y);
              if (bytes[pixel + 3] < 250) continue;
              final color = Color.fromARGB(
                255,
                bytes[pixel],
                bytes[pixel + 1],
                bytes[pixel + 2],
              );
              if (_contrast(color, look.tile) >= 2.2) clear++;
            }
          }
          final part = clear / (_side * _side);
          if (part < .03) weak.add('${nameOf(i)} on $tile: $part');
        }
      }
      expect(weak, isEmpty);
    });
  }

  test('a course keeps its pigment on the tile and on the thing', () {
    for (final colors in _looks.values) {
      final tiles = [
        for (final hue in RidgeHue.values)
          IconLook.of(colors, colors.paint(hue).tone),
      ];
      expect({for (final look in tiles) look.tile}, hasLength(7));
      expect({for (final look in tiles) look.main}, hasLength(7));
    }
  });

  test('the same thing has the same picture in every weight', () {
    for (final (one, other) in const [
      (PhosphorIconsDuotone.mapPin, PhosphorIconsRegular.mapPin),
      (PhosphorIconsDuotone.bell, PhosphorIconsRegular.bell),
      (PhosphorIconsDuotone.shieldCheck, PhosphorIconsFill.shieldCheck),
      (
        PhosphorIconsDuotone.identificationCard,
        PhosphorIconsFill.identificationCard,
      ),
    ]) {
      expect(paintedIcons[one], isNotNull);
      expect(paintedIcons[other], paintedIcons[one]);
    }
  });

  testWidgets('what nobody has painted keeps its Phosphor icon', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Builder(
          builder: (context) => Column(
            children: [
              for (final icon in const [
                PhosphorIconsDuotone.bell,
                PhosphorIconsDuotone.instagramLogo,
              ])
                RidgeGlyph(icon, color: context.rc.kelp),
            ],
          ),
        ),
      ),
    );
    expect(find.byIcon(PhosphorIconsDuotone.bell), findsNothing);
    expect(find.byIcon(PhosphorIconsDuotone.instagramLogo), findsOneWidget);
  });

  testWidgets('a long list draws each picture once', (tester) async {
    const icon = PhosphorIconsDuotone.acorn;
    var drawn = 0;
    paintedIcons[icon] = (paper) {
      drawn++;
      paper.dot(30, 30, 10, paper.main);
    };
    addTearDown(() => paintedIcons.remove(icon));
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            children: [
              for (var i = 0; i < 40; i++)
                RidgeRow(
                  title: 'Row $i',
                  icon: icon,
                  color: RidgeColors.day.paint(RidgeHue.values[i % 7]).tone,
                ),
            ],
          ),
        ),
      ),
    );
    await tester.fling(find.byType(ListView), const Offset(0, -3000), 4000);
    await tester.pumpAndSettle();
    await tester.fling(find.byType(ListView), const Offset(0, 3000), 4000);
    await tester.pumpAndSettle();
    expect(drawn, 7);
  });
}
