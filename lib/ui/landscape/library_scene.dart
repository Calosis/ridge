import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'paper_trees.dart';
import 'scene_light.dart';

/// A reading room at this hour: the sky in its windows, shelves of books in
/// the colours of the student's own courses, and a long table with lamps. They
/// are lit while a library is open. The same room without them is dark, and
/// has only the light of the windows.
class ReadingRoomPainter extends CustomPainter {
  const ReadingRoomPainter(this.light, this.books, {required this.open});

  static const height = 104.0;

  final SceneLight light;
  final List<Color> books;
  final bool open;

  static const _table = height - 17;

  /// How far it is dark outside, and with that how much the lamps do.
  double get _night => light.lamps;

  Color get _dark => mixed(light.sky.shade, const Color(0xFF0E1A2C), .45);

  Color get _wall {
    const day = Color(0xFFF5E8D0);
    return open
        ? mixed(
            light.sky.isDark ? const Color(0xFF523B31) : day,
            const Color(0xFF4F362B),
            _night,
          )
        : mixed(
            light.sky.isDark
                ? mixed(_dark, day, .12)
                : mixed(day, light.sky.back, .55),
            mixed(_dark, light.sky.ridge, .25),
            _night,
          );
  }

  /// The colour with which the wall begins at the top, to carry it on upwards.
  /// In the dark theme it runs out into the page's indigo, above the lamps.
  Color get wallTop => light.sky.nightLook
      ? mixed(_wall, const Color(0xFF1E1930), .52)
      : mixed(_wall, Colors.black, light.sky.isDark ? .22 : .03 + .19 * _night);

  /// Warm under the lamps. Without them it takes the blue of the evening.
  Color get _wood => open
      ? mixed(_wall, const Color(0xFF6B3F22), .78 - .2 * _night)
      : mixed(
          mixed(_wall, const Color(0xFF5A4038), .42),
          mixed(_dark, light.sky.ridge, .12),
          .75 * _night,
        );

  static Paint _fill(Color color) => Paint()..color = color;

