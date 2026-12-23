import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../scene_light.dart';
import 'poster_scene.dart';

/// A talk: the light is on, the lectern waits.
class TalkPoster extends PosterScene {
  const TalkPoster(super.poster, {required super.dark});

  @override
  void paint(Canvas c, double w, double m) {
    const plum = Color(0xFF6A3450);
    wall(c, w, plum);
    final fold = Paint()..color = Colors.black.withValues(alpha: .07);
    for (var x = 5.0; x < w; x += 16) {
      c.drawRect(Rect.fromLTRB(x, 0, x + 6, 116), fold);
    }
    c
      ..drawRect(
        Rect.fromLTRB(0, 114, w, posterHeight),
        fill(const Color(0xFF8A5547)),
      )
      ..drawRect(
        Rect.fromLTRB(0, 114, w, 115.4),
        fill(const Color(0xFFB27A5C)),
      );
    // The light falls in from the upper right.
    final lamp = Offset(m + 40, -4);
    c.drawPath(
      Path()..addPolygon([
        lamp + const Offset(-6, 0),
        lamp + const Offset(6, 3),
        Offset(m + 40, 121),
        Offset(m - 42, 121),
      ], true),
      Paint()
        ..shader = ui.Gradient.linear(lamp, Offset(m, 121), [
          lampNear.withValues(alpha: .62),
          lampWarm.withValues(alpha: .20),
        ]),
    );
    c.drawOval(
      Rect.fromCenter(center: Offset(m - 1, 121), width: 82, height: 11),
      Paint()..color = lampNear.withValues(alpha: .55),
    );
    // The lectern, and somebody's pages on it.
    c
      ..drawPath(
        Path()..addPolygon([
          Offset(m - 15, 77),
          Offset(m + 15, 75),
          Offset(m + 11, 120),
          Offset(m - 11, 120),
        ], true),
        fill(const Color(0xFFA96C43)),
      )
      ..drawPath(
        Path()..addPolygon([
          Offset(m + 5, 75.6),
          Offset(m + 15, 75),
          Offset(m + 11, 120),
          Offset(m + 4, 120),
        ], true),
        fill(const Color(0xFFCB8C58)),
      )
      ..drawRect(
        Rect.fromLTRB(m - 14, 118, m + 14, 121),
        fill(const Color(0xFF7A4A30)),
      )
      ..drawPath(
        Path()..addPolygon([
          Offset(m - 13, 68),
          Offset(m + 1, 66.6),
          Offset(m + 14, 65),
          Offset(m + 16, 71),
          Offset(m - 12, 74),
        ], true),
        lit(const Color(0xFFFFF7E6)),
      )
      ..drawPath(
        Path()..addPolygon([
          Offset(m - 20, 73.6),
          Offset(m + 19, 69),
          Offset(m + 20.4, 73.4),
          Offset(m - 18.6, 78.4),
        ], true),
        fill(const Color(0xFF7A4A30)),
      )
      ..drawPath(
        Path()
          ..moveTo(m + 12, 70)
          ..quadraticBezierTo(m + 16, 56, m + 5, 52.6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round
          ..color = own(const Color(0xFF2A1C28)),
      )
      ..drawOval(
        Rect.fromCenter(center: Offset(m + 3, 52), width: 7.4, height: 5.2),
        fill(const Color(0xFF2A1C28)),
      );
    // A chair for the next one who speaks.
    final x = m + 43;
    c
      ..drawRRect(
        RRect.fromLTRBR(x - 8, 88, x + 9, 107, const Radius.circular(4)),
        fill(const Color(0xFFE0A04C)),
      )
      ..drawRRect(
        RRect.fromLTRBR(x - 10, 104, x + 11, 110, const Radius.circular(2.5)),
        fill(const Color(0xFFC98536)),
      )
      ..drawRect(
        Rect.fromLTRB(x - 8, 110, x - 6.6, 121),
        fill(const Color(0xFF3D2430)),
      )
      ..drawRect(
        Rect.fromLTRB(x + 7.6, 110, x + 9, 121),
        fill(const Color(0xFF3D2430)),
      );
    // Rows of seats, with the light of the stage on their edge.
    for (final (y, wide, gap, start, color) in const [
      (129.0, 21.0, 26.0, 4.0, Color(0xFF4A2338)),
      (139.0, 25.0, 31.0, -12.0, Color(0xFF351727)),
    ]) {
      final backs = Path(), rims = Path();
      for (var x = start; x < w; x += gap) {
        backs.addRRect(
          RRect.fromLTRBR(x, y, x + wide, y + 30, const Radius.circular(6)),
        );
        rims
          ..moveTo(x + .8, y + 6)
          ..arcToPoint(
            Offset(x + 6, y + .8),
            radius: const Radius.circular(5.4),
          )
          ..lineTo(x + wide - 6, y + .8)
          ..arcToPoint(
            Offset(x + wide - .8, y + 6),
            radius: const Radius.circular(5.4),
          );
      }
      c
        ..drawPath(backs, fill(color))
        ..drawPath(
          rims,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1
            ..color = const Color(0xFFE7A06F).withValues(alpha: .55),
        );
    }
  }
}

/// A concert: a piano in the light, between the curtains.
class ConcertPoster extends PosterScene {
  const ConcertPoster(super.poster, {required super.dark});

