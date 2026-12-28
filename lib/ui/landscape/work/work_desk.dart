import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../data/campus/subjects.dart';
import '../art_cache.dart';
import '../mountain_relief.dart';
import '../scene_light.dart';
import '../subjects/subject_painter.dart';

/// Where a piece of work stands, as one sees it on the desk.
enum WorkSheet {
  /// Nothing to do: the desk is clear.
  clear,

  /// Still to be handed in: a pencil lies beside it, and the tray is empty.
  open,

  /// It hasn't opened yet: a closed folder.
  shut,

  /// In the tray, because Amathuba has it.
  given,

  /// It came back with its mark.
  marked,

  /// Nobody knows, or it is over: only the sheet.
  still,
}

/// The student's own desk, with a piece of work on it. The wall has the pigment
/// of the course, and through the window comes the light of the hour at which
/// the work is due.
///
/// The wall over the desk is calm on the left, for words.
class WorkDeskPainter extends CustomPainter {
  const WorkDeskPainter({
    required this.wall,
    required this.outdoors,
    required this.dark,
    required this.sheet,
    this.given = 1,
    this.scale = 1,
    this.calm = Size.zero,
    this.clear = 0,
    this.frame,
  });

  /// The solid of a pigment.
  final Color wall;

  /// The hour in the window.
  final SceneLight outdoors;
  final bool dark;
  final WorkSheet sheet;

  /// How far the sheet is on its way from the desk to the tray, when it is
  /// [WorkSheet.given].
  final double given;

  /// Of everything on the desk. At 1 the sheet is about 90 wide.
  final double scale;

  /// The room that words need, from the upper left.
  final Size calm;

  /// How far from the top the wall is calm all the way across.
  final double clear;

  /// The picture of the course's subject, which stands on the desk.
  final ({Subject subject, int variant})? frame;

  /// How high the desk is at a scale of 1.
  static const desk = 84.0;

  static final _rooms =
      PictureCache<(Color, SceneLight, bool, double, Size, double, Size)>(6);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawPicture(
        _rooms.of((
          wall,
          outdoors,
          dark,
          scale,
          calm,
          clear,
          size,
        ), (c) => _Desk(this, c, size).room()),
      );
    _Desk(this, canvas, size).work();
  }

  @override
  bool shouldRepaint(WorkDeskPainter old) =>
      old.wall != wall ||
      old.outdoors != outdoors ||
      old.dark != dark ||
      old.sheet != sheet ||
      old.given != given ||
      old.scale != scale ||
      old.calm != calm ||
      old.clear != clear ||
      old.frame != frame;
}

/// What lies flat on the desk has its place there: x to the right of the
/// middle, in the size it has at the front edge, and z from 1 at that edge to
/// [_back] at the wall.
class _Desk {
  _Desk(this.look, this.c, this.size)
    : s = look.scale,
      _cx = size.width / 2,
      _front = size.height - _edge * look.scale;

  final WorkDeskPainter look;
  final Canvas c;
  final Size size;
  final double s, _cx, _front;

  static const _edge = 9.0, _back = 1.72;
  static const _top = WorkDeskPainter.desk - _edge;

  static const _paper = Color(0xFFFFFAEE);
  static const _under = Color(0xFFE9DEC8);
  static const _ink = Color(0xFF24344A);
  static const _navy = Color(0xFF1C2B40);
  static const _slate = Color(0xFF34496A);
  static const _faint = Color(0xFFB9C4CC);
  static const _gold = Color(0xFFF2B544);
  static const _coral = Color(0xFFE0785A);
  static const _green = Color(0xFF2F7D55);
  static const _frame = Color(0xFFF6E9D2);

  bool get dark => look.dark;

  /// How dark it is outside, and how bright the lamp on the desk is. In the
  /// night look the lamp is always lit.
  double get lamps => look.outdoors.lamps.clamp(0.0, 1.0);
  double get lamp => dark ? math.max(lamps, .9) : lamps;

