import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../art_cache.dart';
import '../scene_light.dart';
import 'poster_scene.dart';

/// A test: the desks are ready, and the clock shows when it begins.
class TestPoster extends PosterScene {
  const TestPoster(super.poster, {required super.dark});

  @override
  bool get light => true;

  @override
  void paint(Canvas c, double w, double m) {
    wall(c, w, dark ? const Color(0xFF8A5A30) : const Color(0xFFF1D092));
    c
      ..drawRect(
        Rect.fromLTRB(0, 96, w, posterHeight),
        fill(dark ? const Color(0xFF70472A) : const Color(0xFFCF9C62)),
      )
      ..drawRect(Rect.fromLTRB(0, 95, w, 97), fill(const Color(0xFFB37F4A)));
    if (poster.timed) {
      _clock(c, Offset(math.max(m + 28, 166), 51), 24);
    } else {
      // Nobody has said when, so there is a board without a word on it.
      const y = 36.0;
      c
        ..drawRect(Rect.fromLTRB(m - 11, y + 2, m + 51, y + 44), posterShadow)
        ..drawRect(
          Rect.fromLTRB(m - 13, y - 2, m + 51, y + 42),
          fill(const Color(0xFFA96C43)),
        )
        ..drawRect(
          Rect.fromLTRB(m - 10, y + 1, m + 48, y + 39),
          fill(const Color(0xFF2E5F57)),
        );
    }
    for (var x = m % 40 - 40; x < w + 30; x += 40) {
      _desk(c, x, 98, .74);
    }
    for (var x = m % 58 - 46; x < w + 40; x += 58) {
      _desk(c, x, 121, 1.08);
    }
  }
}

/// Something closes: the month, with that day marked on it.
class ClosingPoster extends PosterScene {
  const ClosingPoster(super.poster, {required super.dark});

  @override
  void paint(Canvas c, double w, double m) {
    wall(c, w, const Color(0xFF2C5690));
    // A form lies half under it.
    c
      ..save()
      ..translate(clear(m) + 54, 106)
      ..rotate(.20);
    const form = Rect.fromLTRB(-30, -44, 34, 60);
    c
      ..drawRect(form.shift(const Offset(1, 3)), posterShadow)
      ..drawRect(form, fill(const Color(0xFFDCE6EE)));
    for (var y = -34.0; y < 40; y += 7) {
      c.drawRect(
        Rect.fromLTRB(4, y, y % 3 == 0 ? 22 : 28, y + 1.6),
        Paint()..color = own(const Color(0xFF8AA3BC)),
      );
    }
    c.restore();

    c
      ..save()
      ..translate(clear(m) + 17, 99)
      ..rotate(-.085);
    const sheet = Rect.fromLTRB(-47, -41, 47, 46);
    c
      ..drawRRect(
        RRect.fromRectAndRadius(
          sheet.shift(const Offset(1, 3.4)),
          const Radius.circular(3),
        ),
        Paint()..color = Colors.black.withValues(alpha: .26),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(sheet, const Radius.circular(3)),
        fill(const Color(0xFFFFFAEE)),
      )
      ..drawPath(
        Path()..addRRect(
          RRect.fromRectAndCorners(
            const Rect.fromLTRB(-47, -41, 47, -26),
            topLeft: const Radius.circular(3),
            topRight: const Radius.circular(3),
          ),
        ),
        fill(const Color(0xFFC8533F)),
      );
    for (var x = -36.0; x <= 36; x += 12) {
      c
        ..drawCircle(Offset(x, -37), 1.9, fill(const Color(0xFF7E2F28)))
        ..drawRRect(
          RRect.fromLTRBR(
            x - .9,
            -45,
            x + .9,
            -36.6,
            const Radius.circular(.9),
          ),
          fill(const Color(0xFFE6EDF2)),
        );
    }
    final first = DateTime.utc(at.year, at.month);
    final days = DateTime.utc(at.year, at.month + 1, 0).day;
    for (var day = 1; day <= days; day++) {
      final place = day + first.weekday - 2;
      final box = Offset(-36 + place % 7 * 12.0, -17 + place ~/ 7 * 11.2);
      final marked = day == at.day;
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: box, width: 8.4, height: 7.4),
          const Radius.circular(1.6),
        ),
        fill(
          marked
              ? const Color(0xFFF2A93B)
              : day < at.day
              ? const Color(0xFFC3D2DF)
              : const Color(0xFFEDE4D2),
        ),
      );
      if (!marked) continue;
      c.drawPath(
        Path()
          ..addArc(
            Rect.fromCenter(center: box, width: 19, height: 16),
            -2.2,
            math.pi * 2 - .3,
          )
          ..lineTo(box.dx - 1, box.dy - 10.6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = own(const Color(0xFFC8533F)),
      );
    }
    c.restore();
    // The pen that marked it.
    c
      ..save()
      ..translate(clear(m) + 56, 124)
      ..rotate(.62);
    c
      ..drawRRect(
        RRect.fromLTRBR(-2, -30, 6, 38, const Radius.circular(3)),
        posterShadow,
      )
      ..drawRRect(
        RRect.fromLTRBR(-3.6, -32, 3.6, 38, const Radius.circular(3)),
        fill(const Color(0xFFF2A93B)),
      )
      ..drawRect(
        const Rect.fromLTRB(-3.6, -20, 3.6, -16),
        fill(const Color(0xFFFFF5DE)),
      )
      ..drawPath(
        Path()..addPolygon(const [
          Offset(-3.2, -31),
          Offset(3.2, -31),
          Offset(0, -39),
        ], true),
        fill(const Color(0xFF24344A)),
      )
      ..restore();
  }
}