  @override
  void paint(Canvas c, double w, double m) {
    c
      ..drawRect(
        Rect.fromLTRB(0, 0, w, posterHeight),
        fill(const Color(0xFF33254F)),
      )
      ..drawRect(
        Rect.fromLTRB(0, 118, w, posterHeight),
        fill(const Color(0xFF7D4A3C)),
      )
      ..drawRect(
        Rect.fromLTRB(0, 118, w, 119.4),
        fill(const Color(0xFFB57656)),
      );
    paintGlow(c, Offset(m, 92), 92, 66, const Color(0xFFD48BC0), .5);
    for (final (from, to, color, strength) in [
      (m - 52.0, m - 14.0, const Color(0xFF9FC2FF), .34),
      (m + 46.0, m + 10.0, lampNear, .5),
    ]) {
      c.drawPath(
        Path()..addPolygon([
          Offset(from - 4, -4),
          Offset(from + 4, -4),
          Offset(to + 34, 124),
          Offset(to - 34, 124),
        ], true),
        Paint()
          ..shader = ui.Gradient.linear(Offset(from, 5), Offset(to, 124), [
            color.withValues(alpha: strength),
            color.withValues(alpha: strength * .28),
          ]),
      );
    }
    c.drawOval(
      Rect.fromCenter(center: Offset(m, 126), width: 116, height: 13),
      Paint()..color = lampNear.withValues(alpha: .34),
    );
    const black = Color(0xFF121829);
    final body = lit(black);
    // The lid first, then the body with its curved side.
    c
      ..drawPath(
        Path()
          ..moveTo(m - 24, 86)
          ..lineTo(m + 21, 54)
          ..quadraticBezierTo(m + 39, 47, m + 45, 62)
          ..quadraticBezierTo(m + 46, 74, m + 40, 86)
          ..close(),
        body,
      )
      ..drawPath(
        Path()
          ..moveTo(m - 16, 84.6)
          ..lineTo(m + 22, 57.6)
          ..quadraticBezierTo(m + 37, 52, m + 41.6, 64)
          ..quadraticBezierTo(m + 42.6, 75, m + 37, 84.6)
          ..close(),
        lit(const Color(0xFF7A4F2F)),
      )
      ..drawPath(
        Path()
          ..moveTo(m + 2, 84.6)
          ..lineTo(m + 26, 60)
          ..lineTo(m + 33, 58.6)
          ..lineTo(m + 12, 84.6)
          ..close(),
        Paint()..color = const Color(0xFFD79A5C).withValues(alpha: .55),
      )
      ..drawLine(
        Offset(m + 16, 85),
        Offset(m + 23, 60),
        Paint()
          ..strokeWidth = 1.2
          ..color = black,
      )
      ..drawPath(
        Path()
          ..moveTo(m - 41, 91)
          ..lineTo(m - 30, 91)
          ..lineTo(m - 27, 84.6)
          ..lineTo(m + 41, 84.6)
          ..quadraticBezierTo(m + 45, 85, m + 45, 90)
          ..lineTo(m + 44, 99)
          ..lineTo(m - 41, 99)
          ..close(),
        body,
      )
      ..drawRect(
        Rect.fromLTRB(m - 41, 89.4, m - 29, 91.4),
        lit(const Color(0xFFFFF8E8)),
      )
      ..drawRect(
        Rect.fromLTRB(m - 27, 84.4, m + 42, 85.6),
        Paint()..color = const Color(0xFFFFE2B0).withValues(alpha: .7),
      );
    for (final x in [m - 34.0, m + 14, m + 37]) {
      c
        ..drawPath(
          Path()..addPolygon([
            Offset(x - 2.6, 99),
            Offset(x + 2.6, 99),
            Offset(x + 1.2, 124),
            Offset(x - 1.2, 124),
          ], true),
          body,
        )
        ..drawCircle(Offset(x, 125), 1.6, lit(const Color(0xFFC99A4E)));
    }
    // The music, and a stool.
    c
      ..drawPath(
        Path()..addPolygon([
          Offset(m - 25, 84),
          Offset(m - 19, 72),
          Offset(m - 11, 72),
          Offset(m - 15, 84),
        ], true),
        lit(const Color(0xFFFFF8E8)),
      )
      ..drawRRect(
        RRect.fromLTRBR(m - 62, 103, m - 46, 108, const Radius.circular(2.2)),
        lit(const Color(0xFF9A3C44)),
      )
      ..drawRect(Rect.fromLTRB(m - 60, 108, m - 58.6, 125), body)
      ..drawRect(Rect.fromLTRB(m - 49.4, 108, m - 48, 125), body);
    // Curtains.
    for (final right in const [false, true]) {
      c.save();
      if (right) {
        c
          ..translate(w, 0)
          ..scale(-1, 1);
      }
      final wide = right ? w * .13 : w * .17;
      final cloth = Path()
        ..moveTo(0, 0)
        ..lineTo(wide * 1.5, 0)
        ..quadraticBezierTo(wide * 1.25, 60, wide * .55, 88)
        ..quadraticBezierTo(wide * .85, 112, wide * .8, 128)
        ..lineTo(0, 128)
        ..close();
      c
        ..drawPath(cloth.shift(const Offset(2.4, 1)), posterShadow)
        ..drawPath(cloth, fill(const Color(0xFF9A3440)))
        ..clipPath(cloth);
      final fold = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..color = Colors.black.withValues(alpha: .16);
      for (var i = 0; i < 5; i++) {
        final x = wide * (1.36 - i * .3);
        c.drawPath(
          Path()
            ..moveTo(x, -2)
            ..quadraticBezierTo(x * .82, 58, x * .38, 88)
            ..quadraticBezierTo(x * .56, 110, x * .54, 130),
          fold,
        );
      }
      c
        ..drawRect(
          Rect.fromLTRB(0, 86, wide * .7, 89.6),
          lit(const Color(0xFFE3AE55)),
        )
        ..restore();
    }
  }
}

/// A course: laptops on a table to work at.
class WorkbenchPoster extends PosterScene {
  const WorkbenchPoster(super.poster, {required super.dark});

