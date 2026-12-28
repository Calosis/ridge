import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_type.dart';
import '../art_cache.dart';
import '../mountain_relief.dart';
import '../scene_light.dart';

/// The exam hall before anybody is in it, seen from beside the student's own
/// desk: the paper lies face down, and the card on it has their seat. Behind the
/// windows is the sky of the hour at which the exam begins.
///
/// The wall over the desks, left of the windows, is calm for words.
class ExamDeskPainter extends CustomPainter {
  const ExamDeskPainter({
    required this.outdoors,
    required this.dark,
    required this.seat,
    this.scale = 1,
    this.horizon = 84,
    this.calm = 0,
    this.arch = 3.35,
  });

  final SceneLight outdoors;
  final bool dark;

  /// What stands on the card. Empty while UCT has given none.
  final String seat;

  /// Of everything in the hall. At 1 the near desk is about 120 wide.
  final double scale;

  /// How far over the lower edge the eyes are.
  final double horizon;

  /// How far from the left the wall stays empty for words.
  final double calm;

  /// Metres from the floor to where the round top of a window begins.
  final double arch;

  /// How far over [horizon] the windows end, at a scale of 1.
  static const windows = 72.0;

  /// The words on the wall.
  static Color ink({required bool dark}) =>
      dark ? const Color(0xFFFFFAEE) : const Color(0xFF10253F);

  static final _pictures =
      PictureCache<
        (SceneLight, bool, String, double, double, double, double, Size)
      >(4);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawPicture(
        _pictures.of((
          outdoors,
          dark,
          seat,
          scale,
          horizon,
          calm,
          arch,
          size,
        ), (c) => _Hall(this, c, size).paint()),
      );
  }

  @override
  bool shouldRepaint(ExamDeskPainter old) =>
      old.outdoors != outdoors ||
      old.dark != dark ||
      old.seat != seat ||
      old.scale != scale ||
      old.horizon != horizon ||
      old.calm != calm ||
      old.arch != arch;
}

/// Everything stands in a real room, in metres: x to the right of the near
/// desk, y over the floor, z away from the eyes.
class _Hall {
  _Hall(this.look, this.c, this.size)
    : _cx = size.width * .70,
      _cy = size.height - look.horizon;

  final ExamDeskPainter look;
  final Canvas c;
  final Size size;
  final double _cx, _cy;

  bool get dark => look.dark;
  double get _far => 335 * look.scale;

  /// The eyes of somebody who is about to sit down.
  static const _eyes = 1.22;
  static const _wall = 13.0;
  static const _near = 2.55;

  /// From one desk to the next.
  static const _apart = 1.72;

  /// The middle of every window that is right of the words.
  late final _windows = [
    for (var x = -1.6 - 6 * 1.75; x < 9; x += 1.75)
      if (at(x - .7, 0, _wall).dx >= look.calm) x,
  ];

  Offset at(double x, double y, double z) =>
      Offset(_cx + _far * x / z, _cy - _far * (y - _eyes) / z);

  Color own(Color color) =>
      dark ? mixed(color, const Color(0xFF0E1A2C), .24) : color;
  Paint fill(Color color) => Paint()..color = own(color);

  Path _shape(List<Offset> points) => Path()..addPolygon(points, true);

  void paint() {
    _paintWall();
    _windows.forEach(_window);
    _floor();
    _windows.forEach(_sun);
    for (var row = 5; row > 0; row--) {
      final z = _near + row * _apart;
      for (var i = 8; i > 0; i--) {
        _desk(-i * _apart, z);
        _desk(i * _apart, z);
      }
      _desk(0, z);
    }
    for (final side in const [-2, 2, -1, 1]) {
      _desk(side * _apart, _near, chair: false);
    }
    _yours();
  }

  Color get _green => dark ? const Color(0xFF2F5A52) : const Color(0xFFCBDFD0);

