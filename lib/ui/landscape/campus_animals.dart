import 'package:material_ui/material_ui.dart';

import 'scene_light.dart';

/// A dassie in the sun, as they lie on the rocks of the mountain. It looks to
/// the left and is 28 long, with its feet at the origin.
void paintDassie(Canvas c, SceneLight light) {
  const brown = Color(0xFF8C6B4C), black = Color(0xFF2E2320);
  final fur = Paint()..color = light.on(brown);
  final pale = Paint()..color = light.on(const Color(0xFFD9BE98));
  final dark = Paint()..color = mixed(light.on(black), Colors.black, .2);
  c
    ..drawPath(
      Path()
        ..moveTo(13.4, 0)
        ..cubicTo(16, -6, 13, -12.6, 5, -12.8)
        ..cubicTo(0, -13, -3, -14.4, -5.4, -15)
        ..cubicTo(-10, -15.8, -13.8, -12.6, -14.2, -9.6)
        ..cubicTo(-14.4, -8, -12.6, -7, -9.6, -6.8)
        ..cubicTo(-8.6, -4, -9, -1.8, -9.4, 0)
        ..close(),
      fur,
    )
    ..drawPath(
      Path()
        ..moveTo(-4.8, -14.2)
        ..cubicTo(-2, -13.4, 1, -12, 5, -12)
        ..cubicTo(9, -12, 12, -9.6, 12.6, -6.6)
        ..cubicTo(9.6, -9.4, 5, -9.6, 1, -10)
        ..cubicTo(-2, -10.4, -4, -12, -4.8, -14.2)
        ..close(),
      Paint()..color = light.lit(const Color(0xFFA98560)),
    )
    ..drawPath(
      Path()
        ..moveTo(-9.6, -6.8)
        ..quadraticBezierTo(-6, -7.2, -5.4, -4)
        ..lineTo(-6, 0)
        ..lineTo(-9.4, 0)
        ..quadraticBezierTo(-8.6, -4, -9.6, -6.8)
        ..close(),
      pale,
    )
    ..drawOval(
      const Rect.fromLTWH(-6.2, -16.6, 3.6, 4),
      Paint()..color = light.shaded(brown, .3),
    )
    ..drawOval(const Rect.fromLTWH(-5.6, -15.7, 2.2, 2.6), pale)
    ..drawCircle(const Offset(-10, -11.6), .95, dark)
    ..drawOval(const Rect.fromLTWH(-14.8, -10.6, 1.8, 1.5), dark);
  for (final (from, to) in const [(-11.4, -6.2), (5.4, 12.4)]) {
    c.drawRRect(
      RRect.fromLTRBR(from, -1.6, to, .2, const Radius.circular(.8)),
      dark,
    );
  }
}

/// One of the spotted eagle-owls of the campus, 23 high. It looks at you.
void paintOwl(Canvas c, SceneLight light) {
  Paint tone(int color) =>
      Paint()..color = mixed(Color(color), light.sky.mid, .22);
  final wing = tone(0xFF675E57), face = tone(0xFFCFC5B6);
  final eye = Paint()..color = const Color(0xFFF2B544);
  final black = Paint()..color = const Color(0xFF17131A);
  c.drawPath(
    Path()
      ..moveTo(-5.4, 0)
      ..cubicTo(-9, -6, -8.6, -14, -6.8, -18)
      ..lineTo(-7.2, -23.4)
      ..quadraticBezierTo(-4.6, -21.4, -2.8, -21)
      ..lineTo(2.8, -21)
      ..quadraticBezierTo(4.6, -21.4, 7.2, -23.4)
      ..lineTo(6.8, -18)
      ..cubicTo(8.6, -14, 9, -6, 5.4, 0)
      ..close(),
    tone(0xFF8D8378),
  );
  for (final side in const [-1.0, 1.0]) {
    c
      ..drawPath(
        Path()
          ..moveTo(6.4 * side, -13)
          ..quadraticBezierTo(10 * side, -5, 5.2 * side, .6)
          ..quadraticBezierTo(4.6 * side, -6, 6.4 * side, -13),
        wing,
      )
      ..drawOval(
        Rect.fromCenter(
          center: Offset(3.2 * side, -17.1),
          width: 6.4,
          height: 6.6,
        ),
        face,
      )
      ..drawCircle(Offset(3 * side, -17), 2.1, eye)
      ..drawCircle(Offset(3 * side, -17), 1.1, black);
  }
  c.drawPath(
    Path()..addPolygon(const [
      Offset(-1, -15.8),
      Offset(1, -15.8),
      Offset(0, -13.2),
    ], true),
    black,
  );
  final bars = Path();
  for (final (y, half) in const [
    (-10.6, 3.2),
    (-8.0, 3.8),
    (-5.4, 3.6),
    (-2.8, 3.0),
  ]) {
    bars
      ..moveTo(-half, y)
      ..quadraticBezierTo(-half / 2, y + 1.6, 0, y)
      ..quadraticBezierTo(half / 2, y + 1.6, half, y);
  }
  c.drawPath(
    bars,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..strokeCap = StrokeCap.round
      ..color = wing.color,
  );
}