  @override
  void paint(Canvas c, double w, double m) {
    wall(c, w, const Color(0xFF2E6B62));
    c.drawRect(
      Rect.fromLTRB(0, 128, w, posterHeight),
      fill(const Color(0xFF1F4A47)),
    );
    // Notes on the wall.
    final random = math.Random(5);
    const notes = [
      Color(0xFFF2B544),
      Color(0xFFF7E3B5),
      Color(0xFFE08A6A),
      Color(0xFF9CCBB2),
      Color(0xFFF7E3B5),
      Color(0xFFA9C6E8),
      Color(0xFFF2B544),
    ];
    for (var i = 0; i < 7; i++) {
      c
        ..save()
        ..translate(
          m + 11 + (i % 4) * 16.5 + (i > 3 ? 5 : 0),
          38 + (i ~/ 4) * 17,
        )
        ..rotate((random.nextDouble() - .5) * .22);
      const note = Rect.fromLTRB(-6, -6, 6, 6);
      c
        ..drawRect(note.shift(const Offset(.6, 1.4)), posterShadow)
        ..drawRect(note, fill(notes[i]))
        ..drawRect(
          const Rect.fromLTRB(-3.6, -2, 3.6, -1),
          Paint()..color = const Color(0x33203040),
        )
        ..drawRect(
          const Rect.fromLTRB(-3.6, 1, 1.4, 2),
          Paint()..color = const Color(0x33203040),
        )
        ..restore();
    }
    // Two lamps over the table.
    for (final x in [m - 33.0, m + 38]) {
      final y = x < m ? 52.0 : 60.0;
      paintGlow(
        c,
        Offset(x, y + 24),
        x < m ? 40 : 48,
        38,
        lampWarm,
        x < m ? .18 : .44,
      );
      c
        ..drawRect(
          Rect.fromLTRB(x - .5, 0, x + .5, y - 8),
          fill(const Color(0xFF12302F)),
        )
        ..drawPath(
          Path()
            ..moveTo(x - 12, y)
            ..quadraticBezierTo(x - 11, y - 10, x, y - 10)
            ..quadraticBezierTo(x + 11, y - 10, x + 12, y)
            ..close(),
          fill(const Color(0xFFE4A23E)),
        )
        ..drawOval(
          Rect.fromCenter(center: Offset(x, y), width: 20, height: 3),
          lit(const Color(0xFFFFF1CF)),
        );
    }
    // Stools, then the table.
    for (final x in [m - 46.0, m - 8, m + 34]) {
      c
        ..drawRect(
          Rect.fromLTRB(x - 6, 131, x - 4.8, 149),
          fill(const Color(0xFF14302F)),
        )
        ..drawRect(
          Rect.fromLTRB(x + 4.8, 131, x + 6, 149),
          fill(const Color(0xFF14302F)),
        )
        ..drawRRect(
          RRect.fromLTRBR(x - 9, 128, x + 9, 132, const Radius.circular(2)),
          fill(const Color(0xFFD98F62)),
        );
    }
    final l = m - 74;
    c
      ..drawRect(
        Rect.fromLTRB(l + 6, 116, l + 9, 149),
        fill(const Color(0xFF6B4632)),
      )
      ..drawRect(
        Rect.fromLTRB(l, 110, w + 4, 117),
        fill(const Color(0xFFB9794D)),
      )
      ..drawRect(
        Rect.fromLTRB(l, 110, w + 4, 112),
        fill(const Color(0xFFE2AC79)),
      );
    // One laptop to us, one away from us.
    final x = m - 24;
    c
      ..drawRRect(
        RRect.fromLTRBR(x - 27, 73, x + 27, 108, const Radius.circular(3)),
        fill(const Color(0xFF1A2A3D)),
      )
      ..drawRect(
        Rect.fromLTRB(x - 24, 76, x + 24, 105),
        lit(const Color(0xFF23415F)),
      );
    const code = [
      (0, 14.0, Color(0xFFF2B544)),
      (1, 22.0, Color(0xFFBFD8EE)),
      (1, 16.0, Color(0xFF9CCBB2)),
      (2, 13.0, Color(0xFFE99A7C)),
      (1, 25.0, Color(0xFFBFD8EE)),
      (0, 9.0, Color(0xFFF2B544)),
    ];
    for (final (i, (indent, long, color)) in code.indexed) {
      c.drawRRect(
        RRect.fromLTRBR(
          x - 20 + indent * 5,
          79.6 + i * 4,
          x - 20 + indent * 5 + long,
          81.4 + i * 4,
          const Radius.circular(1),
        ),
        lit(color),
      );
    }
    c.drawPath(
      Path()..addPolygon([
        Offset(x - 28, 107.6),
        Offset(x + 28, 107.6),
        Offset(x + 32, 111),
        Offset(x - 32, 111),
      ], true),
      fill(const Color(0xFFC9D3DA)),
    );
    final y = m + 42;
    c
      ..drawRRect(
        RRect.fromLTRBR(y - 22, 79, y + 22, 109, const Radius.circular(3)),
        fill(const Color(0xFFD7DEE2)),
      )
      ..drawRect(
        Rect.fromLTRB(y - 24, 108, y + 24, 110.6),
        fill(const Color(0xFFA9B6BE)),
      )
      ..drawCircle(Offset(y, 93), 3.4, fill(const Color(0xFF8FA3AE)));
    // A mug between them.
    c
      ..drawRRect(
        RRect.fromLTRBR(
          m + 8,
          101,
          m + 15.4,
          110.4,
          const Radius.circular(1.6),
        ),
        fill(const Color(0xFFE08A6A)),
      )
      ..drawArc(
        Rect.fromCenter(center: Offset(m + 16, 105.4), width: 5, height: 5.4),
        -math.pi / 2,
        math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = own(const Color(0xFFE08A6A)),
      );
  }
}

/// A course: somebody's notes, from above.
class NotebookPoster extends PosterScene {
  const NotebookPoster(super.poster, {required super.dark});