  void _paintWall() {
    final foot = at(0, 0, _wall).dy;
    c.drawRect(
      Rect.fromLTRB(0, 0, size.width, foot),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, foot), [
          own(dark ? mixed(_green, Colors.black, .14) : _green),
          own(mixed(_green, Colors.white, dark ? .06 : .22)),
        ]),
    );
    // Panels as high as a table, with a rail over them.
    final rail = at(0, 1.12, _wall).dy, thin = _far * .05 / _wall;
    c
      ..drawRect(
        Rect.fromLTRB(0, rail, size.width, foot),
        fill(dark ? const Color(0xFF274E46) : const Color(0xFFB4D0BF)),
      )
      ..drawRect(
        Rect.fromLTRB(0, rail - thin, size.width, rail + thin),
        fill(dark ? const Color(0xFF47756B) : const Color(0xFFEFF6EC)),
      );
  }

  Path _arch(double x, double grow) {
    const half = .52, sill = 1.52;
    final spring = look.arch;
    final left = at(x - half - grow, sill - grow, _wall);
    final right = at(x + half + grow, spring, _wall);
    return Path()
      ..moveTo(left.dx, left.dy)
      ..lineTo(left.dx, right.dy)
      ..arcToPoint(right, radius: Radius.circular((right.dx - left.dx) / 2))
      ..lineTo(right.dx, left.dy)
      ..close();
  }

  void _window(double x) {
    final glass = _arch(x, 0), box = glass.getBounds();
    final sky = look.outdoors.sky;
    final frame = own(dark ? const Color(0xFF87A79C) : const Color(0xFFFFFCF4));
    // The same mountain behind all of them.
    final wide = _far * 9.5 / _wall, high = _far * .92 / _wall;
    final top = at(0, 2.5, _wall).dy;
    c
      ..drawPath(_arch(x, .1), Paint()..color = frame)
      ..save()
      ..clipPath(glass)
      ..drawRect(
        box,
        Paint()
          ..shader = ui.Gradient.linear(box.topCenter, box.bottomCenter, [
            sky.mid,
            sky.bottom,
          ]),
      )
      ..save()
      ..translate(at(-2.7, 0, _wall).dx, top)
      ..scale(wide / MountainRelief.width, high / MountainRelief.height)
      ..drawPicture(
        MountainRelief.on(
          dark
              ? look.outdoors.shaded(const Color(0xFF6E86A6), .5)
              : look.outdoors.on(const Color(0xFF8FA9C2)),
        ).bright,
      )
      ..restore()
      ..drawRect(
        Rect.fromLTRB(box.left, top + high, box.right, box.bottom),
        Paint()..color = look.outdoors.on(const Color(0xFF7E9C74)),
      )
      ..restore();
    final bars = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _far * .055 / _wall
      ..color = frame;
    c.drawLine(box.topCenter, box.bottomCenter, bars);
    // Panes of about the same height, up to the round one.
    final panes = ((look.arch - 1.52) / .61).round();
    for (var i = 1; i <= panes; i++) {
      final y = 1.52 + (look.arch - 1.52) * i / panes;
      final line = at(0, y, _wall).dy;
      c.drawLine(Offset(box.left, line), Offset(box.right, line), bars);
    }
  }

  void _floor() {
    final foot = at(0, 0, _wall).dy;
    c.drawRect(
      Rect.fromLTRB(0, foot, size.width, size.height),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, foot), Offset(0, size.height), [
          own(dark ? const Color(0xFF6A4A33) : const Color(0xFFDDB27E)),
          own(dark ? const Color(0xFF543A29) : const Color(0xFFC89560)),
        ]),
    );
    final boards = Path();
    for (var x = -14.0; x <= 14; x += .7) {
      final from = at(x, 0, _wall), to = at(x, 0, 1.3);
      boards
        ..moveTo(from.dx, from.dy)
        ..lineTo(to.dx, to.dy);
    }
    c.drawPath(
      boards,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = const Color(0xFF6B4524).withValues(alpha: .2),
    );
  }

  /// What a window lets in, on the floor in front of it.
  void _sun(double x) {
    final strength =
        (dark ? .16 : .55) * (1 - look.outdoors.lamps.clamp(0.0, 1.0));
    if (strength <= 0) return;
    const first = 11.4, last = 3.4;
    Offset on(double x, double z) => at(x - (_wall - z) * .16, 0, z);
    c.drawPath(
      _shape([
        on(x - .5, first),
        on(x + .5, first),
        on(x + .5, last),
        on(x - .5, last),
      ]),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, on(x, first).dy),
          Offset(0, on(x, last).dy),
          [
            const Color(0xFFFFF3D0).withValues(alpha: strength),
            const Color(0xFFFFF3D0).withValues(alpha: 0),
          ],
        ),
    );
  }

  static const _top = .74, _half = .42, _deep = .52;

  /// A flat thing on the desk whose middle is ([x], [z]), turned a little.
  Path _sheet(double x, double z, double wide, double deep, [double turn = 0]) {
    final (sin, cos) = (math.sin(turn), math.cos(turn));
    return _shape([
      for (final (dx, dz) in [
        (-wide / 2, -deep / 2),
        (wide / 2, -deep / 2),
        (wide / 2, deep / 2),
        (-wide / 2, deep / 2),
      ])
        at(x + dx * cos - dz * sin, _top, z + dx * sin + dz * cos),
    ]);
  }

  void _legs(double x, double z, Color color) {
    final wood = Paint()
      ..strokeWidth = math.max(1, _far * .035 / z)
      ..color = own(color);
    for (final (side, back) in const [(-1, 1), (1, 1), (-1, 0), (1, 0)]) {
      final deep = z + back * _deep;
      c.drawLine(
        at(x + side * (_half - .04), _top - .05, deep),
        at(x + side * (_half - .04), 0, deep),
        wood,
      );
    }
  }

  void _slab(double x, double z, Color top, Color edge) {
    final front = [at(x - _half, _top, z), at(x + _half, _top, z)];
    if (x.abs() > _half) {
      // From here one of its sides can be seen as well.
      final side = x - x.sign * _half;
      c.drawPath(
        _shape([
          at(side, _top, z),
          at(side, _top, z + _deep),
          at(side, _top - .055, z + _deep),
          at(side, _top - .055, z),
        ]),
        fill(mixed(edge, Colors.black, .16)),
      );
    }
    c
      ..drawPath(
        _shape([
          ...front,
          at(x + _half, _top, z + _deep),
          at(x - _half, _top, z + _deep),
        ]),
        fill(top),
      )
      ..drawPath(
        _shape([
          ...front,
          at(x + _half, _top - .055, z),
          at(x - _half, _top - .055, z),
        ]),
        fill(edge),
      );
  }

  /// Somebody else's: a desk with its paper, and a chair tucked under it.
  void _desk(double x, double z, {bool chair = true}) {
    if (at(x + .8, 0, z).dx < 0 || at(x - .8, 0, z).dx > size.width) return;

    // Further away everything is nearer to the colour of the wall.
    final haze = (z - _near) / (_wall - _near) * .42;
    Color far(Color color) => mixed(color, _green, haze);
    _shadow(x, z, .16);
    _legs(x, z, far(const Color(0xFF6B4E3A)));
    _slab(x, z, far(const Color(0xFFE6BD88)), far(const Color(0xFFA9774A)));
    c.drawPath(_sheet(x, z + .25, .24, .3), fill(far(const Color(0xFFFFFCF3))));
    if (!chair) return;

    // The back of the chair, on our side of the desk.
    final back = z - .16;
    final seat = Rect.fromPoints(
      at(x - .21, .92, back),
      at(x + .21, .56, back),
    );
    final round = Radius.circular(seat.height * .26);
    final post = Paint()
      ..strokeWidth = math.max(1, _far * .03 / z)
      ..color = own(far(const Color(0xFF3A4C5E)));
    for (final side in const [-.15, .15]) {
      c.drawLine(at(x + side, .6, back), at(x + side, 0, back), post);
    }
    c
      ..drawRRect(
        RRect.fromRectAndRadius(seat, round),
        fill(far(const Color(0xFF3F6E8F))),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          seat.topLeft & Size(seat.width, seat.height * .3),
          round,
        ),
        fill(far(const Color(0xFF5B8AA9))),
      );
  }

  void _shadow(double x, double z, double strength) => c.drawPath(
    _shape([
      at(x - _half - .1, 0, z - .04),
      at(x + _half - .02, 0, z - .04),
      at(x + _half - .02, 0, z + _deep),
      at(x - _half - .1, 0, z + _deep),
    ]),
    Paint()..color = const Color(0xFF3A2412).withValues(alpha: strength),
  );

  /// The one that waits for the student.
  void _yours() {
    const x = 0.0, z = _near;
    final wide = _far / z;
    _shadow(x, z, .24);
    // The light is on this one.
    paintGlow(
      c,
      at(x, _top, z + _deep / 2),
      wide * .95,
      wide * .5,
      dark ? lampWarm : const Color(0xFFFFF6DC),
      dark ? .42 : .7,
    );
    _legs(x, z, const Color(0xFF6B4E3A));
    _slab(x, z, const Color(0xFFF6D3A0), const Color(0xFFB98350));

    // The paper, face down, with a second sheet under it, and a pen.
    c
      ..drawPath(
        _sheet(x - .015, z + .19, .255, .27, .05),
        fill(const Color(0xFFE9DEC8)),
      )
      ..drawPath(
        _sheet(x - .03, z + .19, .25, .27, -.03),
        fill(const Color(0xFFFFFDF6)),
      )
      ..drawLine(
        at(x + .15, _top, z + .08),
        at(x + .19, _top, z + .3),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = wide * .018
          ..color = own(const Color(0xFFC8533F)),
      )
      // The student card, which has to lie there.
      ..drawPath(
        _sheet(x + .3, z + .14, .125, .105, .02),
        fill(const Color(0xFF1F4E79)),
      )
      ..drawPath(
        _sheet(x + .3, z + .175, .125, .035, .02),
        fill(const Color(0xFFF7F3E8)),
      )
      ..drawPath(
        _sheet(x + .268, z + .125, .035, .045, .02),
        fill(const Color(0xFFF0C48A)),
      );
    if (look.seat.isNotEmpty) _card(x, z + .40);
  }

  /// A folded card with the number of the seat. Without one there is no card.
  void _card(double x, double z) {
    const half = .215, high = .2;
    final a = at(x - half, _top + high, z + .03);
    final b = at(x + half, _top + high, z + .03);
    final d = at(x + half + .012, _top, z);
    final e = at(x - half - .012, _top, z);
    c
      ..drawPath(
        _shape([
          e + Offset(-look.scale * 3, look.scale * 1.6),
          d + Offset(-look.scale * 2, look.scale * 1.6),
          d,
          e,
        ]),
        Paint()..color = const Color(0xFF3A2412).withValues(alpha: .28),
      )
      ..drawPath(
        _shape([a, b, d, e]),
        Paint()
          ..color = dark ? const Color(0xFFF6EAD2) : const Color(0xFFFFFEFA),
      )
      ..drawLine(
        a,
        b,
        Paint()
          ..strokeWidth = look.scale * 1.2
          ..color = const Color(0xFFD9C9A8),
      );
    final box = Rect.fromLTRB(e.dx, a.dy, d.dx, e.dy);
    final words = TextPainter(
      text: TextSpan(
        text: look.seat,
        style: RidgeType.figure(
          box.height * .92,
          color: const Color(0xFF10253F),
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    c
      ..save()
      ..translate(box.center.dx, box.center.dy + box.height * .02)
      ..scale(math.min(1, box.width * .84 / words.width));
    words.paint(c, Offset(-words.width / 2, -words.height / 2));
    c.restore();
    words.dispose();
  }
}
