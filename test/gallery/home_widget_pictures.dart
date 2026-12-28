import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:ridge/ui/landscape/campus_landscape_painter.dart';
import 'package:ridge/ui/landscape/campus_sky.dart';
import 'package:ridge/ui/landscape/jammie_scene.dart';
import 'package:ridge/ui/landscape/landscape_look.dart';
import 'package:ridge/ui/landscape/landscape_view.dart';
import 'package:ridge/ui/landscape/mountain_relief.dart';
import 'package:ridge/ui/landscape/paper_trees.dart';
import 'package:ridge/ui/landscape/scene_light.dart';

/// The pictures on top of the home screen widgets, as the app paints them.
///
/// Every one is [widgetPicture] units high, whatever its width, and what lies
/// over it is as high as well. So a widget can put the bus on any of the roads
/// and the students in any of the halls.
const widgetPicture = JammieRoad.height;

/// Table Mountain at [hour], or in the plain navy that a student can choose.
///
/// A widget is one sheet of paper, so the hill in front has the colour of that
/// paper and not of a page in Ridge.
class WidgetSky extends StatelessWidget {
  const WidgetSky({
    super.key,
    required this.hour,
    required this.paper,
    required this.brightness,
    required this.view,
    required this.words,
  });

  final DateTime? hour;
  final Color paper;
  final Brightness brightness;
  final LandscapeView view;

  /// Where the date is, to keep the sun and the stars away from it.
  final Rect words;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final at = hour ?? DateTime.utc(2026, 11, 15, 13);
      final scene = LandscapeScene(
        look: LandscapeLook(
          sky: (hour == null ? CampusSky.brand : CampusSky.at(at))
              .forAppearance(brightness),
          light: MountainLight.at(at, null),
          canvas: paper,
          weather: null,
        ),
        date: at,
        height: box.maxHeight,
        pan: LandscapePan.still(view),
        words: [words],
      );
      return Stack(
        fit: StackFit.expand,
        children: [
          for (final painter in [
            SkyPainter(scene),
            CloudPainter(scene),
            MountainPainter(scene),
            ForegroundPainter(scene),
          ])
            CustomPaint(painter: painter),
        ],
      );
    },
  );
}

/// The road from the Jammie page.
class WidgetRoadPainter extends CustomPainter {
  const WidgetRoadPainter(this.light);

  final SceneLight light;

  @override
  void paint(Canvas c, Size size) {
    c
      ..save()
      ..clipRect(Offset.zero & size);
    JammieRoadPainter(light, JammieStopState.empty).paint(c, size);
    // The road goes on to the foot, so that a widget can cut some of it off. The
    // bush would stand in front of the bus where there is little road.
    if (size.width > 260) {
      PaperTrees()
        ..bush(-4, size.height + 2, 84, 52, 41)
        ..bush(38, size.height + 2, 44, 27, 14)
        ..paint(c, light, leaf: const Color(0xFF355E48));
    }
    c.restore();
  }

  @override
  bool shouldRepaint(WidgetRoadPainter old) => old.light != light;
}

/// The bus alone, in the middle of what is [widgetOver] wide.
class WidgetBusPainter extends CustomPainter {
  const WidgetBusPainter(this.light);

  final SceneLight light;

  @override
  void paint(Canvas c, Size size) =>
      JammieBusPainter(light, front: 112).paint(c, size);

  @override
  bool shouldRepaint(WidgetBusPainter old) => old.light != light;
}

/// How wide the bus and the work are.
const widgetOver = 120.0;

/// A room in which somebody works, with the mountain and the hour outside. Its
/// [life] lies over it on a layer of its own.
abstract class WidgetRoomPainter extends CustomPainter {
  const WidgetRoomPainter(this.light, {required this.life});

  final SceneLight light;
  final bool life;

  static const _cream = Color(0xFFF8EBD3), _paper = Color(0xFFFFFAEE);
  static const _blue = Color(0xFF2C5690), _gold = Color(0xFFF0B03F);
  static const _red = Color(0xFFC04F3C), _green = Color(0xFF2F7D6B);
  static const _plum = Color(0xFF84466F), _navy = Color(0xFF24344A);

  /// The lamps are lit in the evening, and always in the dark theme.
  double get _lit => light.sky.isDark ? 1 : light.lamps;