  @override
  void paint(Canvas c, double w, double m) {
    wall(c, w, const Color(0xFFA04A31));
    // The grain of the table.
    final random = math.Random(2);
    final grain = Path();
    for (var y = 9.0; y < posterHeight; y += 15) {
      final bow = (random.nextDouble() - .5) * 7;
      grain
        ..moveTo(0, y)
        ..cubicTo(w * .3, y + bow, w * .7, y - bow, w, y + bow * .5);
    }
    c.drawPath(
      grain,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.black.withValues(alpha: .07),
    );

    _ruler(c, clear(m) - 78);

    // The notebook lies open.
    c
      ..save()
      ..translate(clear(m) + 7, 99)
      ..rotate(-.1)
      ..drawRRect(
        RRect.fromLTRBR(-46, -33, 49, 40, const Radius.circular(4)),
        Paint()..color = Colors.black.withValues(alpha: .24),
      )
      ..drawRRect(
        RRect.fromLTRBR(-48, -37, 48, 37, const Radius.circular(4)),
        fill(const Color(0xFF24405F)),
      )
      ..drawRRect(
        RRect.fromLTRBR(-45, -35, 0, 35, const Radius.circular(2)),
        fill(const Color(0xFFFBF3E2)),
      )
      ..drawRRect(
        RRect.fromLTRBR(0, -35, 45, 35, const Radius.circular(2)),
        fill(const Color(0xFFFFFAEE)),
      )
      ..drawRect(
        const Rect.fromLTRB(-7, -35, 0, 35),
        Paint()..color = const Color(0x16402810),
      );
    final words = Path();
    for (var i = 0; i < 9; i++) {
      final y = -26 + i * 6.6;
      words
        ..moveTo(-39, y)
        ..lineTo(i % 3 == 2 ? -21 : -10 - i % 2 * 5, y);
    }
    for (var i = 0; i < 3; i++) {
      words
        ..moveTo(8, 14 + i * 6.6)
        ..lineTo(i == 2 ? 24 : 38, 14 + i * 6.6);
    }
    c
      ..drawPath(words, line(const Color(0xFF9FB0BE), 1.6))
      ..drawRect(
        const Rect.fromLTRB(-39, -14.6, -17, -10.4),
        Paint()..color = const Color(0xFFF2B544).withValues(alpha: .55),
      );
    // A curve somebody drew, between its two axes.
    c
      ..drawPath(
        Path()
          ..moveTo(9, -27)
          ..lineTo(9, 5)
          ..lineTo(39, 5),
        line(const Color(0xFF24405F), 1.3),
      )
      ..drawPath(
        Path()
          ..moveTo(11, 2)
          ..cubicTo(20, 1, 22, -18, 37, -23),
        line(const Color(0xFFC8533F), 1.9),
      );
    for (var y = -31.0; y <= 31; y += 6.2) {
      c.drawLine(
        Offset(-3, y),
        Offset(3, y),
        line(const Color(0xFFCBD3D8), 1.7),
      );
    }
    c.restore();

    // The pencil across the corner.
    c
      ..save()
      ..translate(clear(m) + 47, 118)
      ..rotate(.72)
      ..drawRect(const Rect.fromLTRB(-1, -24, 6.4, 28), posterShadow)
      ..drawRect(
        const Rect.fromLTRB(-3, -26, 3, 24),
        fill(const Color(0xFF2C8074)),
      )
      ..drawRect(
        const Rect.fromLTRB(-3, 20, 3, 24),
        fill(const Color(0xFFE6EDF2)),
      )
      ..drawRRect(
        RRect.fromLTRBR(-3, 24, 3, 30, const Radius.circular(2)),
        fill(const Color(0xFFE98D99)),
      );
    shape(c, const [
      Offset(-3, -26),
      Offset(3, -26),
      Offset(0, -35),
    ], fill(const Color(0xFFF3D9AE)));
    shape(c, const [
      Offset(-1.1, -31.6),
      Offset(1.1, -31.6),
      Offset(0, -35),
    ], fill(const Color(0xFF24344A)));
    c.restore();

    _cup(c, Offset(math.max(m + 46, w - 25), 42));
  }