  @override
  void paint(Canvas c, Size size) {
    final w = size.width;
    final bays = math.max(2, (w / 116).round());
    final bay = w / bays;
    c
      ..clipRect(Offset.zero & size)
      ..drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, _table), [
            wallTop,
            _wall,
          ]),
      );
    _shelves(c, bay, bays);
    _windows(c, w, bay, bays);
    _tableTop(c, w, bay, bays);
  }

  /// Bookcases between the windows. All books of one colour are one shape.
  void _shelves(Canvas c, double bay, int bays) {
    final random = math.Random(21);
    final cases = Path(), backs = Path(), rims = Path(), bands = Path();
    final spines = <Color, Path>{};
    final colors = books.isEmpty ? const [Color(0xFF2C5690)] : books;
    for (var i = 0; i <= bays; i++) {
      final l = i * bay - 30, r = i * bay + 30;
      cases.addRRect(
        RRect.fromLTRBR(l, 13, r, _table + 2, const Radius.circular(2)),
      );
      for (var shelf = 1; shelf <= 3; shelf++) {
        final floor = 17 + shelf * 25.0;
        backs.addRect(Rect.fromLTRB(l + 4, floor - 22, r - 4, floor));
        var at = l + 5;
        while (at < r - 8) {
          final wide = 3.0 + random.nextInt(4);
          if (random.nextDouble() < .1) {
            at += wide;
            continue;
          }
          final high = 13 + random.nextDouble() * 7;
          final right = math.min(at + wide, r - 4);
          final own = colors[random.nextInt(colors.length)];
          final color = random.nextDouble() < .3
              ? mixed(const Color(0xFFE9DCC4), own, .12)
              : own;
          (spines[color] ??= Path()).addRect(
            Rect.fromLTRB(at, floor - high, right, floor),
          );
          rims.addRect(Rect.fromLTWH(at, floor - high, .8, high));
          if (wide > 4) {
            bands.addRect(
              Rect.fromLTRB(at, floor - high + 3.5, right, floor - high + 4.7),
            );
          }
          at += wide + .5;
        }
      }
    }
    c
      ..drawPath(
        cases.shift(const Offset(0, 1.6)),
        _fill(Colors.black.withValues(alpha: .16)),
      )
      ..drawPath(cases, _fill(mixed(_wood, Colors.white, .05)))
      ..drawPath(backs, _fill(mixed(_wood, Colors.black, .42)));
    for (final MapEntry(key: color, value: path) in spines.entries) {
      c.drawPath(
        path,
        _fill(
          open
              ? mixed(color, _wall, .08 + .1 * _night)
              : mixed(color, _dark, .38 + .32 * _night),
        ),
      );
    }
    c
      ..drawPath(rims, _fill(Colors.white.withValues(alpha: open ? .16 : .08)))
      ..drawPath(
        bands,
        _fill(Colors.white.withValues(alpha: open ? .34 : .16)),
      );
  }

  static Path _arch(double x, double half, double top, double bottom) => Path()
    ..moveTo(x - half, bottom)
    ..lineTo(x - half, top + half)
    ..arcToPoint(Offset(x + half, top + half), radius: Radius.circular(half))
    ..lineTo(x + half, bottom)
    ..close();

  void _windows(Canvas c, double w, double bay, int bays) {
    final sky = light.sky;
    final frames = Path(), glass = Path(), bars = Path(), beams = Path();
    for (var i = 0; i < bays; i++) {
      final x = (i + .5) * bay;
      frames.addPath(_arch(x, 25, 7, _table - 5), Offset.zero);
      glass.addPath(_arch(x, 21, 11, _table - 8), Offset.zero);
      bars
        ..addRect(Rect.fromLTRB(x - .75, 8, x + .75, _table))
        ..addRect(Rect.fromLTRB(x - 22, 32.2, x + 22, 33.7))
        ..addRect(Rect.fromLTRB(x - 22, 54.2, x + 22, 55.7));
      beams.addPolygon([
        Offset(x - 21, 34),
        Offset(x + 21, 34),
        Offset(x + 62, _table),
        Offset(x + 6, _table),
      ], true);
    }
    c
      ..drawPath(
        frames.shift(const Offset(0, 1.6)),
        _fill(Colors.black.withValues(alpha: .16)),
      )
      ..drawPath(frames, _fill(mixed(_wall, Colors.white, .24)))
      ..save()
      ..clipPath(glass)
      ..drawRect(
        Rect.fromLTRB(0, 0, w, _table),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, 8),
            const Offset(0, _table),
            [sky.top, sky.mid, sky.bottom],
            const [0, .5, 1],
          ),
      );
    if (sky.stars > .1) {
      final random = math.Random(4);
      c.drawRawPoints(
        ui.PointMode.points,
        Float32List.fromList([
          for (var i = 0; i < w ~/ 6; i++) ...[
            random.nextDouble() * w,
            11 + random.nextDouble() * 34,
          ],
        ]),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.2
          ..color = Colors.white.withValues(alpha: .7 * sky.stars),
      );
    }
    // Outside, the same slope runs past all of them.
    Path hill(double left, double middle, double right) => Path()
      ..moveTo(0, _table)
      ..lineTo(0, left)
      ..cubicTo(w * .25, left, w * .3, middle, w * .5, middle)
      ..cubicTo(w * .7, middle, w * .75, right, w, right)
      ..lineTo(w, _table)
      ..close();
    c
      ..drawPath(hill(68, 60, 50), _fill(mixed(sky.back, sky.bottom, .25)))
      ..drawPath(hill(74, 71, 64), _fill(sky.ridge));
    final trees = PaperTrees();
    for (var i = 0; i < bays; i++) {
      final x = (i + .5) * bay;
      i.isEven
          ? trees.pine(x + 9, 82, 27, 7 + i)
          : trees.cypress(x - 11, 82, 25, 5 + i);
    }
    trees.paint(c, light, far: .12);
    c
      ..drawPath(bars, _fill(mixed(_wall, Colors.white, .18)))
      ..restore();
    // By day the sun falls in across the room.
    final day = sky.isDark ? 0.0 : 1 - _night;
    if (day > 0) {
      c.drawPath(
        beams,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, 34),
            const Offset(0, _table),
            [
              sky.light.withValues(alpha: .04),
              sky.light.withValues(alpha: (open ? .30 : .20) * day),
            ],
          ),
      );
    }
  }

  void _tableTop(Canvas c, double w, double bay, int bays) {
    final wood = mixed(
      _wood,
      open ? const Color(0xFF2A1812) : _dark,
      open ? .35 : .4,
    );
    c
      ..drawRect(
        Rect.fromLTRB(0, _table - 3, w, _table),
        _fill(Colors.black.withValues(alpha: .18)),
      )
      ..drawRect(Rect.fromLTRB(0, _table, w, height), _fill(wood))
      ..drawRect(
        Rect.fromLTRB(0, _table, w, _table + 1.2),
        _fill(mixed(wood, open ? lampWarm : light.sky.light, open ? .4 : .14)),
      );
    for (var i = 0; i < bays; i++) {
      _lamp(c, Offset(i * bay + 19, _table + 5));
    }
    // Somebody's book, left open.
    final x = bay * (bays > 2 ? 1.5 : .5) + 4;
    const y = _table + 8;
    c
      ..drawPath(
        Path()
          ..moveTo(x, y)
          ..quadraticBezierTo(x - 8, y - 5, x - 17, y - 2)
          ..lineTo(x - 19, y + 3)
          ..quadraticBezierTo(x - 8, y, x, y + 4)
          ..quadraticBezierTo(x + 8, y, x + 19, y + 3)
          ..lineTo(x + 17, y - 2)
          ..quadraticBezierTo(x + 8, y - 5, x, y)
          ..close(),
        _fill(open ? const Color(0xFFFFF4DD) : mixed(_dark, Colors.white, .3)),
      )
      ..drawRect(
        Rect.fromLTRB(x - .4, y, x + .4, y + 4),
        _fill(Colors.black.withValues(alpha: .25)),
      );
  }

  void _lamp(Canvas c, Offset foot) {
    final head = foot + const Offset(0, -26);
    const brass = Color(0xFFC59A52), green = Color(0xFF2C6B4F);
    const off = Color(0xFF14202F);
    final metal = _fill(open ? brass : mixed(brass, off, .5 + .15 * _night));
    if (open) {
      paintGlow(
        c,
        head + const Offset(0, 6),
        48,
        42,
        const Color(0xFFFFB866),
        .32 + .32 * _night,
      );
      paintGlow(c, foot, 42, 9, lampWarm, .5 + .3 * _night);
    }
    c
      ..drawRect(
        Rect.fromLTRB(foot.dx - .9, head.dy, foot.dx + .9, foot.dy),
        metal,
      )
      ..drawRRect(
        RRect.fromLTRBR(
          foot.dx - 7,
          foot.dy - 2,
          foot.dx + 7,
          foot.dy + 1,
          const Radius.circular(1.4),
        ),
        metal,
      )
      ..drawPath(
        Path()
          ..moveTo(head.dx - 14, head.dy + 5)
          ..quadraticBezierTo(head.dx - 13, head.dy - 6, head.dx, head.dy - 6)
          ..quadraticBezierTo(
            head.dx + 13,
            head.dy - 6,
            head.dx + 14,
            head.dy + 5,
          )
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(
            head + const Offset(0, -6),
            head + const Offset(0, 5),
            open
                ? [mixed(green, lampWarm, .22), mixed(green, lampWarm, .6)]
                : [
                    mixed(green, off, .35 + .3 * _night),
                    mixed(green, off, .5 + .2 * _night),
                  ],
          ),
      );
    if (open) {
      c.drawRRect(
        RRect.fromLTRBR(
          head.dx - 12,
          head.dy + 4.4,
          head.dx + 12,
          head.dy + 6,
          const Radius.circular(.8),
        ),
        _fill(const Color(0xFFFFF3D6)),
      );
    }
  }

  @override
  bool shouldRepaint(ReadingRoomPainter old) =>
      old.light != light || old.open != open || !listEquals(old.books, books);
}