/// A fair: stalls under paper flags. It may be in a hall, so there is no sky.
class FairPoster extends PosterScene {
  const FairPoster(super.poster, {required super.dark});

  @override
  bool get light => true;

  @override
  void paint(Canvas c, double w, double m) {
    wall(c, w, dark ? const Color(0xFF2F6485) : const Color(0xFF9CCBE2));
    c
      ..drawCircle(
        Offset(m + 8, 108),
        74,
        Paint()..color = Colors.white.withValues(alpha: dark ? .05 : .22),
      )
      ..drawRect(
        Rect.fromLTRB(0, 137, w, posterHeight),
        fill(dark ? const Color(0xFF234F6B) : const Color(0xFF6FA5BF)),
      );
    // The flags, hung from the upper right.
    const pigments = [
      Color(0xFFC8533F),
      Color(0xFFF2B544),
      Color(0xFF2C6B62),
      Color(0xFFFFF5DE),
      Color(0xFF7B4F8C),
    ];
    for (final (a, b, sag, count) in [
      (
        Offset(math.max(154, w * .62), -5),
        Offset(w + 12, 34),
        11.0,
        ((w + 12 - math.max(154, w * .62)) / 14).round(),
      ),
    ]) {
      Offset at(double t) =>
          Offset.lerp(a, b, t)! + Offset(0, 4 * sag * t * (1 - t));
      final rope = Path()..moveTo(a.dx, a.dy);
      for (var i = 1; i <= 24; i++) {
        rope.lineTo(at(i / 24).dx, at(i / 24).dy);
      }
      c.drawPath(
        rope,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = own(const Color(0xFF35566B)),
      );
      for (var i = 0; i < count; i++) {
        final l = at((i + .12) / count), r = at((i + .88) / count);
        c.drawPath(
          Path()..addPolygon([l, r, (l + r) / 2 + const Offset(0, 12)], true),
          fill(pigments[i % pigments.length]),
        );
      }
    }
    for (final (i, x) in [m - 148.0, m - 74, m, m + 74].indexed) {
      if (x > -40 && x < w + 40) _stall(c, x, i);
    }
  }