  void _ruler(Canvas c, double x) {
    c
      ..save()
      ..translate(x, 122)
      ..rotate(-.38)
      ..drawRect(const Rect.fromLTRB(-29, -3, 31, 9), posterShadow)
      ..drawRect(
        const Rect.fromLTRB(-30, -5, 30, 6.6),
        fill(const Color(0xFFF2B544)),
      );
    final marks = Path();
    for (var i = 0; i < 14; i++) {
      final x = -26 + i * 4.0;
      marks
        ..moveTo(x, -5)
        ..lineTo(x, i % 4 == 0 ? .6 : -1.8);
    }
    c
      ..drawPath(marks, line(const Color(0xFF7A4A1E), .8))
      ..restore();
  }

  void _cup(Canvas c, Offset cup) {
    c
      ..drawCircle(cup + const Offset(1.4, 3), 17, posterShadow)
      ..drawCircle(cup, 17, fill(const Color(0xFFE9DFCB)))
      ..drawArc(
        Rect.fromCenter(
          center: cup + const Offset(-12, 8),
          width: 11,
          height: 11,
        ),
        0,
        math.pi * 2,
        false,
        line(const Color(0xFFFFFAEE), 3),
      )
      ..drawCircle(cup, 12.4, fill(const Color(0xFFFFFAEE)))
      ..drawCircle(cup, 10.2, fill(const Color(0xFF5B3423)))
      ..drawArc(
        Rect.fromCircle(center: cup, radius: 7),
        -2.6,
        1.5,
        false,
        line(const Color(0xFF9A6644), 1.6),
      );
  }
}

/// A course: the chairs stand round the table.
class SeminarPoster extends PosterScene {
  const SeminarPoster(super.poster, {required super.dark});

