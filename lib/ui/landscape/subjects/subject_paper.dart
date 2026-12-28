import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../scene_light.dart';

/// What every picture of a subject is cut from: a square of the course's own
/// pigment, [side] wide, a few sheets of paper, and light from the upper left.
///
/// Cream and gold stand out on each of the seven pigments, by day and at night.
/// Navy needs one of them beside it, and the other colours lie on these three.
/// `test/subjects_test.dart` measures it.
class SubjectPaper {
  SubjectPaper(this.canvas, this.ground, {required this.dark});

  final Canvas canvas;

  /// The pigment of the course.
  final Color ground;

  /// Ridge's night look.
  final bool dark;

  static const side = 60.0;

  static const cream = Color(0xFFFFF7E6);
  static const linen = Color(0xFFECDCBE);
  static const straw = Color(0xFFCDB58E);
  static const navy = Color(0xFF14243B);
  static const slate = Color(0xFF34496A);
  static const gold = Color(0xFFF6BC4B);
  static const amber = Color(0xFFD48F2F);
  static const coral = Color(0xFFE7785A);
  static const sky = Color(0xFF93C4E8);
  static const mint = Color(0xFF86CBA8);
  static const leaf = Color(0xFF3F8A62);

  /// A colour in the light of this look. At night that is a lamp, so cream
  /// stays warm.
  Color own(Color color) =>
      dark ? mixed(color, const Color(0xFF5A3528), .12) : color;

  /// The pigment itself, lit or in the shade.
  Color get high => mixed(ground, Colors.white, .13);
  Color get deep => mixed(ground, Colors.black, .24);

  /// The wall, and with [table] what things stand on.
  void wall({double? table}) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, side, side),
      Paint()..color = ground,
    );
    if (table != null) {
      canvas
        ..drawRect(
          Rect.fromLTRB(0, table, side, side),
          Paint()..color = mixed(ground, Colors.black, .22),
        )
        ..drawRect(
          Rect.fromLTRB(0, table, side, table + .9),
          Paint()..color = mixed(ground, Colors.white, .12),
        );
    }
    paintSubjectLight(canvas, dark: dark);
  }

  /// A piece of paper with its shadow. [lift] is how far it is off the ground.
  void cut(Path path, Color color, {double lift = 1}) {
    if (lift > 0) {
      canvas
        ..drawPath(
          path.shift(Offset(.9 * lift, 1.3 * lift)),
          Paint()..color = Colors.black.withValues(alpha: .13),
        )
        ..drawPath(
          path.shift(Offset(1.7 * lift, 2.5 * lift)),
          Paint()..color = Colors.black.withValues(alpha: .09),
        );
    }
    lay(path, color);
  }

  /// The same without a shadow, for what lies on something.
  void lay(Path path, Color color) =>
      canvas.drawPath(path, Paint()..color = own(color));

  /// The part of [path] that [over] covers, in the shade.
  void shade(Path path, Path over, [double strength = .13]) => canvas
    ..save()
    ..clipPath(path)
    ..drawPath(over, Paint()..color = Colors.black.withValues(alpha: strength))
    ..restore();

  /// And in the light.
  void light(Path path, Path over, [double strength = .4]) => canvas
    ..save()
    ..clipPath(path)
    ..drawPath(over, Paint()..color = Colors.white.withValues(alpha: strength))
    ..restore();

  void line(Path path, Color color, double wide, {bool round = true}) =>
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = wide
          ..strokeCap = round ? StrokeCap.round : StrokeCap.butt
          ..strokeJoin = round ? StrokeJoin.round : StrokeJoin.miter
          ..color = own(color),
      );

  /// A line that is itself a strip of paper.
  void strip(Path path, Color color, double wide, {double lift = 1}) {
    for (final (far, strength) in [(1.0, .13), (1.9, .09)]) {
      canvas.drawPath(
        path.shift(Offset(.9 * lift * far, 1.3 * lift * far)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = wide
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.black.withValues(alpha: strength),
      );
    }
    line(path, color, wide);
  }

  void dot(double x, double y, double r, Color color) =>
      canvas.drawCircle(Offset(x, y), r, Paint()..color = own(color));

  /// Where a thing touches the table.
  void foot(double x, double y, double wide, [double high = 3]) =>
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x + 2, y), width: wide, height: high),
        Paint()..color = Colors.black.withValues(alpha: .22),
      );

  void turned(double x, double y, double degrees, void Function() paint) {
    canvas
      ..save()
      ..translate(x, y)
      ..rotate(degrees * math.pi / 180);
    paint();
    canvas.restore();
  }
}

/// The light on a wall: a broad beam from the upper left, with a clear edge as
/// if it were paper too, and a little shade in the far corner.
void paintSubjectLight(Canvas canvas, {required bool dark}) {
  const side = SubjectPaper.side;
  canvas
    ..drawRect(
      const Rect.fromLTWH(0, 0, side, side),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(side, side),
          [
            Colors.white.withValues(alpha: dark ? .05 : .06),
            Colors.white.withValues(alpha: 0),
            Colors.black.withValues(alpha: 0),
            Colors.black.withValues(alpha: .14),
          ],
          const [0, .4, .45, 1],
        ),
    )
    ..drawPath(
      corners([
        -1,
        -1,
        25,
        -1,
        side + 1,
        43,
        side + 1,
        side + 1,
        38,
        61,
        -1,
        16,
      ]),
      Paint()..color = lampNear.withValues(alpha: dark ? .07 : .09),
    );
}

/// Corner after corner: x, y, x, y.
Path corners(List<double> at, {bool close = true}) => Path()
  ..addPolygon([
    for (var i = 0; i < at.length; i += 2) Offset(at[i], at[i + 1]),
  ], close);

Path box(double l, double t, double r, double b, [double round = 0]) =>
    Path()..addRRect(RRect.fromLTRBR(l, t, r, b, Radius.circular(round)));

Path oval(double x, double y, double rx, [double? ry]) => Path()
  ..addOval(
    Rect.fromCenter(
      center: Offset(x, y),
      width: rx * 2,
      height: (ry ?? rx) * 2,
    ),
  );