  /// The room is never as dark as the road.
  Color _on(Color own) => mixed(
    mixed(
      own,
      light.sky.shade,
      (light.sky.isDark ? .10 : .02) + .20 * light.lamps,
    ),
    lampWarm,
    .10 * _lit,
  );

  Paint _fill(Color own) => Paint()..color = _on(own);
  Paint _line(Color own, double wide) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = wide
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = _on(own);

  void _box(
    Canvas c,
    double l,
    double t,
    double r,
    double b,
    Color own, [
    double round = 0,
  ]) => c.drawRRect(
    RRect.fromLTRBR(l, t, r, b, Radius.circular(round)),
    _fill(own),
  );

  void _turned(Canvas c, double x, double y, double turn, VoidCallback paint) {
    c
      ..save()
      ..translate(x, y)
      ..rotate(turn);
    paint();
    c.restore();
  }

  /// The wall from the top down to [foot].
  void _wall(Canvas c, double half, double foot, Color own) => c.drawRect(
    Rect.fromLTRB(-half, 0, half, foot),
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, Offset(0, foot), [
        mixed(_on(own), light.sky.shade, .14 + .16 * light.lamps),
        mixed(_on(own), Colors.white, .06),
      ]),
  );

  void _room(Canvas c, double half);
  void _living(Canvas c);

  @override
  void paint(Canvas c, Size size) {
    c.translate(size.width / 2, 0);
    life ? _living(c) : _room(c, size.width / 2);
  }

  @override
  bool shouldRepaint(WidgetRoomPainter old) =>
      old.light != light || old.life != life;

  /// Only one window looks at the [table]. Beside it are the sky and the hills.
  void _window(Canvas c, Rect box, {bool table = true}) {
    final sky = light.sky;
    c
      ..drawRRect(
        RRect.fromRectAndRadius(box.inflate(3.6), const Radius.circular(2)),
        _fill(_cream),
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
            const [0, .5, 1],
          ),
      );
    if (sky.stars > .1) {
      final random = math.Random(box.left.round());
      final star = Paint()
        ..color = Colors.white.withValues(alpha: .7 * sky.stars);
      for (var i = 0; i < 11; i++) {
        c.drawCircle(
          box.topLeft +
              Offset(
                random.nextDouble() * box.width,
                random.nextDouble() * box.height * .4,
              ),
          .5,
          star,
        );
      }
    }
    // The table from one side of the window to the other.
    if (table) {
      final wide = box.width * 1.34, high = wide * .158;
      c
        ..save()
        ..translate(box.left - box.width * .16, box.bottom - 11 - high)
        ..scale(wide / MountainRelief.width, high / MountainRelief.height)
        ..drawPicture(MountainRelief.on(sky.back).bright)
        ..restore();
    }
    for (final (y, bow, near) in [(13.0, 3.4, .45), (6.0, -2.6, .9)]) {
      c.drawPath(
        Path()
          ..moveTo(box.left, box.bottom - y)
          ..cubicTo(
            box.left + box.width * .34,
            box.bottom - y - bow,
            box.left + box.width * .68,
            box.bottom - y + bow,
            box.right,
            box.bottom - y - bow * .4,
          )
          ..lineTo(box.right, box.bottom)
          ..lineTo(box.left, box.bottom)
          ..close(),
        Paint()
          ..color = mixed(sky.bottom, light.on(const Color(0xFF47705A)), near),
      );
    }
    c.restore();
    _box(
      c,
      box.center.dx - 1.2,
      box.top,
      box.center.dx + 1.2,
      box.bottom,
      _cream,
    );
    _box(c, box.left, box.top + 15, box.right, box.top + 17, _cream);
    _box(
      c,
      box.left - 7,
      box.bottom + 2.4,
      box.right + 7,
      box.bottom + 6.6,
      _paper,
      1,
    );
  }
}

/// A desk at a window. The list and the open book are gone when nothing is due.
class WidgetDeskPainter extends WidgetRoomPainter {
  const WidgetDeskPainter(super.light, {required super.life});

  static const _desk = 74.0;
  static const _cream = WidgetRoomPainter._cream;
  static const _paper = WidgetRoomPainter._paper;
  static const _blue = WidgetRoomPainter._blue, _gold = WidgetRoomPainter._gold;
  static const _red = WidgetRoomPainter._red, _green = WidgetRoomPainter._green;
  static const _plum = WidgetRoomPainter._plum, _navy = WidgetRoomPainter._navy;