  void _stall(Canvas c, double x, int i) {
    final color = const [
      Color(0xFF7B4F8C),
      Color(0xFF2C6B62),
      Color(0xFFC8533F),
      Color(0xFF2C5690),
    ][i % 4];
    const half = 31.0, top = 74.0, low = 90.0;
    final post = fill(const Color(0xFF7A5238));
    c
      ..drawRect(Rect.fromLTRB(x - half + 3, top, x - half + 5.4, 146), post)
      ..drawRect(Rect.fromLTRB(x + half - 5.4, top, x + half - 3, 146), post)
      // A board at the back, with what they do.
      ..drawRRect(
        RRect.fromLTRBR(x - 19, 93, x + 19, 118, const Radius.circular(2)),
        fill(const Color(0xFFFFF8E8)),
      );
    final ink = fill(color);
    switch (i % 4) {
      case 0:
        for (final (at, high) in const [
          (-9.0, 7.0),
          (-2.0, 11.0),
          (5.0, 16.0),
        ]) {
          c.drawRect(Rect.fromLTRB(x + at, 114 - high, x + at + 5, 114), ink);
        }
      case 1:
        c
          ..drawOval(
            Rect.fromCenter(center: Offset(x + 4, 102), width: 13, height: 8),
            ink,
          )
          ..drawOval(
            Rect.fromCenter(center: Offset(x - 5, 106), width: 10, height: 6),
            ink,
          )
          ..drawRect(Rect.fromLTRB(x - .7, 102, x + .7, 115), ink);
      case 2:
        for (var spoke = 0; spoke < 8; spoke++) {
          c
            ..save()
            ..translate(x, 105.5)
            ..rotate(spoke * math.pi / 4)
            ..drawRect(const Rect.fromLTRB(-1.7, -9.4, 1.7, -5), ink)
            ..restore();
        }
        c
          ..drawCircle(Offset(x, 105.5), 6.8, ink)
          ..drawCircle(Offset(x, 105.5), 2.7, fill(const Color(0xFFFFF8E8)));
      default:
        c
          ..drawRect(Rect.fromLTRB(x - 2.2, 97, x + 2.2, 114), ink)
          ..drawRect(Rect.fromLTRB(x - 8.5, 103.3, x + 8.5, 107.7), ink);
    }
    // The counter, with leaflets.
    c
      ..drawRect(Rect.fromLTRB(x - half, 122, x + half, 146), ink)
      ..drawRect(
        Rect.fromLTRB(x - half, 122, x + half, 125),
        fill(mixed(color, Colors.white, .28)),
      );
    for (final (at, high, paper) in const [
      (-22.0, 4.0, Color(0xFFFFFCF3)),
      (-9.0, 6.0, Color(0xFFF7E3B5)),
      (11.0, 5.0, Color(0xFFFFFCF3)),
    ]) {
      c.drawRect(
        Rect.fromLTRB(x + at, 122 - high, x + at + 10, 122),
        fill(paper),
      );
    }
    // The roof, in stripes that end round.
    const stripes = 6;
    const wide = (half + 4) * 2 / stripes;
    c.drawRect(
      Rect.fromLTRB(x - half - 3, low - 1, x + half + 3, low + 6),
      Paint()..color = Colors.black.withValues(alpha: .10),
    );
    for (var stripe = 0; stripe < stripes; stripe++) {
      final l = x - half - 4 + stripe * wide;
      final inner = x + (l - x) * .84;
      c.drawPath(
        Path()
          ..moveTo(inner, top)
          ..lineTo(inner + wide * .84, top)
          ..lineTo(l + wide, low)
          ..arcToPoint(Offset(l, low), radius: const Radius.circular(wide / 2))
          ..close(),
        stripe.isEven ? ink : fill(const Color(0xFFFFF5DE)),
      );
    }
  }
}

/// An exam: the great hall in the morning, one desk for each. The clock is
/// only there when UCT has published the hour.
class ExamPoster extends PosterScene {
  const ExamPoster(super.poster, {required super.dark, this.outdoors});

  /// What is behind the windows, instead of a clear morning.
  final SceneLight? outdoors;

  @override
  bool get light => true;

  Color get _wall => dark ? const Color(0xFF2F5A52) : const Color(0xFFCBDFD0);

  /// The wall at its top, to paint on above it.
  Color get above => wallTop(_wall);