  /// Where the things stand, for a picture as wide as this one.
  double get _wide => size.width / s;
  double get _tray => math.min(_wide * .345, 176);
  double get _mine => math.max(-_wide * .10, -70);

  Offset at(double x, double z, [double up = 0]) => Offset(
    _cx + x * s / z,
    _front - _top * s * (1 - 1 / z) / (1 - 1 / _back) - up * s / z,
  );

  Color own(Color color) =>
      dark ? mixed(color, const Color(0xFF5A3A1A), .16) : color;
  Paint fill(Color color) => Paint()..color = own(color);
  Paint pen(Color color, double wide) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = wide * s
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = own(color);
  Path shape(List<Offset> points) => Path()..addPolygon(points, true);
  Paint shade(double strength) =>
      Paint()..color = const Color(0xFF2A1608).withValues(alpha: strength);

  // The room, which stays as it is.

  void room() {
    _wall();
    if (_window case final window?) _paintWindow(window);
    _wood();
    _light();
  }

  double get _foot => at(0, _back).dy;

  void _wall() {
    // Only ever darker than the pigment, on which words can be read.
    final wall = dark
        ? mixed(look.wall, const Color(0xFF14152A), .2)
        : look.wall;
    c.drawRect(
      Rect.fromLTRB(0, 0, size.width, _foot + 1),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, _foot), [
          mixed(wall, Colors.black, .12),
          wall,
        ]),
    );
    // Where the wall meets the desk it is darker.
    c.drawRect(
      Rect.fromLTRB(0, _foot - 26 * s, size.width, _foot + 1),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, _foot - 26 * s),
          Offset(0, _foot),
          [
            Colors.black.withValues(alpha: 0),
            Colors.black.withValues(alpha: .13),
          ],
        ),
    );
  }

  /// To the right of the words, or under them. Null where neither fits.
  late final Rect? _window = () {
    final right = size.width - 24 * s, bottom = _foot - 13 * s;
    final left = right - math.min(126 * s, size.width * .36);
    var top = math.max(bottom - 128 * s, look.clear + 14 * s);
    if (look.calm.width > left - 17 * s) {
      top = math.max(top, look.calm.height + 14 * s);
    }
    return bottom - top < 44 * s
        ? null
        : Rect.fromLTRB(left, top, right, bottom);
  }();

  /// Before the window, or on the right without one.
  Offset get _lampFoot => Offset(
    _window == null ? size.width - 52 * s : _window.left + 10 * s,
    at(0, 1.64).dy,
  );

  void _paintWindow(Rect box) {
    final sky = look.outdoors.sky;
    final wood = own(dark ? const Color(0xFFE6D6BF) : _frame);
    final rim = 5.0 * s;
    c
      ..drawRect(
        box.inflate(rim).shift(Offset(2.2 * s, 3 * s)),
        Paint()..color = Colors.black.withValues(alpha: .16),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(box.inflate(rim), Radius.circular(2.5 * s)),
        Paint()..color = wood,
      )
      ..save()
      ..clipRect(box)
      ..drawRect(
        box,
        Paint()
          ..shader = ui.Gradient.linear(
            box.topCenter,
            box.bottomCenter,
            [sky.top, sky.mid, sky.bottom],
            const [0, .45, .92],
          ),
      );
    if (sky.stars > 0) {
      final random = math.Random(5);
      for (var i = 0; i < 26; i++) {
        c.drawCircle(
          Offset(
            box.left + box.width * random.nextDouble(),
            box.top + box.height * .62 * random.nextDouble(),
          ),
          (.45 + .5 * random.nextDouble()) * s,
          Paint()
            ..color = const Color(
              0xFFFFF4DC,
            ).withValues(alpha: sky.stars * (.35 + .5 * random.nextDouble())),
        );
      }
    }
    final disc = Offset(
      box.left + box.width * .73,
      box.top + math.min(box.height * .24, 26 * s),
    );
    paintGlow(c, disc, 30 * s, 30 * s, sky.sun, .32);
    c.drawCircle(disc, 7.5 * s, Paint()..color = sky.sun);

    final wide = box.width * 1.5, high = wide * .185;
    final land = box.bottom - 17 * s;
    c
      ..save()
      ..translate(box.left - box.width * .14, land - high + 2 * s)
      ..scale(wide / MountainRelief.width, high / MountainRelief.height)
      ..drawPicture(
        MountainRelief.on(
          dark || lamps > .4
              ? look.outdoors.shaded(const Color(0xFF7C92B0), .34)
              : look.outdoors.on(const Color(0xFF8FA9C2)),
        ).bright,
      )
      ..restore();
    for (final (up, bow, color) in const [
      (17.0, 5.0, Color(0xFF86AB8C)),
      (9.0, -4.0, Color(0xFF55836F)),
    ]) {
      final y = box.bottom - up * s;
      c.drawPath(
        Path()
          ..moveTo(box.left, y)
          ..cubicTo(
            box.left + box.width * .34,
            y - bow * s,
            box.left + box.width * .68,
            y + bow * s,
            box.right,
            y - bow * .4 * s,
          )
          ..lineTo(box.right, box.bottom)
          ..lineTo(box.left, box.bottom)
          ..close(),
        Paint()..color = look.outdoors.on(color),
      );
    }
    // The lights of the city, once they are on.
    if (lamps > .3) {
      final random = math.Random(11);
      for (var i = 0; i < 22; i++) {
        c.drawCircle(
          Offset(
            box.left + box.width * random.nextDouble(),
            box.bottom - (3 + 11 * random.nextDouble()) * s,
          ),
          (.5 + .5 * random.nextDouble()) * s,
          Paint()..color = lampNear.withValues(alpha: .8 * lamps),
        );
      }
    }
    c.restore();
    final bars = Paint()..color = wood;
    c
      ..drawRect(
        Rect.fromCenter(
          center: box.center,
          width: 3.4 * s,
          height: box.height + 2,
        ),
        bars,
      )
      ..drawRect(
        Rect.fromLTRB(
          box.left,
          box.top + box.height * .40,
          box.right,
          box.top + box.height * .40 + 3.0 * s,
        ),
        bars,
      )
      ..drawRRect(
        RRect.fromLTRBR(
          box.left - 11 * s,
          box.bottom + 3 * s,
          box.right + 11 * s,
          box.bottom + 9 * s,
          Radius.circular(1.2 * s),
        ),
        Paint()..color = dark ? mixed(wood, Colors.white, .1) : _paper,
      );
  }

  void _wood() {
    c
      ..drawRect(
        Rect.fromLTRB(0, _foot, size.width, _front),
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, _foot), Offset(0, _front), [
            own(dark ? const Color(0xFFA87852) : const Color(0xFFD49D69)),
            own(dark ? const Color(0xFFBC8A60) : const Color(0xFFE6B782)),
          ]),
      )
      ..drawRect(
        Rect.fromLTRB(0, _foot, size.width, _foot + 1.4 * s),
        fill(dark ? const Color(0xFF8A5E3E) : const Color(0xFFB57F50)),
      )
      ..drawRect(
        Rect.fromLTRB(0, _front, size.width, size.height),
        fill(dark ? const Color(0xFF83573A) : const Color(0xFFB27847)),
      )
      ..drawRect(
        Rect.fromLTRB(0, _front - .6 * s, size.width, _front + 1.2 * s),
        fill(dark ? const Color(0xFFD0A077) : const Color(0xFFF5D2A4)),
      );
    // The joints between the boards run away from the eyes.
    final boards = Path();
    for (var x = -900.0; x <= 900; x += 118) {
      final from = at(x + 40, 1), to = at(x + 40, _back);
      boards
        ..moveTo(from.dx, from.dy)
        ..lineTo(to.dx, to.dy);
    }
    c.drawPath(
      boards,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .9 * s
        ..color = const Color(0xFF6B4524).withValues(alpha: .2),
    );
  }

  /// By day the window lies on the desk, in the evening the lamp does.
  /// The panes of the window lie on the desk in the light that is outside, and
  /// under the lamp is its own.
  void _light() {
    final box = _window, sky = look.outdoors.sky;
    final day = (dark ? .2 : .52) * (1 - lamps);
    if (box != null && day > .02) {
      final warm = sky.bottom.r > sky.bottom.b;
      final color = mixed(
        const Color(0xFFFFF3D0),
        sky.bottom,
        dark
            ? .7
            : warm
            ? .45
            : 0,
      ).withValues(alpha: day);
      final far = at(0, 1.62).dy, near = at(0, 1.05).dy;
      final middle = box.center.dx;
      for (final (left, right) in [
        (box.left + 3 * s, middle - 3 * s),
        (middle + 3 * s, box.right - 3 * s),
      ]) {
        // Nearer the light is wider, and it falls away from the sun.
        double wide(double x) => middle + (x - middle) * 1.3 - 40 * s;
        c.drawPath(
          shape([
            Offset(left, far),
            Offset(right, far),
            Offset(wide(right), near),
            Offset(wide(left), near),
          ]),
          Paint()..color = color,
        );
      }
    }
    if (lamp > .05) {
      paintGlow(
        c,
        Offset(_lampFoot.dx - 26 * s, at(0, 1.2).dy),
        168 * s,
        50 * s,
        dark ? lampWarm : lampNear,
        (dark ? .5 : .62) * lamp,
      );
    }
  }

  // What lies and stands on it.

  void work() {
    _lamp();
    if (look.frame case final frame?) _picture(frame);
    switch (look.sheet) {
      case WorkSheet.clear:
        _mug(at(_mine, 1.3));
      case WorkSheet.open:
        _trayBack();
        _trayFront();
        _sheet(_mine, 1.24);
        _pencil(_mine + 66, 1.1);
      case WorkSheet.shut:
        _folder(_mine, 1.24);
      case WorkSheet.given:
        _given();
      case WorkSheet.marked:
        _sheet(_mine, 1.24, marked: true);
      case WorkSheet.still:
        _sheet(_mine, 1.24);
    }
  }

  /// A flat thing whose middle is ([x], [z]), turned by [turn].
  List<Offset> flat(
    double x,
    double z,
    double wide,
    double deep, {
    double turn = 0,
    double up = 0,
    Offset by = Offset.zero,
  }) {
    final (sin, cos) = (math.sin(turn), math.cos(turn));
    return [
      for (final (dx, dz) in [
        (-wide / 2, deep / 2),
        (wide / 2, deep / 2),
        (wide / 2, -deep / 2),
        (-wide / 2, -deep / 2),
      ])
        at(
          x + (dx + by.dx) * cos - (dz + by.dy) * 300 * sin,
          z + (dx + by.dx) * sin / 300 + (dz + by.dy) * cos,
          up,
        ),
    ];
  }

  static const _sheetWide = 108.0, _sheetDeep = .40;

  void _sheet(
    double x,
    double z, {
    double turn = -.05,
    double up = 0,
    bool marked = false,
  }) {
    if (up == 0) {
      c
        ..drawPath(
          shape([
            for (final p in flat(x, z, _sheetWide, _sheetDeep, turn: turn))
              p + Offset(3 * s, 3.4 * s),
          ]),
          shade(.2),
        )
        ..drawPath(
          shape(
            flat(x + 3, z + .012, _sheetWide, _sheetDeep, turn: turn + .05),
          ),
          fill(_under),
        );
    } else {
      c.drawPath(
        shape(flat(x, z, _sheetWide * .96, _sheetDeep, turn: turn)),
        shade(.16),
      );
    }
    c.drawPath(
      shape(flat(x, z, _sheetWide, _sheetDeep, turn: turn, up: up)),
      fill(_paper),
    );
    void bar(double dx, double dz, double wide, double deep, Color color) =>
        c.drawPath(
          shape(flat(x, z, wide, deep, turn: turn, up: up, by: Offset(dx, dz))),
          fill(color),
        );
    const left = -_sheetWide / 2 + 13;
    bar(left + 21, .135, 42, .034, _ink);
    final lines = marked
        ? const [52.0, 50.0, 78.0, 48.0]
        : const [80.0, 74.0, 82.0, 52.0];
    for (final (i, long) in lines.indexed) {
      bar(left + long / 2, .058 - i * .058, long, .017, _faint);
    }
    if (marked) {
      // A ring round nothing that could be read.
      final at0 = flat(
        x,
        z,
        0,
        0,
        turn: turn,
        up: up,
        by: const Offset(36, .1),
      );
      c
        ..drawOval(
          Rect.fromCenter(
            center: at0.first,
            width: 25 * s / z,
            height: 13.5 * s / z,
          ),
          pen(_coral, 2.1),
        )
        ..drawPath(
          Path()..addPolygon([
            for (final (dx, dz) in const [
              (25.0, -.105),
              (29.0, -.135),
              (40.0, -.075),
            ])
              flat(x, z, 0, 0, turn: turn, up: up, by: Offset(dx, dz)).first,
          ], false),
          pen(_coral, 2.1),
        );
    }
  }

  void _pencil(double x, double z) {
    final tip = at(x - 8, z + .30), end = at(x + 22, z);
    final along = end - tip, long = along.distance;
    c
      ..save()
      ..translate(tip.dx, tip.dy)
      ..rotate(along.direction);
    final half = 2.7 * s;
    c
      ..drawPath(
        shape([
          Offset(3 * s, half + 1.6 * s),
          Offset(long + 1.4 * s, half + 1.6 * s),
          Offset(long + 1.4 * s, half + 3.4 * s),
          Offset(5 * s, half + 3.4 * s),
        ]),
        shade(.2),
      )
      ..drawPath(
        shape([Offset.zero, Offset(9 * s, -half), Offset(9 * s, half)]),
        fill(const Color(0xFFF3D9B0)),
      )
      ..drawPath(
        shape([
          Offset.zero,
          Offset(3.6 * s, -half * .4),
          Offset(3.6 * s, half * .4),
        ]),
        fill(_navy),
      )
      ..drawRect(Rect.fromLTRB(9 * s, -half, long - 8 * s, half), fill(_gold))
      ..drawRect(
        Rect.fromLTRB(9 * s, half * .2, long - 8 * s, half),
        fill(const Color(0xFFD48F2F)),
      )
      ..drawRect(
        Rect.fromLTRB(long - 8 * s, -half, long - 5 * s, half),
        fill(const Color(0xFFD9DEE2)),
      )
      ..drawRRect(
        RRect.fromLTRBAndCorners(
          long - 5 * s,
          -half,
          long,
          half,
          topRight: Radius.circular(2 * s),
          bottomRight: Radius.circular(2 * s),
        ),
        fill(_coral),
      )
      ..restore();
  }

  void _folder(double x, double z) {
    final all = flat(x, z, 116, .42, turn: -.05);
    c
      ..drawPath(
        shape([for (final p in all) p + Offset(3 * s, 3.4 * s)]),
        shade(.22),
      )
      ..drawPath(shape(all), fill(const Color(0xFFC9A46E)))
      ..drawPath(
        shape(flat(x + 2, z - .008, 110, .40, turn: -.05, up: 2)),
        fill(_paper),
      )
      ..drawPath(
        shape(flat(x, z, 116, .42, turn: -.05, up: 4)),
        fill(const Color(0xFFE8C48C)),
      )
      // Its string, still tied.
      ..drawPath(
        shape(flat(x, z, 4.4, .42, turn: -.05, up: 4, by: const Offset(30, 0))),
        fill(_coral),
      )
      ..drawPath(
        shape(
          flat(x, z, 46, .10, turn: -.05, up: 4, by: const Offset(-24, .07)),
        ),
        fill(_paper),
      );
  }

  // The tray, low and dark, open towards the eyes.

  static const _trayWide = 122.0, _trayFar = 1.5, _trayNear = 1.12;
  static const _trayHigh = 17.0;

  void _trayBack() {
    final l = _tray - _trayWide / 2, r = _tray + _trayWide / 2;
    const f = _trayFar, n = _trayNear;
    c
      ..drawPath(
        shape([
          at(l + 2, f),
          at(r + 14, f),
          at(r + 14, n) + Offset(0, 2 * s),
          at(l + 4, n) + Offset(0, 4 * s),
        ]),
        shade(.2),
      )
      ..drawPath(
        shape([at(l, f), at(r, f), at(r, n), at(l, n)]),
        fill(mixed(_navy, Colors.black, .2)),
      )
      ..drawPath(
        shape([at(l, f, _trayHigh), at(r, f, _trayHigh), at(r, f), at(l, f)]),
        fill(_slate),
      )
      ..drawPath(
        shape([at(l, f, _trayHigh), at(l, f), at(l, n), at(l, n, _trayHigh)]),
        fill(mixed(_slate, Colors.black, .1)),
      )
      ..drawPath(
        shape([at(r, f, _trayHigh), at(r, f), at(r, n), at(r, n, _trayHigh)]),
        fill(mixed(_slate, Colors.white, .12)),
      );
  }

  void _trayFront() {
    final l = _tray - _trayWide / 2, r = _tray + _trayWide / 2;
    const f = _trayFar, n = _trayNear;
    final a = at(l, n, _trayHigh * .62), b = at(r, n, _trayHigh * .62);
    c
      ..drawPath(shape([a, b, at(r, n), at(l, n)]), fill(_navy))
      ..drawLine(a, b, pen(mixed(_slate, Colors.white, .25), 1.6))
      ..drawPath(
        Path()..addPolygon([
          at(l, n, _trayHigh),
          at(l, f, _trayHigh),
          at(r, f, _trayHigh),
          at(r, n, _trayHigh),
        ], false),
        pen(mixed(_slate, Colors.white, .25), 1.6),
      );
  }

  /// The sheet goes over into the tray, and gets its tick there.
  void _given() {
    final t = look.given.clamp(0.0, 1.0);
    final way = Curves.easeInOutCubic.transform((t / .72).clamp(0, 1));
    final seal = ((t - .74) / .26).clamp(0.0, 1.0);
    final over = way < .86;
    _trayBack();
    if (over) _trayFront();
    _sheet(
      ui.lerpDouble(_mine, _tray, way)!,
      ui.lerpDouble(1.24, 1.335, way)!,
      turn: ui.lerpDouble(-.05, .02, way)!,
      up: 5 * way + 34 * math.sin(math.pi * way) + .01,
    );
    if (!over) _trayFront();
    if (seal > 0) {
      final middle = at(_tray, _trayNear, _trayHigh * .42);
      final r = 12.5 * s * Curves.easeOutBack.transform(seal);
      c
        ..drawCircle(middle + Offset(1.4 * s, 2 * s), r, shade(.24))
        ..drawCircle(middle, r, fill(_paper))
        ..drawCircle(middle, r * .84, fill(_green));
      if (seal > .35) {
        c.drawPath(
          Path()
            ..moveTo(middle.dx - r * .38, middle.dy + r * .02)
            ..lineTo(middle.dx - r * .10, middle.dy + r * .31)
            ..lineTo(middle.dx + r * .42, middle.dy - r * .30),
          pen(_paper, 2.7),
        );
      }
    }
  }

  /// A frame that stands on the desk, with the subject of the course.
  void _picture(({Subject subject, int variant}) frame) {
    final foot = at(-_wide * .5 + 58, 1.5);
    final side = 46.0 * s, rim = 3.4 * s;
    // Nothing stands behind words.
    if (foot.dy - side - rim * 2 < look.calm.height + 6) return;

    final box = Rect.fromLTWH(
      math.max(foot.dx - side / 2, 22 * s),
      foot.dy - side - rim,
      side,
      side,
    );
    c
      ..drawPath(
        shape([
          box.bottomLeft + Offset(-rim, rim),
          box.bottomRight + Offset(rim, rim),
          box.bottomRight + Offset(rim + 13 * s, rim + 5 * s),
          box.bottomLeft + Offset(9 * s, rim + 5 * s),
        ]),
        shade(.22),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(box.inflate(rim), Radius.circular(3 * s)),
        fill(_frame),
      )
      ..save()
      ..translate(box.left, box.top)
      ..clipRect(Offset.zero & box.size);
    SubjectPainter(
      frame.subject,
      variant: frame.variant,
      ground: look.wall,
      dark: dark,
    ).paint(c, box.size);
    c.restore();
  }

  /// Not where words are.
  void _lamp() {
    final foot = _lampFoot;
    if (foot.dy - 70 * s < look.calm.height &&
        foot.dx - 36 * s < look.calm.width) {
      return;
    }
    final post = pen(_navy, 2.6);
    final knee = foot + Offset(9 * s, -34 * s);
    final head = foot + Offset(-17 * s, -52 * s);
    if (lamp > .05) {
      paintGlow(
        c,
        head + Offset(-5 * s, 20 * s),
        60 * s,
        46 * s,
        lampWarm,
        .5 * lamp,
      );
    }
    c
      ..drawOval(
        Rect.fromCenter(
          center: foot + Offset(3 * s, 1.5 * s),
          width: 36 * s,
          height: 9 * s,
        ),
        shade(.24),
      )
      ..drawOval(
        Rect.fromCenter(center: foot, width: 29 * s, height: 7.4 * s),
        fill(_navy),
      )
      ..drawPath(
        Path()
          ..moveTo(foot.dx, foot.dy)
          ..lineTo(knee.dx, knee.dy)
          ..lineTo(head.dx + 5 * s, head.dy - 6 * s),
        post,
      )
      ..drawCircle(knee, 2.6 * s, fill(_slate))
      ..save()
      ..translate(head.dx, head.dy)
      ..rotate(.34)
      ..scale(s)
      ..drawPath(
        Path()
          ..moveTo(-15, 7)
          ..quadraticBezierTo(-12, -9, 0, -10)
          ..quadraticBezierTo(12, -9, 15, 7)
          ..close(),
        fill(_gold),
      )
      ..drawPath(
        Path()
          ..moveTo(4, -9.4)
          ..quadraticBezierTo(12.4, -7, 15, 7)
          ..lineTo(7, 7)
          ..quadraticBezierTo(8, -3, 4, -9.4)
          ..close(),
        fill(const Color(0xFFD48F2F)),
      )
      ..drawOval(
        const Rect.fromLTRB(-13, 4.6, 13, 9),
        Paint()
          ..color = lamp > .05
              ? mixed(const Color(0xFFFFF3D6), lampNear, lamp)
              : const Color(0xFFFFF3D6),
      )
      ..restore();
  }

  void _mug(Offset foot) {
    c
      ..drawOval(
        Rect.fromCenter(
          center: foot + Offset(5 * s, 0),
          width: 40 * s,
          height: 10 * s,
        ),
        shade(.22),
      )
      ..drawPath(
        Path()..addArc(
          Rect.fromCenter(
            center: foot + Offset(15 * s, -15 * s),
            width: 15 * s,
            height: 16 * s,
          ),
          -1.5,
          3.1,
        ),
        pen(_coral, 3.6),
      )
      ..drawRRect(
        RRect.fromLTRBAndCorners(
          foot.dx - 14 * s,
          foot.dy - 27 * s,
          foot.dx + 14 * s,
          foot.dy + 1 * s,
          bottomLeft: Radius.circular(7 * s),
          bottomRight: Radius.circular(7 * s),
        ),
        fill(_coral),
      )
      ..drawOval(
        Rect.fromCenter(
          center: foot + Offset(0, -27 * s),
          width: 28 * s,
          height: 7 * s,
        ),
        fill(const Color(0xFFF4C9A8)),
      )
      ..drawOval(
        Rect.fromCenter(
          center: foot + Offset(0, -26.6 * s),
          width: 23 * s,
          height: 5 * s,
        ),
        fill(const Color(0xFF5A3524)),
      );
  }
}