  @override
  void _room(Canvas c, double half) {
    _wall(c, half, _desk, const Color(0xFFBE6F50));
    paintGlow(c, const Offset(40, 46), 96, 58, lampWarm, .42 * _lit);
    _window(c, const Rect.fromLTRB(-88, 15, -14, 58));
    if (half > 140) {
      _window(c, const Rect.fromLTRB(-184, 15, -128, 58), table: false);
      _shelf(c, 116);
    }

    // The desk, and the edge that has the light.
    c
      ..drawRect(
        Rect.fromLTRB(-half, _desk, half, widgetPicture),
        _fill(const Color(0xFFC58A58)),
      )
      ..drawRect(
        Rect.fromLTRB(-half, _desk, half, _desk + 1.6),
        _fill(const Color(0xFFEFC896)),
      )
      ..drawRect(
        Rect.fromLTRB(-half, 87, half, widgetPicture),
        _fill(const Color(0xFFA2673F)),
      );
    paintGlow(c, const Offset(30, 80), 78, 9, lampNear, .55 * _lit);

    _books(c, -84);
    _mug(c, -33);
    _lamp(c, 82);
    if (half > 120) {
      _plant(c, -112);
      _pens(c, 106);
    }
    if (half > 140) _books(c, 148);
  }

  /// Lying on the desk, the largest below.
  void _books(Canvas c, double x) {
    for (final (i, (own, l, r)) in [
      (_blue, 0.0, 40.0),
      (_gold, 4.0, 37.0),
      (_plum, 1.0, 34.0),
    ].indexed) {
      final top = _desk - 6.4 * (i + 1);
      _box(c, x + l, top, x + r, top + 6.4, own, 1);
      _box(c, x + r - 7, top + 1.4, x + r, top + 5.2, _paper);
    }
  }

