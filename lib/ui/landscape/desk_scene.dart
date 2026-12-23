import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'mountain_relief.dart';
import 'scene_light.dart';

/// What lies on the desk of a [DeskPainter].
enum DeskScene {
  courses(Color(0xFF2C6A65), -13, 130),
  mail(Color(0xFF2C5690), 0, 124),
  results(Color(0xFF6A3450), -12, 112),
  fees(Color(0xFF4B6A3C), 11, 154),
  timetable(Color(0xFFA6503A), 2, 158),
  exams(Color(0xFF3F5F8A), -4, 128),
  reminders(Color(0xFF3B3A6E), 5, 134),
  polls(Color(0xFF7A4568), -7, 122),
  services(Color(0xFF2B5F78), -2, 146),
  questions(Color(0xFFB0683A), 0, 142),
  news(Color(0xFF8C5A33), 1, 130),
  loans(Color(0xFF35574A), -12, 118),
  notices(Color(0xFF45577E), 0, 158),
  card(Color(0xFF24476F), 0, 118),
  map(Color(0xFF8A5A78), -4, 152);

  const DeskScene(this.wall, this._middle, this._wide);

  final Color wall;

  /// Where the thing itself is, and the room it needs, from close by.
  final double _middle, _wide;
}

/// A desk at a window with the mountain in it, cut from paper. It is the same
/// desk on every page that asks for a sign-in, and what lies on it shows what
/// the page is about. Nothing on it can be read, so that nobody takes it for
/// their own marks or mail.
class DeskPainter extends CustomPainter {
  const DeskPainter(this.scene, {required this.dark, this.close = false});

  final DeskScene scene;

  /// Ridge's night look: dusk outside, and the lamp is lit.
  final bool dark;

  /// Only the thing itself, for a small card.
  final bool close;

  /// The height that everything is measured for.
  static const height = 150.0;

  /// The least width that shows the thing, and with it some of the window.
  static const _least = 264.0;

  /// The same in a tall box, which would leave an empty wall above.
  static const _tallLeast = 212.0;

  static const _desk = 117.0;
  static const _paper = Color(0xFFFFFAEE);
  static const _ink = Color(0xFF24344A);
  static const _faint = Color(0xFFB9C4CC);
  static const _red = Color(0xFFC8533F);
  static const _gold = Color(0xFFF2B544);
  static const _blue = Color(0xFF3D73B4);
  static const _green = Color(0xFF3F8A74);
  static const _plum = Color(0xFF8A4B78);
  static const _coral = Color(0xFFE08A6A);
  static const _pigments = [_blue, _coral, _green, _gold, _plum, _red];

  Color _own(Color color) =>
      dark ? mixed(color, const Color(0xFF2E2324), .22) : color;
  Paint _fill(Color color) => Paint()..color = _own(color);
  Paint _line(Color color, double wide) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = wide
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = _own(color);

  static final _shadow = Paint()..color = Colors.black.withValues(alpha: .2);

  void _box(
    Canvas c,
    double l,
    double t,
    double r,
    double b,
    Color color, [
    double round = 0,
  ]) => c.drawRRect(
    RRect.fromLTRBR(l, t, r, b, Radius.circular(round)),
    _fill(color),
  );

  /// A sheet with its shadow.
  void _sheet(
    Canvas c,
    double l,
    double t,
    double r,
    double b, [
    Color color = _paper,
    double round = 2,
  ]) {
    c.drawRRect(
      RRect.fromLTRBR(l + 1, t + 3, r + 1.6, b + 3, Radius.circular(round)),
      _shadow,
    );
    _box(c, l, t, r, b, color, round);
  }

  void _shape(Canvas c, List<Offset> points, Color color) =>
      c.drawPath(Path()..addPolygon(points, true), _fill(color));

  /// Lines of writing that say nothing.
  void _words(
    Canvas c,
    double l,
    double t,
    List<double> lengths, {
    double gap = 6,
    double wide = 1.8,
    Color color = _faint,
  }) {
    final path = Path();
    for (final (i, long) in lengths.indexed) {
      path
        ..moveTo(l, t + i * gap)
        ..relativeLineTo(long, 0);
    }
    c.drawPath(path, _line(color, wide));
  }

  void _turned(Canvas c, Offset at, double turn, void Function() paint) {
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(turn);
    paint();
    c.restore();
  }

  void _tick(Canvas c, Offset at, double size, Color color, double wide) =>
      c.drawPath(
        Path()
          ..moveTo(at.dx - size, at.dy)
          ..lineTo(at.dx - size * .25, at.dy + size * .7)
          ..lineTo(at.dx + size, at.dy - size * .75),
        _line(color, wide),
      );

  @override
  void paint(Canvas canvas, Size size) {
    final least = close
        ? scene._wide
        : size.height > size.width * .7
        ? _tallLeast
        : _least;
    final scale = math.min(size.height / height, size.width / least);
    final w = size.width / scale, above = size.height / scale - height;
    canvas
      ..clipRect(Offset.zero & size)
      ..scale(scale)
      ..translate(0, above);
    final m = w / 2 - (close ? scene._middle : 0);
    _room(canvas, w, m, above);
    canvas.translate(m, 0);
    switch (scene) {
      case DeskScene.courses:
        _courses(canvas);
      case DeskScene.mail:
        _mail(canvas);
      case DeskScene.results:
        _results(canvas);
      case DeskScene.fees:
        _fees(canvas);
      case DeskScene.timetable:
        _timetable(canvas);
      case DeskScene.exams:
        _exams(canvas);
      case DeskScene.reminders:
        _reminders(canvas);
      case DeskScene.polls:
        _polls(canvas);
      case DeskScene.services:
        _services(canvas);
      case DeskScene.questions:
        _questions(canvas);
      case DeskScene.news:
        _news(canvas);
      case DeskScene.loans:
        _loans(canvas);
      case DeskScene.notices:
        _notices(canvas);
      case DeskScene.card:
        _card(canvas);
      case DeskScene.map:
        _map(canvas);
    }
  }