  @override
  void paint(Canvas c, double w, double m) {
    wall(c, w, const Color(0xFF435086));
    c
      ..drawRect(
        Rect.fromLTRB(0, 112, w, posterHeight),
        fill(const Color(0xFF2E3966)),
      )
      ..drawRect(Rect.fromLTRB(0, 111, w, 113), fill(const Color(0xFF5F6CA3)));
    _chart(c, m + 37);
    // A plant at the window side.
    final p = m - 97;
    if (p > 12) {
      for (final (turn, long) in const [
        (-.95, 25.0),
        (-.5, 33.0),
        (0.05, 37.0),
        (.52, 32.0),
        (.98, 24.0),
      ]) {
        c
          ..save()
          ..translate(p, 116)
          ..rotate(turn)
          ..drawPath(
            Path()
              ..moveTo(0, 0)
              ..cubicTo(-8, -long * .4, -6, -long * .8, 0, -long)
              ..cubicTo(6, -long * .8, 8, -long * .4, 0, 0)
              ..close(),
            fill(
              turn.abs() < .3
                  ? const Color(0xFF5FA58A)
                  : const Color(0xFF3F8570),
            ),
          )
          ..restore();
      }
      shape(c, [
        Offset(p - 9, 113),
        Offset(p + 9, 113),
        Offset(p + 6.6, 128),
        Offset(p - 6.6, 128),
      ], fill(const Color(0xFFD98F62)));
    }
    const colors = [Color(0xFFF2B544), Color(0xFFE08A6A), Color(0xFF9CCBB2)];
    void chair(double x, double y, double s, Color color) {
      final leg = line(const Color(0xFF1C2546), 1.7 * s);
      c
        ..drawLine(
          Offset(x - 7 * s, y + 9 * s),
          Offset(x - 8 * s, y + 31 * s),
          leg,
        )
        ..drawLine(
          Offset(x + 7 * s, y + 9 * s),
          Offset(x + 8 * s, y + 31 * s),
          leg,
        )
        ..drawRRect(
          RRect.fromLTRBR(
            x - 10 * s,
            y - 9 * s,
            x + 10 * s,
            y + 10 * s,
            Radius.circular(5 * s),
          ),
          fill(color),
        );
    }

    for (var i = 0; i < 3; i++) {
      chair(m - 45 + i * 28, 101, .95, colors[i]);
    }
    // The table, with pages and two cups on it.
    c
      ..drawRect(
        Rect.fromLTRB(m - 20, 120, m - 14, 147),
        fill(const Color(0xFF1C2546)),
      )
      ..drawOval(
        Rect.fromLTRB(m - 77, 111.6, m + 43, 135.6),
        fill(const Color(0xFF9A6141)),
      )
      ..drawOval(
        Rect.fromLTRB(m - 77, 109, m + 43, 132),
        fill(const Color(0xFFE2AC79)),
      );
    for (final (dx, y) in const [
      (-54.0, 118.0),
      (-23.0, 115.4),
      (9.0, 118.4),
    ]) {
      shape(c, [
        Offset(m + dx - 8, y - 2.4),
        Offset(m + dx + 7, y - 2.8),
        Offset(m + dx + 9, y + 3.2),
        Offset(m + dx - 9, y + 3.6),
      ], fill(const Color(0xFFFFFAEE)));
    }
    for (final (dx, y, color) in const [
      (-38.0, 121.6, Color(0xFFC8533F)),
      (25.0, 118.0, Color(0xFF2C8074)),
    ]) {
      c
        ..drawRRect(
          RRect.fromLTRBR(
            m + dx - 3.4,
            y - 6,
            m + dx + 3.4,
            y + 2,
            const Radius.circular(1.6),
          ),
          fill(color),
        )
        ..drawOval(
          Rect.fromLTRB(m + dx - 3.4, y - 7.4, m + dx + 3.4, y - 4.8),
          fill(mixed(color, Colors.black, .4)),
        );
    }
    chair(m - 48, 136, 1.2, const Color(0xFF7D8BC4));
    chair(m + 5, 137, 1.2, const Color(0xFFF2B544));
  }