  void _mug(Canvas c, double x) {
    c.drawArc(
      Rect.fromCenter(center: Offset(x + 11, _desk - 5.6), width: 7, height: 7),
      -math.pi / 2,
      math.pi,
      false,
      _line(_gold, 1.8),
    );
    c.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTRB(x, _desk - 11, x + 11, _desk),
        bottomLeft: const Radius.circular(2.6),
        bottomRight: const Radius.circular(2.6),
      ),
      _fill(_gold),
    );
  }

  /// Bent over the desk, with its light on what lies there.
  void _lamp(Canvas c, double x) {
    final steel = _line(_navy, 2.2);
    c
      ..drawPath(
        Path()
          ..moveTo(x, _desk - 2)
          ..lineTo(x + 7, _desk - 30)
          ..lineTo(x - 14, _desk - 53),
        steel,
      )
      ..drawCircle(Offset(x + 7, _desk - 30), 2.4, _fill(_navy));
    _box(c, x - 9, _desk - 2.6, x + 9, _desk, _navy, 1.3);
    if (_lit > 0) {
      paintGlow(c, Offset(x - 21, _desk - 43), 22, 18, lampNear, .75 * _lit);
    }
    _turned(c, x - 15, _desk - 52, .72, () {
      c
        ..drawPath(
          Path()
            ..moveTo(-4, -4)
            ..lineTo(4, -4)
            ..lineTo(12, 10)
            ..lineTo(-12, 10)
            ..close(),
          _fill(_green),
        )
        ..drawOval(
          const Rect.fromLTRB(-12, 8, 12, 12.4),
          Paint()..color = mixed(_on(const Color(0xFFE9DFC8)), lampNear, _lit),
        );
    });
  }

  void _shelf(Canvas c, double x) {
    for (final (i, own) in [
      _blue,
      _paper,
      _green,
      _gold,
      _plum,
      _paper,
      _red,
      _blue,
    ].indexed) {
      final high = 20.0 + (i * 5) % 8;
      _box(c, x + 4 + i * 7.4, 40 - high, x + 10.4 + i * 7.4, 40, own, .8);
      _box(
        c,
        x + 4 + i * 7.4,
        43 - high,
        x + 10.4 + i * 7.4,
        44.2 - high,
        _cream,
      );
    }
    _box(c, x - 4, 40, x + 72, 43.4, const Color(0xFFDDA873), 1);
  }

  void _pens(Canvas c, double x) {
    for (final (own, dx, turn) in [
      (_blue, 3.0, -.16),
      (_gold, 6.5, .04),
      (_red, 9.0, .2),
    ]) {
      _turned(c, x + dx, _desk - 10, turn, () {
        _box(c, -1.2, -15, 1.2, 0, own, .6);
      });
    }
    _box(c, x, _desk - 13, x + 12, _desk, _cream, 1.4);
  }

  void _plant(Canvas c, double x) {
    final leaf = _fill(_green);
    for (final turn in const [-.95, -.5, -.05, .42, .9]) {
      _turned(c, x, _desk - 12, turn, () {
        c.drawPath(
          Path()
            ..moveTo(0, 2)
            ..quadraticBezierTo(-6, -14, 0, -29)
            ..quadraticBezierTo(6, -14, 0, 2),
          leaf,
        );
      });
    }
    c.drawPath(
      Path()
        ..moveTo(x - 9, _desk - 13)
        ..lineTo(x + 9, _desk - 13)
        ..lineTo(x + 6.6, _desk)
        ..lineTo(x - 6.6, _desk)
        ..close(),
      _fill(_cream),
    );
  }

  /// A list on the wall, and the book that is open for it.
  @override
  void _living(Canvas c) {
    _turned(c, 27, 33, .045, () {
      c.drawRRect(
        RRect.fromLTRBR(-15, -19, 17, 24, const Radius.circular(1.4)),
        Paint()..color = Colors.black.withValues(alpha: .2),
      );
      _box(c, -16, -21, 16, 21, _paper, 1.4);
      _box(c, -11, -15.4, 4, -13, _navy, 1);
      for (final (i, long) in const [15.0, 11.0, 16.0].indexed) {
        final y = -6.0 + i * 9;
        c.drawRRect(
          RRect.fromLTRBR(
            -11,
            y - 2.6,
            -5.8,
            y + 2.6,
            const Radius.circular(1.2),
          ),
          _line(_red, 1.1),
        );
        c.drawLine(
          Offset(-2, y),
          Offset(-3 + long, y),
          _line(const Color(0xFF9DAFBE), 1.7),
        );
      }
      c.drawCircle(const Offset(0, -20), 2.1, _fill(_red));
    });
    // Seen from its lower edge, a little from above.
    c
      ..drawPath(
        Path()
          ..moveTo(-1, _desk + 6)
          ..lineTo(3, _desk - 7)
          ..lineTo(51, _desk - 7)
          ..lineTo(55, _desk + 6)
          ..close(),
        _fill(_blue),
      )
      ..drawPath(
        Path()
          ..moveTo(27, _desk + 3)
          ..quadraticBezierTo(14, _desk - 2, 2, _desk + 3)
          ..lineTo(6, _desk - 8)
          ..quadraticBezierTo(17, _desk - 12, 27, _desk - 7)
          ..close(),
        _fill(_paper),
      )
      ..drawPath(
        Path()
          ..moveTo(27, _desk + 3)
          ..quadraticBezierTo(40, _desk - 2, 52, _desk + 3)
          ..lineTo(48, _desk - 8)
          ..quadraticBezierTo(37, _desk - 12, 27, _desk - 7)
          ..close(),
        _fill(const Color(0xFFF3E9D6)),
      );
    final words = Path();
    for (var i = 0; i < 3; i++) {
      final y = _desk - 6.6 + i * 2.7;
      words
        ..moveTo(9 - i * .7, y)
        ..quadraticBezierTo(16, y - 2, 23, y)
        ..moveTo(31, y)
        ..quadraticBezierTo(38, y - 2, 45 + i * .7, y);
    }
    c.drawPath(words, _line(const Color(0xFFA9B6C0), 1));
  }
}

/// A lecture hall, as it is seen from the back row. While a class is on there
/// are students in it, and somebody in front of them.
class WidgetHallPainter extends WidgetRoomPainter {
  const WidgetHallPainter(super.light, {required super.life});

  static const _cream = WidgetRoomPainter._cream;
  static const _paper = WidgetRoomPainter._paper;
  static const _blue = WidgetRoomPainter._blue, _gold = WidgetRoomPainter._gold;
  static const _red = WidgetRoomPainter._red, _green = WidgetRoomPainter._green;
  static const _plum = WidgetRoomPainter._plum, _navy = WidgetRoomPainter._navy;
  static const _wood = Color(0xFFC58A58), _seat = Color(0xFFD0793F);