  @override
  void paint(Canvas c, double w, double m) {
    wall(c, w, _wall);
    const foot = 101.0;
    c
      ..drawRect(
        Rect.fromLTRB(0, foot, w, posterHeight),
        fill(dark ? const Color(0xFF6A4A33) : const Color(0xFFD0A06A)),
      )
      ..drawRect(
        Rect.fromLTRB(0, foot - 4, w, foot),
        fill(dark ? const Color(0xFF24463F) : const Color(0xFF8FB3A0)),
      );
    // The boards run towards the far wall.
    final boards = Path();
    for (var i = -14; i <= 14; i++) {
      boards
        ..moveTo(m + i * 14, foot)
        ..lineTo(m + i * 38, posterHeight);
    }
    c.drawPath(
      boards,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .9
        ..color = const Color(0xFF6B4524).withValues(alpha: .3),
    );
    for (final x in [for (var i = 0; i < 4; i++) clear(m) + 13 + i * 32]) {
      _window(c, x, foot);
    }
    if (poster.timed) {
      _clock(c, Offset(clear(m) - 20, 50), 16);
    }
    for (final (y, size, gap) in const [
      (107.0, .5, 25.0),
      (119.0, .8, 41.0),
      (136.0, 1.24, 65.0),
    ]) {
      final first = -((m + 30) / gap).ceil();
      for (var i = first; m + i * gap < w + 30; i++) {
        _desk(c, m + i * gap, y, size);
      }
    }
  }

  void _window(Canvas c, double x, double foot) {
    Path arch(double grow) => Path()
      ..moveTo(x - 10 - grow, 88 + grow)
      ..lineTo(x - 10 - grow, 46)
      ..arcToPoint(
        Offset(x + 10 + grow, 46),
        radius: Radius.circular(10 + grow),
      )
      ..lineTo(x + 10 + grow, 88 + grow)
      ..close();
    c
      ..drawPath(
        arch(2.6),
        fill(dark ? const Color(0xFF87A79C) : const Color(0xFFFFFCF4)),
      )
      ..drawPath(
        arch(0),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, 36),
            const Offset(0, 88),
            outdoors != null
                ? [outdoors!.sky.mid, outdoors!.sky.bottom]
                : dark
                ? const [Color(0xFF6E8FB4), Color(0xFFE6B48C)]
                : const [Color(0xFF9CCBE6), Color(0xFFFFEFCB)],
          ),
      );
    final bars = line(
      dark ? const Color(0xFF87A79C) : const Color(0xFFFFFCF4),
      1.5,
    );
    c
      ..drawLine(Offset(x, 37), Offset(x, 88), bars)
      ..drawLine(Offset(x - 10, 56), Offset(x + 10, 56), bars)
      ..drawLine(Offset(x - 10, 72), Offset(x + 10, 72), bars);
    // It falls into the room.
    shape(
      c,
      [
        Offset(x - 10, foot),
        Offset(x + 10, foot),
        Offset(x - 20, posterHeight),
        Offset(x - 52, posterHeight),
      ],
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(x, foot),
          Offset(x - 34, posterHeight),
          [
            const Color(0xFFFFF3D0).withValues(
              alpha: (dark ? .2 : .5) * (1 - (outdoors?.lamps ?? 0)),
            ),
            const Color(0xFFFFF3D0).withValues(alpha: 0),
          ],
        ),
    );
  }
}

/// The hall of [ExamPoster] as the head of a page, at this minute: the sky of
/// now behind its windows, and a clock that is right.
class ExamHallPainter extends CustomPainter {
  const ExamHallPainter({
    required this.now,
    required this.outdoors,
    required this.dark,
    required this.scale,
    required this.clock,
  });

  final DateTime now;
  final SceneLight outdoors;
  final bool dark;

  /// How large the hall is painted. The wall goes on over it.
  final double scale;

  /// Where the clock hangs, from the upper right corner.
  final Offset clock;