  void _chart(Canvas c, double x) {
    const top = 34.0;
    for (final side in const [-1.0, 1.0]) {
      c.drawLine(
        Offset(x + side * 14, top + 30),
        Offset(x + side * 21, 126),
        line(const Color(0xFF1C2546), 2.2),
      );
    }
    c
      ..drawRect(Rect.fromLTRB(x - 21, top + 3, x + 25, 95), posterShadow)
      ..drawRect(
        Rect.fromLTRB(x - 23, top, x + 23, 92),
        fill(const Color(0xFFFFFAEE)),
      )
      ..drawRRect(
        RRect.fromLTRBR(
          x - 24,
          top - 2,
          x + 24,
          top + 3.4,
          const Radius.circular(1.6),
        ),
        fill(const Color(0xFFC4CBDD)),
      );
    // Three thoughts that belong together, and how much.
    final a = Offset(x - 11, top + 16),
        b = Offset(x + 11, top + 20),
        d = Offset(x - 3, top + 33);
    c
      ..drawPath(
        Path()..addPolygon([a, b, d], true),
        line(const Color(0xFF8C97B8), 1.5),
      )
      ..drawCircle(a, 5.2, fill(const Color(0xFF2C8074)))
      ..drawCircle(b, 6.4, fill(const Color(0xFFF2B544)))
      ..drawCircle(d, 4.6, fill(const Color(0xFFC8533F)));
    for (final (i, long) in const [27.0, 18.0].indexed) {
      c.drawLine(
        Offset(x - 15, top + 44 + i * 5.4),
        Offset(x - 15 + long, top + 44 + i * 5.4),
        line(const Color(0xFFAFB8CF), 1.9),
      );
    }
  }
}

/// An exhibition: pictures on a bright wall, and somebody who takes the time.
class ExhibitionPoster extends PosterScene {
  const ExhibitionPoster(super.poster, {required super.dark});

  @override
  bool get light => true;