  static const _shelf = Color(0xFFE9BC85);

  static const _floor = 55.0;

  /// What is on the screen has its own light.
  Paint _bright(Color own) => Paint()..color = mixed(_on(own), own, .6);

  /// The rows from front to back: their desks, and how large they are.
  static const _rows = [
    (top: 60.5, seat: 10.5),
    (top: 69.0, seat: 14.5),
    (top: 80.5, seat: 20.0),
  ];

  @override
  void _room(Canvas c, double half) {
    _wall(c, half, _floor, const Color(0xFF4E8A86));
    // Panels below, as high as a table.
    _box(c, -half, 43, half, _floor, const Color(0xFFB97E4E));
    _box(c, -half, 42, half, 43.4, const Color(0xFFE3B27C));
    paintGlow(c, const Offset(-8, 24), 100, 40, lampWarm, .5 * _lit);
    if (half > 120) {
      _window(c, const Rect.fromLTRB(-122, 8, -62, 38));
      _door(c, 74);
    }
    if (half > 140) {
      _window(c, const Rect.fromLTRB(-202, 8, -142, 38), table: false);
      _window(c, const Rect.fromLTRB(118, 8, 178, 38), table: false);
    }
    if (half <= 120) {
      _window(c, const Rect.fromLTRB(-102, 8, -58, 38));
      _door(c, 74);
    }

    // The screen, and its case.
    _box(c, -51, 5.4, 35, 8.4, _navy, 1.4);
    c.drawRect(const Rect.fromLTRB(-48, 8, 32, 45), _bright(_paper));
    _box(c, -48, 45, 32, 46.6, _navy);

    _box(c, -half, _floor, half, widgetPicture, const Color(0xFF8E5C3A));
    _box(c, -half, _floor, half, _floor + 1, const Color(0xFFD9A671));
    // Where the lecturer has the notes.
    _box(c, 42, 42, 58, 45, _shelf, 1);
    _box(c, 44, 45, 56, 57.6, _wood);
    for (final row in _rows) {
      _row(c, row.top, row.seat, half);
    }
    paintGlow(c, const Offset(0, 74), half, 26, lampWarm, .4 * _lit);
  }

  /// A long desk with the backs of the seats before it.
  void _row(Canvas c, double top, double seat, double half) {
    _box(c, -half, top, half, top + seat * .2, const Color(0xFFE6B47D));
    _box(
      c,
      -half,
      top + seat * .2,
      half,
      top + seat * .8,
      const Color(0xFFA2673F),
    );
    for (var i = -(half / seat).ceil(); i <= half / seat; i++) {
      _back(c, (i + .5) * seat, top, seat);
    }
  }

  void _back(Canvas c, double x, double top, double seat) => c.drawRRect(
    RRect.fromRectAndCorners(
      Rect.fromLTRB(
        x - seat * .4,
        top + seat * .34,
        x + seat * .4,
        top + seat * 1.02,
      ),
      topLeft: Radius.circular(seat * .16),
      topRight: Radius.circular(seat * .16),
    ),
    _fill(_seat),
  );

  void _door(Canvas c, double x) {
    _box(c, x - 1.6, 12.4, x + 21.6, _floor, _cream, .8);
    _box(c, x, 14, x + 20, _floor, const Color(0xFF9C5F38));
    _box(c, x + 6, 19, x + 14, 32, const Color(0xFFBBD3D6), .8);
    c.drawCircle(Offset(x + 3, 37), 1.1, _fill(_gold));
  }