  @override
  bool shouldRepaint(DeskPainter old) =>
      old.scene != scene || old.dark != dark || old.close != close;

  void _room(Canvas c, double w, double m, double above) {
    final wall = _own(scene.wall);
    c.drawRect(
      Rect.fromLTRB(0, -above, w, _desk + 1),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, -above),
          const Offset(0, _desk),
          [mixed(wall, Colors.black, .16), mixed(wall, Colors.white, .07)],
        ),
    );
    if (!close) {
      _window(c, Rect.fromLTRB(m - 166, 14, m - 78, 88));
      _shelf(c, m + 92, 60, w);
    }
    c
      ..drawRect(
        Rect.fromLTRB(0, _desk, w, height),
        _fill(const Color(0xFFC98C5A)),
      )
      ..drawRect(
        Rect.fromLTRB(0, _desk, w, _desk + 1.8),
        _fill(const Color(0xFFEABF8E)),
      )
      ..drawRect(
        Rect.fromLTRB(0, 141, w, height),
        _fill(const Color(0xFFA96C43)),
      );
    if (!close) {
      _lamp(c, m + 134);
    } else if (dark) {
      paintGlow(c, Offset(m + 40, 96), 90, 70, lampWarm, .3);
    }
  }

  void _window(Canvas c, Rect box) {
    _box(
      c,
      box.left - 4,
      box.top - 4,
      box.right + 4,
      box.bottom + 4,
      const Color(0xFFF6E9D2),
      2.5,
    );
    c
      ..save()
      ..clipRect(box)
      ..drawRect(
        box,
        Paint()
          ..shader = ui.Gradient.linear(
            box.topLeft,
            box.bottomLeft,
            dark
                ? const [
                    Color(0xFF22395F),
                    Color(0xFF6A5E8A),
                    Color(0xFFDE9F80),
                  ]
                : const [
                    Color(0xFF9CC6E4),
                    Color(0xFFCFE2EA),
                    Color(0xFFF7E3BD),
                  ],
            const [0, .6, 1],
          ),
      )
      ..drawCircle(
        box.topLeft + const Offset(66, 19),
        6.5,
        Paint()
          ..color = dark ? const Color(0xFFFFE9BF) : const Color(0xFFFFFBEB),
      );
    const wide = 128.0, high = 27.0;
    c
      ..save()
      ..translate(box.left - 14, box.bottom - 15 - high)
      ..scale(wide / MountainRelief.width, high / MountainRelief.height)
      ..drawPicture(
        MountainRelief.on(
          dark ? const Color(0xFF454C74) : const Color(0xFF8FA5B8),
        ).bright,
      )
      ..restore();
    for (final (y, bow, color) in [
      (17.0, 5.0, const Color(0xFF7FA58C)),
      (9.0, -4.0, const Color(0xFF55836F)),
    ]) {
      c.drawPath(
        Path()
          ..moveTo(box.left, box.bottom - y)
          ..cubicTo(
            box.left + 30,
            box.bottom - y - bow,
            box.left + 60,
            box.bottom - y + bow,
            box.right,
            box.bottom - y - bow * .4,
          )
          ..lineTo(box.right, box.bottom)
          ..lineTo(box.left, box.bottom)
          ..close(),
        Paint()
          ..color = dark ? mixed(color, const Color(0xFF14253C), .6) : color,
      );
    }
    c.restore();
    _box(
      c,
      box.center.dx - 1.6,
      box.top,
      box.center.dx + 1.6,
      box.bottom,
      const Color(0xFFF6E9D2),
    );
    _box(
      c,
      box.left - 9,
      box.bottom + 2,
      box.right + 9,
      box.bottom + 7,
      const Color(0xFFFFF6E3),
      1,
    );
  }

  /// Books and a plant, over the lamp.
  void _shelf(Canvas c, double l, double y, double r) {
    _box(c, l, y, r + 4, y + 4, const Color(0xFFC98C5A), 1);
    c.drawRect(Rect.fromLTRB(l, y + 4, r, y + 6), _shadow);
    var x = l + 6;
    for (final (wide, high, color) in const [
      (7.0, 26.0, _coral),
      (5.0, 30.0, _paper),
      (8.0, 24.0, _gold),
      (6.0, 28.0, _blue),
    ]) {
      _box(c, x, y - high, x + wide, y, color, .8);
      x += wide + .8;
    }
    _plant(c, l + 60, y, .74);
  }

  void _plant(Canvas c, double x, double y, double s) {
    for (final (turn, long) in const [
      (-.95, 24.0),
      (-.48, 32.0),
      (.04, 35.0),
      (.54, 31.0),
      (1.0, 23.0),
    ]) {
      _turned(c, Offset(x, y - 11 * s), turn, () {
        final h = long * s;
        c.drawPath(
          Path()
            ..moveTo(0, 0)
            ..cubicTo(-7 * s, -h * .4, -5.4 * s, -h * .8, 0, -h)
            ..cubicTo(5.4 * s, -h * .8, 7 * s, -h * .4, 0, 0),
          _fill(
            turn.abs() < .3 ? const Color(0xFF7DB993) : const Color(0xFF559A7C),
          ),
        );
      });
    }
    _shape(c, [
      Offset(x - 9 * s, y - 13 * s),
      Offset(x + 9 * s, y - 13 * s),
      Offset(x + 6.4 * s, y),
      Offset(x - 6.4 * s, y),
    ], const Color(0xFFE9D9BE));
  }

  void _lamp(Canvas c, double x) {
    final head = Offset(x - 22, 86);
    if (dark) paintGlow(c, head + const Offset(-6, 24), 62, 40, lampWarm, .6);
    c
      ..drawPath(
        Path()
          ..moveTo(x, _desk)
          ..lineTo(x + 4, 97)
          ..lineTo(head.dx + 4, head.dy - 6),
        _line(const Color(0xFF1C2B40), 2.2),
      )
      ..drawRRect(
        RRect.fromLTRBR(
          x - 11,
          _desk - 3,
          x + 11,
          _desk + 1,
          const Radius.circular(2),
        ),
        _fill(const Color(0xFF1C2B40)),
      );
    _turned(c, head, .32, () {
      c
        ..drawPath(
          Path()
            ..moveTo(-12, 5)
            ..quadraticBezierTo(-10, -8, 0, -8.6)
            ..quadraticBezierTo(10, -8, 12, 5)
            ..close(),
          _fill(_gold),
        )
        ..drawOval(
          const Rect.fromLTRB(-10, 3.4, 10, 6.6),
          Paint()..color = dark ? lampNear : const Color(0xFFFFF3D6),
        );
    });
  }

  void _mug(Canvas c, double x, [Color color = _coral]) {
    // Beside the thing, so from close by there is no room for it.
    if (close && x.abs() > 70) return;
    c.drawArc(
      Rect.fromCenter(center: Offset(x + 5.6, _desk - 5), width: 7, height: 7),
      -math.pi / 2,
      math.pi,
      false,
      _line(color, 1.7),
    );
    _box(c, x - 5, _desk - 12, x + 5, _desk + 1, color, 1.8);
    _box(c, x - 5, _desk - 12, x + 5, _desk - 10, _paper, 1);
  }

  /// Lying books, from the lowest up.
  void _stack(Canvas c, double x, List<(double, double, Color)> books) {
    var y = _desk + 1.0;
    for (final (wide, shift, color) in books) {
      final l = x - wide / 2 + shift;
      _box(c, l, y - 9, l + wide, y, color, 1.6);
      _box(c, l + wide - 7, y - 7.4, l + wide - .4, y - 1.6, _paper, .6);
      _box(c, l + 7, y - 9, l + 9.4, y, _paper.withValues(alpha: .7));
      y -= 9;
    }
  }

  void _courses(Canvas c) {
    if (!close) {
      // The month on the wall, with one day marked.
      _turned(c, const Offset(66, 38), .035, () {
        _sheet(c, -24, -25, 24, 26);
        _box(c, -24, -25, 24, -15, _red, 2);
        for (var x = -16.0; x <= 16; x += 8) {
          _box(c, x - .8, -28, x + .8, -21, const Color(0xFFE6EDF2), .8);
        }
        for (var i = 0; i < 24; i++) {
          final at = Offset(-17.5 + i % 6 * 7, -8.6 + i ~/ 6 * 8.2);
          _box(
            c,
            at.dx - 2.4,
            at.dy - 2.2,
            at.dx + 2.4,
            at.dy + 2.2,
            i == 15 ? _gold : const Color(0xFFD9DFDF),
            1,
          );
          if (i == 15) c.drawCircle(at, 6, _line(_red, 1.7));
        }
      });
      _stack(c, 72, const [(52, 0, _blue), (46, -2, _coral), (38, 3, _green)]);
    }
    // The laptop, open at the student's courses.
    const l = -62.0, r = 36.0;
    c.drawRRect(
      RRect.fromLTRBR(l + 1, 45, r + 3, 112, const Radius.circular(5)),
      _shadow,
    );
    _box(c, l, 42, r, 112, const Color(0xFF1B2A40), 5);
    _box(c, l + 4, 46, r - 4, 108, _paper, 2);
    _box(c, l + 4, 46, r - 4, 54, const Color(0xFFDCE8EE), 2);
    _words(c, l + 9, 50, const [22], color: _ink, wide: 2.2);
    c.drawCircle(const Offset(r - 10, 50), 2.2, _fill(_coral));
    for (final (i, color) in const [_blue, _plum, _green].indexed) {
      final x = l + 9 + i * 27.6;
      _box(c, x, 58, x + 25, 82, color, 2.4);
      _shape(c, [
        Offset(x, 81),
        Offset(x, 74),
        Offset(x + 8, 69),
        Offset(x + 15, 70),
        Offset(x + 25, 76),
        Offset(x + 25, 81),
      ], mixed(color, Colors.black, .22));
      _words(c, x + 4, 63, const [12], color: _paper);
    }
    for (final (i, color) in const [_gold, _coral].indexed) {
      final y = 90.0 + i * 10;
      _box(c, l + 9, y - 3.6, l + 17, y + 3.6, color, 1.6);
      _words(c, l + 22, y, [i == 0 ? 42 : 34], wide: 2);
      _tick(c, Offset(r - 13, y), 2.8, i == 0 ? _green : _faint, 1.6);
    }
    _shape(c, const [
      Offset(l - 1, 111.6),
      Offset(r + 1, 111.6),
      Offset(r + 9, 118.6),
      Offset(l - 9, 118.6),
    ], const Color(0xFFD5DDE2));
    _box(c, l - 9, 118, r + 9, 120.6, const Color(0xFFA9B6BE), 1.2);
    _mug(c, -88, _gold);
  }

  /// A closed envelope, [wide] across, around the middle.
  void _envelope(Canvas c, double wide, Color color) {
    final x = wide / 2, y = wide * .31;
    _sheet(c, -x, -y, x, y, color, 2.4);
    c.drawPath(
      Path()
        ..moveTo(-x + 1.4, -y + 1.6)
        ..lineTo(0, y * .28)
        ..lineTo(x - 1.4, -y + 1.6),
      _line(mixed(color, _ink, .3), 1.4),
    );
  }

  void _mail(Canvas c) {
    if (!close) {
      // Two more on their way in.
      for (final (at, turn, wide, color) in const [
        (Offset(58, 30), .2, 38.0, Color(0xFFF7D9A8)),
        (Offset(74, 60), -.16, 26.0, Color(0xFFBFD8EE)),
      ]) {
        _turned(c, at, turn, () => _envelope(c, wide, color));
      }
    }
    // The open one, with its letter and what came with it.
    _shape(c, const [
      Offset(-52, 78),
      Offset(0, 40),
      Offset(52, 78),
    ], const Color(0xFFE3CFA9));
    _turned(c, const Offset(20, 60), .15, () {
      _sheet(c, -20, -30, 20, 34, const Color(0xFFCFE2EA));
      _shape(c, const [
        Offset(-14, 6),
        Offset(-4, -10),
        Offset(3, -1),
        Offset(7, -6),
        Offset(14, 6),
      ], const Color(0xFF6E97A8));
      c.drawCircle(const Offset(8, -17), 3.6, _fill(_gold));
    });
    _turned(c, const Offset(-9, 60), -.05, () {
      _sheet(c, -31, -40, 31, 40);
      c.drawCircle(const Offset(-18, -27), 6.4, _fill(_blue));
      _words(
        c,
        -7,
        -30,
        const [22, 14],
        color: _ink.withValues(alpha: .55),
        gap: 5.6,
      );
      _words(c, -24, -12, const [46, 42, 47, 30]);
    });
    c.drawPath(
      Path()
        ..moveTo(-52, 78)
        ..lineTo(0, 106)
        ..lineTo(52, 78)
        ..lineTo(52, 120)
        ..lineTo(-52, 120)
        ..close(),
      _fill(const Color(0xFFF7E6C6)),
    );
    _shape(c, const [
      Offset(-52, 120),
      Offset(-6, 94),
      Offset(0, 91.6),
      Offset(6, 94),
      Offset(52, 120),
    ], const Color(0xFFFFF3DA));
    c.drawPath(
      Path()
        ..moveTo(-51, 119)
        ..lineTo(-6, 94)
        ..quadraticBezierTo(0, 90.8, 6, 94)
        ..lineTo(51, 119),
      _line(const Color(0xFFDDC79E), 1.3),
    );
    _mug(c, -80);
  }

  void _results(Canvas c) {
    if (!close) {
      // A cap on the books of all these years.
      _stack(c, 74, const [(58, 0, _green), (52, 2, _gold), (56, -2, _blue)]);
      _shape(c, const [
        Offset(58, 80),
        Offset(90, 80),
        Offset(88, 90),
        Offset(60, 90),
      ], const Color(0xFF16243A));
      _shape(c, const [
        Offset(42, 74),
        Offset(74, 64),
        Offset(106, 74),
        Offset(74, 84),
      ], const Color(0xFF22344F));
      c
        ..drawPath(
          Path()
            ..moveTo(74, 74)
            ..lineTo(100, 77)
            ..lineTo(100, 88),
          _line(_gold, 1.6),
        )
        ..drawCircle(const Offset(100, 90), 2.4, _fill(_gold));
    }
    // Year by year, and how far each course came.
    _turned(c, const Offset(-14, 70), -.03, () {
      _sheet(c, -44, -49, 44, 50);
      _words(c, -35, -39, const [30], color: _ink, wide: 2.6);
      _words(c, -35, -32, const [20]);
      for (final (i, (long, name, color)) in const [
        (52.0, 26.0, _blue),
        (38.0, 34.0, _coral),
        (60.0, 22.0, _green),
        (45.0, 30.0, _plum),
      ].indexed) {
        final y = -18.0 + i * 15.6;
        _words(c, -35, y, [name]);
        _box(c, -35.8, y + 4, 35, y + 9, const Color(0xFFEDE4D2), 2.5);
        _box(c, -35.8, y + 4, -35 + long, y + 9, color, 2.5);
      }
      for (final side in const [-1.0, 1.0]) {
        _shape(c, [
          const Offset(33, -36),
          Offset(33 + side * 9, -19),
          Offset(33 + side * 4, -21),
          const Offset(33, -17),
        ], const Color(0xFFA8402F));
      }
      c
        ..drawCircle(const Offset(33, -39), 9.6, _fill(_red))
        ..drawCircle(const Offset(33, -39), 6.4, _fill(_gold));
      _tick(c, const Offset(33, -39), 3, _paper, 1.8);
    });
    _mug(c, -86, _gold);
  }

  void _fees(Canvas c) {
    _turned(c, const Offset(-20, 70), -.06, () {
      _sheet(c, -36, -47, 36, 50);
      _words(c, -27, -37, const [26], color: _ink, wide: 2.6);
      for (final (i, (long, sum)) in const [
        (30.0, 14.0),
        (24.0, 11.0),
        (33.0, 14.0),
        (27.0, 11.0),
        (22.0, 14.0),
      ].indexed) {
        final y = -24.0 + i * 9;
        _words(c, -27, y, [long]);
        _words(c, 27 - sum, y, [sum], color: _blue);
      }
      _box(c, -30, 23, 30, 37, const Color(0xFFF7DFA9), 3);
      _words(c, -24, 30, const [18], color: _ink, wide: 2.4);
      _words(c, 6, 30, const [18], color: _ink, wide: 3);
    });
    // Coins, and the card to pay with.
    for (final (x, many, color) in const [
      (76.0, 5, _gold),
      (56.0, 3, Color(0xFFD9DEE0)),
    ]) {
      for (var i = 0; i < many; i++) {
        final y = _desk - i * 4.6;
        c
          ..drawOval(
            Rect.fromCenter(center: Offset(x, y), width: 21, height: 8),
            _fill(mixed(color, Colors.black, .26)),
          )
          ..drawOval(
            Rect.fromCenter(center: Offset(x, y - 2.4), width: 21, height: 8),
            _fill(color),
          );
      }
    }
    _turned(c, const Offset(36, 70), .2, () {
      _sheet(c, -31, -20, 31, 20, _blue, 5);
      _box(c, -31, -12, 31, -5, const Color(0xFF1B2A40));
      _box(c, -24, 1, -13, 9, _gold, 1.8);
      _words(c, -24, 14, const [14], color: _paper, wide: 2);
      _words(c, 6, 14, const [18], color: _paper, wide: 2);
    });
    _mug(c, -86);
  }

  void _timetable(Canvas c) {
    _sheet(c, -66, 10, 70, 100, _paper, 3);
    for (var day = 0; day < 5; day++) {
      final x = -49 + day * 23.2;
      _box(c, x, 17, x + 20, 22, day == 2 ? _gold : const Color(0xFFCFDDE5), 2);
    }
    for (var hour = 0; hour < 6; hour++) {
      _words(c, -60, 30 + hour * 12, const [6], wide: 1.6);
    }
    for (final (day, from, long, color) in const [
      (0, 0.0, 14.0, _blue),
      (0, 30.0, 22.0, _green),
      (1, 12.0, 22.0, _coral),
      (1, 48.0, 16.0, _plum),
      (2, 0.0, 22.0, _green),
      (2, 36.0, 14.0, _blue),
      (3, 18.0, 14.0, _plum),
      (3, 42.0, 22.0, _coral),
      (4, 0.0, 14.0, _coral),
      (4, 24.0, 30.0, _blue),
    ]) {
      final x = -49 + day * 23.2, y = 27 + from;
      _box(c, x, y, x + 20, y + long, color, 2.4);
      _words(c, x + 3.6, y + 4.6, const [9], color: _paper, wide: 1.6);
    }
    // Pens in a cup.
    for (final (x, turn, color) in const [
      (-50.0, -.16, _gold),
      (-46.0, .06, _blue),
      (-42.0, .24, _coral),
    ]) {
      _turned(c, Offset(x, 110), turn, () {
        _box(c, -1.8, -23, 1.8, 4, color, 1.2);
        _shape(c, const [
          Offset(-1.8, -23),
          Offset(1.8, -23),
          Offset(0, -28),
        ], _paper);
      });
    }
    _box(c, -56, 102, -36, 119, const Color(0xFFE9D9BE), 2);
    _stack(c, 30, const [(62, 0, _blue), (50, 4, _gold)]);
    _mug(c, -86);
  }

  void _exams(Canvas c) {
    _clock(
      c,
      const Offset(38, 36),
      22,
      const Offset(0, -9),
      const Offset(13, 0),
    );
    // The answer book, and the pen beside it.
    _turned(c, const Offset(-22, 72), -.05, () {
      _sheet(c, -33, -44, 41, 48, const Color(0xFFE9DEC8));
      _sheet(c, -38, -47, 36, 48);
      _box(c, -38, -47, 36, -33, _gold, 2);
      _words(c, -29, -40, const [30], color: _ink, wide: 2.6);
      for (final (i, wide) in const [52.0, 46.0, 54.0, 38.0].indexed) {
        final y = -20.0 + i * 16;
        c.drawCircle(Offset(-27, y + 2), 3.4, _fill(_pigments[i]));
        _words(c, -18, y, [wide - 8, wide - 22], gap: 5.4);
      }
    });
    _turned(c, const Offset(34, 92), .5, () {
      _sheet(c, -3.4, -30, 3.4, 26, _red, 3);
      _box(c, -3.4, 8, 3.4, 12, _paper);
      _shape(c, const [Offset(-3, 25), Offset(3, 25), Offset(0, 33)], _ink);
    });
    _mug(c, -86);
    if (!close) _stack(c, 78, const [(50, 0, _green), (42, 3, _coral)]);
  }

  /// A round face, with its hands where [hour] and [minute] end.
  void _clock(Canvas c, Offset at, double r, Offset hour, Offset minute) {
    c
      ..drawCircle(at + const Offset(1, 3), r, _shadow)
      ..drawCircle(at, r, _fill(const Color(0xFF16243A)))
      ..drawCircle(at, r * .84, _fill(_paper));
    for (var i = 0; i < 12; i++) {
      _turned(c, at, i * math.pi / 6, () {
        c.drawLine(
          Offset(0, -r * .72),
          Offset(0, -r * (i % 3 == 0 ? .58 : .66)),
          _line(_ink, i % 3 == 0 ? 1.8 : 1.1),
        );
      });
    }
    c
      ..drawLine(at, at + hour, _line(_ink, 2.6))
      ..drawLine(at, at + minute, _line(_ink, 1.8))
      ..drawCircle(at, 2, _fill(_red));
  }

  void _reminders(Canvas c) {
    // The phone says it as well.
    _turned(c, const Offset(46, 82), .1, () {
      _sheet(c, -17, -34, 17, 35, const Color(0xFF16243A), 5);
      _box(c, -14.4, -30, 14.4, 31, const Color(0xFF5C8DC6), 3);
      _words(c, -7, -21, const [14], color: _paper, wide: 3);
      for (final (y, color) in const [(-12.0, _gold), (4.0, _coral)]) {
        _box(c, -11.6, y, 11.6, y + 13, _paper, 2.4);
        c.drawCircle(Offset(-7, y + 6.5), 2.4, _fill(color));
        _words(c, -2, y + 4.6, const [10, 7], gap: 4, wide: 1.4);
      }
    });
    const at = Offset(-18, 80);
    for (final side in const [-1.0, 1.0]) {
      _turned(c, at, side * -.6, () {
        _box(c, -3.6, 28, 3.6, 43, const Color(0xFF16243A), 2);
      });
      _turned(c, at, side * .62, () {
        c.drawPath(
          Path()
            ..moveTo(-13, -36)
            ..arcToPoint(
              const Offset(13, -36),
              radius: const Radius.circular(13),
            )
            ..close(),
          _fill(_gold),
        );
        for (final radius in const [20.0, 26.0]) {
          c.drawArc(
            Rect.fromCircle(center: const Offset(0, -36), radius: radius),
            -math.pi / 2 - .42,
            .84,
            false,
            _line(_paper.withValues(alpha: .7), 1.7),
          );
        }
      });
    }
    c
      ..drawCircle(at + const Offset(1, 3), 33, _shadow)
      ..drawCircle(at, 33, _fill(_red));
    // A quarter to nine.
    _clock(c, at, 28, const Offset(-10.6, 4.6), const Offset(-17.6, 0));
    _mug(c, -88);
  }

  void _polls(Canvas c) {
    _sheet(c, -58, 22, 44, 119, _paper, 5);
    _words(c, -47, 34, const [58], color: _ink, wide: 2.8);
    for (final (i, (long, name, color)) in const [
      (66.0, 40.0, _green),
      (38.0, 28.0, _blue),
      (22.0, 34.0, _coral),
    ].indexed) {
      final y = 50.0 + i * 22;
      final chosen = i == 0;
      c.drawCircle(
        Offset(-43, y + 3),
        6,
        chosen ? _fill(color) : _line(_faint, 1.8),
      );
      if (chosen) _tick(c, Offset(-43, y + 3), 3, _paper, 1.9);
      _words(c, -31, y - 1.6, [name]);
      _box(c, -32, y + 4, 36, y + 10, const Color(0xFFEDE4D2), 3);
      _box(c, -32, y + 4, -32 + long, y + 10, color, 3);
    }
    if (!close) {
      // What others say.
      for (final (box, tail, color) in const [
        (Rect.fromLTRB(50, 22, 88, 45), Offset(60, 53), _gold),
        (Rect.fromLTRB(56, 62, 92, 84), Offset(84, 92), _coral),
      ]) {
        _bubble(c, box, tail, color);
        for (var i = 0; i < 3; i++) {
          c.drawCircle(box.center + Offset(i * 8 - 8, 0), 2.2, _fill(_paper));
        }
      }
    }
    _mug(c, -82, _blue);
  }

  void _bubble(Canvas c, Rect box, Offset tail, Color color) {
    final round = RRect.fromRectAndRadius(box, const Radius.circular(7));
    c.drawRRect(round.shift(const Offset(1, 2.6)), _shadow);
    final side = tail.dx < box.center.dx ? 1.0 : -1.0;
    _shape(c, [
      Offset(tail.dx, box.bottom - 2),
      Offset(tail.dx + side * 11, box.bottom - 2),
      tail,
    ], color);
    c.drawRRect(round, _fill(color));
  }

  /// A drawer for everything, and one of them open.
  void _services(Canvas c) {
    _sheet(c, -66, 27, 62, 118, const Color(0xFFB9794D), 3);
    for (var row = 0; row < 3; row++) {
      for (var at = 0; at < 4; at++) {
        if (row == 1 && at == 2) continue;
        final x = -62 + at * 31.0, y = 31.0 + row * 28.4;
        final color = _pigments[(row * 5 + at * 2) % _pigments.length];
        _box(c, x, y, x + 28, y + 26, const Color(0xFFDDA36F), 2);
        _box(c, x + 6, y + 5, x + 22, y + 12, _paper, 1.4);
        _box(c, x + 8, y + 7.2, x + 15 + at, y + 9.8, color, 1);
        c.drawCircle(
          Offset(x + 14, y + 18.8),
          2.4,
          _fill(const Color(0xFF6B4632)),
        );
      }
    }
    const x = 0.0, y = 59.4;
    _box(c, x, y, x + 28, y + 26, const Color(0xFF4A2F22), 2);
    for (final (i, color) in const [_blue, _gold, _paper].indexed) {
      final t = y - 16 + i * 6.0;
      _sheet(c, x + 2 + i, t, x + 26 - i, y + 18, color, 1.6);
    }
    _words(c, x + 8, y + 2, const [12, 8], gap: 4.4, wide: 1.6);
    _sheet(c, x - 3, y + 11, x + 31, y + 32, const Color(0xFFF1C391), 2.4);
    c.drawCircle(
      const Offset(x + 14, y + 22),
      2.8,
      _fill(const Color(0xFF6B4632)),
    );
    _mug(c, -86);
  }

  void _questions(Canvas c) {
    _bubble(
      c,
      const Rect.fromLTRB(-62, 18, 4, 72),
      const Offset(-50, 88),
      _paper,
    );
    c
      ..drawPath(
        Path()
          ..moveTo(-38, 37)
          ..cubicTo(-38, 26, -20, 26, -20, 37)
          ..cubicTo(-20, 44, -29, 43, -29, 51),
        _line(_red, 5),
      )
      ..drawCircle(const Offset(-29, 60.6), 3.2, _fill(_red));
    _bubble(
      c,
      const Rect.fromLTRB(-20, 54, 62, 103),
      const Offset(50, 116),
      const Color(0xFFCFE2EA),
    );
    _words(
      c,
      -9,
      65,
      const [58, 50, 60, 30],
      gap: 9,
      wide: 2.6,
      color: const Color(0xFF6E8FA6),
    );
    c.drawCircle(const Offset(48, 92), 7, _fill(_green));
    _tick(c, const Offset(48, 92), 3.4, _paper, 2);
    _mug(c, -86, _green);
  }

  void _news(Canvas c) {
    _turned(c, const Offset(6, 72), .09, () {
      _sheet(c, -50, -46, 54, 47, const Color(0xFFE9DEC8));
    });
    _turned(c, const Offset(-4, 70), -.045, () {
      _sheet(c, -54, -51, 54, 48);
      _box(c, -46, -44, 46, -34, _ink, 1);
      _words(c, -28, -39, const [56], color: _paper, wide: 2.6);
      // Its picture is the view from the window.
      const box = Rect.fromLTRB(-46, -28, 12, 12);
      c
        ..save()
        ..clipRect(box)
        ..drawRect(box, _fill(const Color(0xFFF4CE93)))
        ..drawCircle(const Offset(0, -17), 5, _fill(_paper))
        ..save()
        ..translate(-58, -17)
        ..scale(86 / MountainRelief.width, 22 / MountainRelief.height)
        ..drawPicture(MountainRelief.on(_own(const Color(0xFF6E8296))).bright)
        ..restore()
        ..drawRect(
          const Rect.fromLTRB(-46, 2, 12, 14),
          _fill(const Color(0xFF55836F)),
        )
        ..restore();
      _words(c, 18, -26, const [27, 24, 28, 22, 27, 25, 18]);
      _words(c, -46, 20, const [40], color: _ink, wide: 2.6);
      _words(c, -46, 27, const [56, 52, 40]);
      _words(c, 18, 20, const [27, 23, 26, 15]);
    });
    _mug(c, 78, _red);
  }

  void _loans(Canvas c) {
    _stack(c, -12, const [
      (96, 0, _blue),
      (84, 4, _red),
      (90, -3, _gold),
      (76, 2, _green),
      (82, -4, _plum),
    ]);
    // Open on top, where the reading stopped.
    c
      ..save()
      ..translate(-12, 0);
    for (final side in const [-1.0, 1.0]) {
      c
        ..save()
        ..scale(side, 1)
        ..drawPath(
          Path()
            ..moveTo(0, 73)
            ..cubicTo(10, 66, 26, 66, 40, 70)
            ..lineTo(36, 42)
            ..cubicTo(25, 37, 10, 38, 0, 47)
            ..close(),
          _fill(const Color(0xFFD9C5A0)),
        )
        ..drawPath(
          Path()
            ..moveTo(0, 71)
            ..cubicTo(10, 63, 25, 62, 38, 66)
            ..lineTo(34, 39)
            ..cubicTo(24, 35, 9, 36, 0, 46)
            ..close(),
          _fill(side < 0 ? _paper : const Color(0xFFF7ECD6)),
        );
      for (var i = 0; i < 3; i++) {
        final y = 48.0 + i * 6;
        c.drawPath(
          Path()
            ..moveTo(6, y + 2)
            ..quadraticBezierTo(17, y - 5, 29, y - 3),
          _line(_faint, 1.6),
        );
      }
      c.restore();
    }
    c.restore();
    if (!close) {
      // The slip with the dates.
      _turned(c, const Offset(58, 92), .1, () {
        _sheet(c, -14, -26, 14, 25);
        _box(c, -14, -26, 14, -18, _blue, 2);
        for (var i = 0; i < 4; i++) {
          _words(c, -9, -10 + i * 8, const [10]);
          _tick(c, Offset(8, -10 + i * 8), 2.4, i < 3 ? _green : _faint, 1.5);
        }
      });
    }
    _mug(c, -86);
  }

  void _notices(Canvas c) {
    _sheet(c, -70, 10, 70, 98, const Color(0xFF9A6141), 3);
    _box(c, -66, 14, 66, 94, const Color(0xFFE0B27C), 1);
    for (final (at, turn, wide, high, color, pin, lines) in const [
      (
        Offset(-42, 38),
        -.06,
        38.0,
        40.0,
        _paper,
        _red,
        [18.0, 26.0, 24.0, 26.0],
      ),
      (
        Offset(1, 34),
        .05,
        36.0,
        30.0,
        Color(0xFFF7DFA9),
        _blue,
        [24.0, 20.0, 22.0],
      ),
      (
        Offset(42, 42),
        -.04,
        34.0,
        44.0,
        Color(0xFFCFE2EA),
        _red,
        [16.0, 22.0, 20.0, 22.0],
      ),
      (
        Offset(-34, 78),
        .06,
        46.0,
        24.0,
        Color(0xFFF1C4B0),
        _green,
        [32.0, 24.0],
      ),
      (Offset(14, 72), -.05, 34.0, 36.0, _paper, _gold, [14.0, 22.0, 20.0]),
    ]) {
      _turned(c, at, turn, () {
        _sheet(c, -wide / 2, -high / 2, wide / 2, high / 2, color, 1);
        _words(
          c,
          -wide / 2 + 6,
          -high / 2 + 10,
          lines,
          gap: 6.6,
          color: mixed(color, _ink, .34),
        );
        c.drawCircle(Offset(0, -high / 2 + 3.4), 2.6, _fill(pin));
      });
    }
    _mug(c, -44, _coral);
    _stack(c, 30, const [(60, 0, _green), (50, -3, _gold)]);
  }

  void _map(Canvas c) {
    // The campus on the wall, folded in three before.
    _sheet(c, -70, 12, 58, 94, const Color(0xFFF3EBD6), 2);
    c
      ..save()
      ..clipRect(const Rect.fromLTRB(-70, 12, 58, 94));
    _shape(c, const [
      Offset(-70, 12),
      Offset(-18, 12),
      Offset(-34, 40),
      Offset(-70, 52),
    ], const Color(0xFFBCD6B4));
    _shape(c, const [
      Offset(14, 94),
      Offset(24, 70),
      Offset(58, 58),
      Offset(58, 94),
    ], const Color(0xFFCFE2EA));
    final road = Path()
      ..moveTo(-74, 76)
      ..cubicTo(-40, 74, -34, 52, -6, 54)
      ..cubicTo(18, 56, 22, 30, 62, 26);
    c.drawPath(road, _line(Colors.white, 7));
    for (final (l, t, r, b) in const [
      (-56.0, 56.0, -42.0, 64.0),
      (-28.0, 66.0, -12.0, 78.0),
      (-16.0, 32.0, 0.0, 44.0),
      (10.0, 62.0, 22.0, 74.0),
      (32.0, 40.0, 50.0, 50.0),
      (18.0, 18.0, 32.0, 28.0),
    ]) {
      _box(c, l, t, r, b, const Color(0xFFD9C9A6), 1.4);
    }
    c.drawPath(road, _line(_blue, 2.8));
    for (final x in const [-28.0, 14.0]) {
      c.drawRect(
        Rect.fromLTRB(x, 12, x + 1, 94),
        Paint()..color = const Color(0x1F402810),
      );
    }
    c.restore();
    for (final (at, color) in const [
      (Offset(-50, 72), _gold),
      (Offset(-8, 54), _red),
      (Offset(38, 31), _green),
    ]) {
      final Offset(dx: x, dy: y) = at;
      c
        ..drawPath(
          Path()
            ..moveTo(x, y)
            ..cubicTo(x - 11, y - 11, x - 8, y - 21, x, y - 21)
            ..cubicTo(x + 8, y - 21, x + 11, y - 11, x, y),
          _fill(color),
        )
        ..drawCircle(at + const Offset(0, -13.4), 3, _fill(_paper));
    }
    // A small blue bus on the desk.
    const l = -40.0, r = 24.0;
    const blue = Color(0xFF2E9BD6), glass = Color(0xFF17324C);
    c.drawOval(const Rect.fromLTRB(l - 2, 118, r + 3, 123.6), _shadow);
    _box(c, l, 97, r, 118, blue, 4);
    _box(c, l + 3, 100, r - 9, 107, glass, 1.6);
    _box(c, r - 7, 100, r - 1, 109.6, glass, 1.6);
    for (var x = l + 12; x < r - 12; x += 10) {
      _box(c, x, 100, x + 1.4, 107, blue);
    }
    _box(c, l + 2, 110.4, r - 9, 112, _paper, .6);
    _box(c, r - 3, 112, r, 114.4, _gold, .8);
    for (final x in const [l + 13, r - 13]) {
      c
        ..drawCircle(Offset(x, 118), 4.8, _fill(const Color(0xFF16243A)))
        ..drawCircle(Offset(x, 118), 2, _fill(const Color(0xFFD5DDE2)));
    }
    _mug(c, -86);
  }

  void _card(Canvas c) {
    // It hangs from its hook.
    final cord = _line(_gold, 4.4);
    c
      ..drawPath(
        Path()
          ..moveTo(0, 2)
          ..cubicTo(-28, 14, -20, 30, -3, 43),
        cord,
      )
      ..drawPath(
        Path()
          ..moveTo(0, 2)
          ..cubicTo(26, 14, 20, 30, 3, 43),
        cord,
      )
      ..drawCircle(const Offset(0, 4), 4, _fill(const Color(0xFFD5DDE2)));
    _turned(c, const Offset(0, 74), -.05, () {
      _box(c, -5, -34, 5, -24, const Color(0xFFD5DDE2), 2);
      _sheet(c, -47, -29, 47, 31, _paper, 6);
      c
        ..save()
        ..clipRRect(
          RRect.fromLTRBR(-47, -29, 47, 31, const Radius.circular(6)),
        );
      _box(c, -47, -29, 47, -13, _blue);
      _words(c, -39, -21, const [32], color: _paper, wide: 3);
      c.restore();
      _box(c, -39, -6, -13, 24, const Color(0xFFCFE2EA), 3);
      c
        ..save()
        ..clipRect(const Rect.fromLTRB(-39, -6, -13, 24))
        ..drawOval(const Rect.fromLTRB(-38, 13, -14, 36), _fill(_coral))
        ..drawCircle(const Offset(-26, 6), 6.4, _fill(const Color(0xFF7A4C36)))
        ..restore();
      _words(c, -5, -1, const [42], color: _ink, wide: 3);
      _words(c, -5, 8, const [30, 36]);
      for (final (i, wide) in const [
        2.0,
        1.0,
        3.0,
        1.0,
        2.0,
        1.0,
        1.0,
        3.0,
      ].indexed) {
        final x = -5.8 + i * 5.2;
        _box(c, x, 19, x + wide, 26, _ink);
      }
    });
    _stack(c, 30, const [(50, 0, _coral)]);
    _mug(c, -46, _gold);
  }
}
