import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/ui/landscape/art_cache.dart';
import 'package:ridge/ui/landscape/soft_tufts.dart';

void main() {
  const red = ui.Color(0xFFFF0000), blue = ui.Color(0xFF0000FF);

  Future<int Function(int x, int y)> alphas(
    void Function(ui.Canvas canvas) paint, [
    int shift = 3,
  ]) async {
    final picture = recordPicture(paint);
    final image = await picture.toImage(200, 100);
    final data = (await image.toByteData())!;
    image.dispose();
    picture.dispose();
    return (x, y) => data.getUint8((y * 200 + x) * 4 + shift);
  }

  test('a tuft thins out like a gradient would', () async {
    for (final fall in [SoftTufts.airy, SoftTufts.full]) {
      final mesh = await alphas(
        (canvas) =>
            (SoftTufts(fall)..add(red, 100, 50, 90, 40, .8)).paint(canvas),
      );
      final gradient = await alphas(
        (canvas) => canvas
          ..translate(100, 50)
          ..scale(90, 40)
          ..drawCircle(
            ui.Offset.zero,
            1,
            ui.Paint()
              ..shader = ui.Gradient.radial(
                ui.Offset.zero,
                1,
                [
                  red.withValues(alpha: .8),
                  for (final (_, left) in fall)
                    red.withValues(alpha: .8 * left),
                ],
                [0, for (final (at, _) in fall) at],
              ),
          ),
      );
      for (var x = 5; x < 200; x += 5) {
        for (var y = 5; y < 100; y += 5) {
          expect(mesh(x, y), closeTo(gradient(x, y), 6), reason: '$x, $y');
        }
      }
    }
  });

  test('the last one lies on top, however many there are', () async {
    final tufts = SoftTufts();
    // More than one mesh can hold.
    for (var i = 0; i < 1500; i++) {
      tufts.add(red, 100, 50, 60, 40, 1);
    }
    tufts.add(blue, 100, 50, 60, 40, 1);
    expect((await alphas(tufts.paint, 2))(100, 50), greaterThan(250));
    expect((await alphas(tufts.paint, 0))(100, 50), lessThan(5));
  });

  test('without a tuft nothing is drawn', () async {
    expect((await alphas(SoftTufts().paint))(100, 50), 0);
  });
}