  @override
  void _living(Canvas c) {
    // What is on the screen: a heading, a curve and what is said about it.
    _box(c, -42, 13, -12, 16, _navy, 1.2);
    for (final (i, long) in const [24.0, 28.0, 19.0].indexed) {
      final y = 21.0 + i * 6;
      _box(c, -42, y, -42 + long, y + 1.8, const Color(0xFF9DAFBE), .9);
    }
    c
      ..save()
      ..translate(-8, 0)
      ..drawPath(
        Path()
          ..moveTo(4, 14)
          ..lineTo(4, 38)
          ..lineTo(34, 38),
        _line(const Color(0xFF9DAFBE), 1.1),
      )
      ..drawPath(
        Path()
          ..moveTo(6, 35)
          ..cubicTo(14, 34, 15, 18, 21, 18)
          ..cubicTo(26, 18, 27, 29, 33, 29),
        _line(_red, 1.8),
      )
      ..drawCircle(const Offset(21, 18), 2, _fill(_gold))
      ..translate(-.6, 0);
    _lecturer(c);
    c.restore();
    // Who sits where, from left to right: hair, clothes and how it is worn.
    const people = [
      [
        (-5, 0, _gold, 1),
        (-3, 3, _navy, 1),
        (-1, 1, _red, 2),
        (1, 0, _paper, 0),
        (2, 2, _plum, 1),
        (4, 0, _green, 0),
      ],
      [
        (-4, 1, _blue, 0),
        (-2, 2, _paper, 0),
        (0, 0, _green, 3),
        (3, 0, _red, 1),
      ],
      [(-2, 0, _plum, 3), (1, 1, _gold, 2)],
    ];
    for (final (i, row) in _rows.indexed) {
      for (final (at, hair, shirt, style) in people[i]) {
        final x = (at + .5) * row.seat;
        _student(c, x, row.top + row.seat * .42, row.seat, hair, shirt, style);
        _back(c, x, row.top, row.seat);
      }
    }
  }

  static const _hairs = [
    Color(0xFF2B2320),
    Color(0xFF5B3A27),
    Color(0xFFB07A45),
    // A scarf.
    Color(0xFF3F6E8C),
  ];
  static const _skins = [
    Color(0xFF7A4B32),
    Color(0xFFC98F68),
    Color(0xFFE4B08C),
    Color(0xFF9A6243),
  ];

  /// Seen from behind, so the hair is what tells them apart.
  void _student(
    Canvas c,
    double x,
    double y,
    double size,
    int hair,
    Color shirt,
    int style,
  ) {
    final own = _fill(_hairs[hair]);
    final head = Offset(x, y - size * .62);
    final r = size * .235;
    c
      ..drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(
            x - size * .42,
            y - size * .26,
            x + size * .42,
            y + size * .4,
          ),
          topLeft: Radius.circular(size * .24),
          topRight: Radius.circular(size * .24),
        ),
        _fill(shirt),
      )
      ..drawRect(
        Rect.fromLTRB(x - r * .42, head.dy, x + r * .42, y - size * .2),
        _fill(_skins[hair]),
      )
      ..drawCircle(head, r, own);
    if (style == 0 || style == 2) {
      for (final side in [-r, r]) {
        c.drawCircle(
          head.translate(side, r * .2),
          r * .26,
          _fill(_skins[hair]),
        );
      }
    }
    switch (style) {
      // Long hair, a bun, and a round afro.
      case 1:
        c.drawRRect(
          RRect.fromLTRBR(
            x - r,
            head.dy,
            x + r,
            y - size * .06,
            Radius.circular(r * .6),
          ),
          own,
        );
      case 2:
        c.drawCircle(head.translate(0, -r * 1.05), r * .5, own);
      case 3:
        c.drawCircle(head.translate(0, -r * .16), r * 1.34, own);
    }
  }

  /// Beside the screen, with an arm to what is on it.
  void _lecturer(Canvas c) {
    final skin = _fill(_skins[0]), coat = _fill(_plum);
    c
      ..drawPath(
        Path()
          ..moveTo(54, 31)
          ..lineTo(46, 26.6),
        _line(_plum, 2.8),
      )
      ..drawCircle(const Offset(45, 26), 1.5, skin)
      ..drawRRect(
        RRect.fromRectAndCorners(
          const Rect.fromLTRB(52.4, 28.6, 63.6, 43),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
        coat,
      )
      ..drawRect(const Rect.fromLTRB(56.6, 25, 59.4, 30), skin)
      ..drawCircle(const Offset(58, 22.4), 4, skin)
      ..drawPath(
        Path()
          ..addArc(
            Rect.fromCircle(center: const Offset(58, 21.6), radius: 4.4),
            math.pi * .98,
            math.pi * 1.04,
          )
          ..close(),
        _fill(_hairs[0]),
      );
    // The lectern stands before the lecturer.
    _box(c, 50.6, 42, 66.6, 45, _shelf, 1);
  }
}