  @override
  void paint(Canvas c, double w, double m) {
    wall(c, w, dark ? const Color(0xFF414A60) : const Color(0xFFF1E8D9));
    c
      ..drawRect(
        Rect.fromLTRB(0, 118, w, posterHeight),
        fill(dark ? const Color(0xFF6B4F3D) : const Color(0xFFCFA67A)),
      )
      ..drawRect(
        Rect.fromLTRB(0, 116, w, 118.6),
        fill(dark ? const Color(0xFF5A6480) : const Color(0xFFFFFAF0)),
      );
    final n = clear(m) + 12;
    // The lamps, and their light on the wall.
    for (final x in [n + 9, n + 66]) {
      shape(
        c,
        [
          Offset(x - 5, 21),
          Offset(x + 5, 21),
          Offset(x + 34, 96),
          Offset(x - 34, 96),
        ],
        Paint()
          ..shader = ui.Gradient.linear(Offset(x, 21), Offset(x, 96), [
            lampNear.withValues(alpha: dark ? .34 : .8),
            lampNear.withValues(alpha: 0),
          ]),
      );
      c
        ..drawLine(
          Offset(x, 0),
          Offset(x, 16),
          line(const Color(0xFF3A3F4C), 1.2),
        )
        ..drawRRect(
          RRect.fromLTRBR(x - 4.6, 14, x + 4.6, 22, const Radius.circular(2)),
          fill(dark ? const Color(0xFFAEB6C6) : const Color(0xFF3A3F4C)),
        );
    }
    _hills(c, Rect.fromLTRB(n - 20, 39, n + 38, 86));
    _shapes(c, Rect.fromLTRB(n + 50, 43, n + 86, 88));
    // Something of stone on a plinth.
    final p = n - 99;
    if (p > 14) {
      c
        ..drawRect(
          Rect.fromLTRB(p - 10, 103, p + 10, 131),
          fill(dark ? const Color(0xFF8B93A6) : const Color(0xFFFFFCF5)),
        )
        ..drawRect(
          Rect.fromLTRB(p + 4, 103, p + 10, 131),
          fill(dark ? const Color(0xFF727B90) : const Color(0xFFE3D8C5)),
        )
        ..drawPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..moveTo(p - 7, 103)
            ..cubicTo(p - 15, 86, p - 6, 74, p + 3, 76)
            ..cubicTo(p + 13, 79, p + 10, 94, p + 6, 103)
            ..close()
            ..addOval(
              Rect.fromCenter(center: Offset(p + .6, 88), width: 7, height: 10),
            ),
          fill(const Color(0xFF7C8FA0)),
        );
    }
    // A bench, and a visitor in front of the large picture.
    final b = n + 53;
    c
      ..drawRRect(
        RRect.fromLTRBR(b - 24, 125, b + 24, 130, const Radius.circular(1.6)),
        fill(const Color(0xFF6B4632)),
      )
      ..drawRect(
        Rect.fromLTRB(b - 20, 130, b - 17.6, 140),
        fill(const Color(0xFF3F2A20)),
      )
      ..drawRect(
        Rect.fromLTRB(b + 17.6, 130, b + 20, 140),
        fill(const Color(0xFF3F2A20)),
      );
    final v = n - 14;
    c
      ..drawOval(
        Rect.fromCenter(center: Offset(v, 143), width: 26, height: 4),
        posterShadow,
      )
      ..drawRect(
        Rect.fromLTRB(v - 5, 118, v - .8, 142),
        fill(const Color(0xFF24344A)),
      )
      ..drawRect(
        Rect.fromLTRB(v + .8, 118, v + 5, 142),
        fill(const Color(0xFF24344A)),
      )
      ..drawPath(
        Path()
          ..moveTo(v - 7.4, 122)
          ..lineTo(v - 8, 99)
          ..quadraticBezierTo(v - 7.4, 91, v, 91)
          ..quadraticBezierTo(v + 7.4, 91, v + 8, 99)
          ..lineTo(v + 7.4, 122)
          ..close(),
        fill(const Color(0xFFC8533F)),
      )
      ..drawRect(
        Rect.fromLTRB(v - 1.8, 87, v + 1.8, 92.4),
        fill(const Color(0xFF7A4C36)),
      )
      ..drawOval(
        Rect.fromCenter(center: Offset(v, 83), width: 9.6, height: 11),
        fill(const Color(0xFF2B1E1C)),
      );
  }

  void _frame(Canvas c, Rect box, void Function() picture) {
    c
      ..drawRect(box.inflate(2.6).shift(const Offset(1.2, 3)), posterShadow)
      ..drawRect(box.inflate(2.6), fill(const Color(0xFF4A3428)))
      ..save()
      ..clipRect(box);
    picture();
    c.restore();
  }

  void _hills(Canvas c, Rect box) => _frame(c, box, () {
    final Rect(:left, :top, :right, :bottom, :width, :height) = box;
    Path wave(double y, double bow) => Path()
      ..moveTo(left, top + height * y)
      ..cubicTo(
        left + width * .35,
        top + height * (y - bow),
        left + width * .6,
        top + height * (y + bow),
        right,
        top + height * (y - bow * .5),
      )
      ..lineTo(right, bottom)
      ..lineTo(left, bottom)
      ..close();
    c
      ..drawRect(box, fill(const Color(0xFFF2B95A)))
      ..drawCircle(
        Offset(left + width * .66, top + height * .36),
        height * .2,
        fill(const Color(0xFFC8533F)),
      )
      ..drawPath(wave(.56, .16), fill(const Color(0xFF8A4B66)))
      ..drawPath(wave(.72, -.12), fill(const Color(0xFF2C6B62)))
      ..drawPath(wave(.88, .1), fill(const Color(0xFF1D3F55)));
  });

  void _shapes(Canvas c, Rect box) => _frame(c, box, () {
    final Rect(:left, :top, :width, :height) = box;
    c
      ..drawRect(box, fill(const Color(0xFFE8EEF0)))
      ..drawRect(
        Rect.fromLTWH(left, top + height * .5, width, height * .5),
        fill(const Color(0xFF2C5690)),
      )
      ..drawCircle(
        Offset(left + width * .4, top + height * .5),
        width * .27,
        fill(const Color(0xFFF2B544)),
      )
      ..drawRect(
        Rect.fromLTWH(
          left + width * .62,
          top + height * .16,
          width * .13,
          height * .68,
        ),
        fill(const Color(0xFFC8533F)),
      );
  });
}