  static final _hall = PictureCache<(SceneLight, bool, double, Size)>(2);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final poster = Poster(PosterKind.exam, at: now, timed: true);
    final scene = ExamPoster(
      Poster(PosterKind.exam, at: now),
      dark: dark,
      outdoors: outdoors,
    );
    canvas
      ..clipRect(Offset.zero & size)
      ..drawColor(scene.above, BlendMode.src)
      ..drawPicture(
        _hall.of((outdoors, dark, scale, size), (c) {
          final w = size.width / scale;
          c
            ..translate(0, size.height - posterHeight * scale)
            ..scale(scale);
          scene.paint(c, w, w * .68);
        }),
      );
    ExamPoster(
      poster,
      dark: dark,
    )._clock(canvas, Offset(size.width - clock.dx, clock.dy), 28);
  }

  @override
  bool shouldRepaint(ExamHallPainter old) =>
      old.now != now ||
      old.outdoors != outdoors ||
      old.dark != dark ||
      old.scale != scale ||
      old.clock != clock;
}

/// What stands in every room where something is written.
extension on PosterScene {
  /// It shows the hour at which it begins.
  void _clock(Canvas c, Offset center, double far) {
    c
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(far / 27);
    const hub = Offset.zero;
    c
      ..drawCircle(hub + const Offset(0, 2.2), 27, posterShadow)
      ..drawCircle(hub, 27, fill(const Color(0xFF24405F)))
      ..drawCircle(hub, 23, fill(const Color(0xFFFFFAEE)));
    final tick = Paint()
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..color = own(const Color(0xFF24405F));
    Offset hand(double turn, double far) =>
        hub + Offset(math.sin(turn), -math.cos(turn)) * far;
    for (var i = 0; i < 12; i++) {
      final turn = i * math.pi / 6;
      c.drawLine(hand(turn, i % 3 == 0 ? 16.5 : 18.6), hand(turn, 20.2), tick);
    }
    final minutes = at.minute / 60;
    c
      ..drawLine(
        hub,
        hand((at.hour % 12 + minutes) * math.pi / 6, 11),
        Paint()
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = own(const Color(0xFF24405F)),
      )
      ..drawLine(
        hub,
        hand(minutes * 2 * math.pi, 16.4),
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = own(const Color(0xFFC8533F)),
      )
      ..drawCircle(hub, 2.2, fill(const Color(0xFFC8533F)));
    c.restore();
  }

  void _desk(Canvas c, double x, double y, double s) {
    Path shape(List<(double, double)> points) => Path()
      ..addPolygon([
        for (final (dx, dy) in points) Offset(x + dx * s, y + dy * s),
      ], true);
    c
      ..drawRRect(
        RRect.fromLTRBR(
          x - 9 * s,
          y - 12 * s,
          x + 9 * s,
          y + 2 * s,
          Radius.circular(3 * s),
        ),
        fill(const Color(0xFF3F6E8F)),
      )
      ..drawPath(
        shape(const [(-17, 8), (-15.4, 8), (-16.4, 29), (-18, 29)]),
        fill(const Color(0xFF5B4335)),
      )
      ..drawPath(
        shape(const [(15.4, 8), (17, 8), (18, 29), (16.4, 29)]),
        fill(const Color(0xFF5B4335)),
      )
      ..drawPath(
        shape(const [(-17, 0), (17, 0), (20.5, 8), (-20.5, 8)]),
        fill(const Color(0xFFEBC28C)),
      )
      ..drawPath(
        shape(const [(-20.5, 8), (20.5, 8), (20.5, 10.6), (-20.5, 10.6)]),
        fill(const Color(0xFF9A6A3F)),
      )
      ..drawPath(
        shape(const [(-7, 1.4), (5.4, 1.4), (7, 6.8), (-7.6, 6.8)]),
        fill(const Color(0xFFFFFCF3)),
      )
      ..drawLine(
        Offset(x + 9.6 * s, y + 2 * s),
        Offset(x + 13 * s, y + 6.2 * s),
        Paint()
          ..strokeWidth = 1.3 * s
          ..strokeCap = StrokeCap.round
          ..color = own(const Color(0xFFC8533F)),
      );
  }
}
