import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart';
import '../icons/icon_painter.dart';
import '../paper_trees.dart';
import '../scene_light.dart';
import '../year/year_ground.dart';

/// One paper on the board: the mark of what it is about.
typedef BoardPaper = ({IconData icon, RidgeHue hue});

/// UCT's notice board under the mountain. What ICTS has posted hangs on it, and
/// when nobody can read that, its shutters are closed.
class StatusBoard extends StatefulWidget {
  const StatusBoard({
    super.key,
    required this.papers,
    required this.season,
    required this.light,
    required this.scale,
    required this.land,
    required this.closed,
  });

  final List<BoardPaper> papers;
  final CapeSeason season;
  final SceneLight light;
  final double scale, land;
  final bool closed;

  @override
  State<StatusBoard> createState() => _StatusBoardState();
}

class _StatusBoardState extends State<StatusBoard>
    with SingleTickerProviderStateMixin {
  /// How far the shutters are closed.
  late final _closed = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
    value: widget.closed ? 1 : 0,
  );

  @override
  void didUpdateWidget(StatusBoard old) {
    super.didUpdateWidget(old);
    if (old.closed == widget.closed) return;
    final to = widget.closed ? 1.0 : 0.0;
    context.reduceMotion ? _closed.value = to : _closed.animateTo(to);
  }

  @override
  void dispose() {
    _closed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final StatusBoard(:papers, :season, :light, :scale, :land) = widget;
    final ground = BoardGround(
      YearGround.of((season: season, away: false), light).light,
      season: season,
      papers: papers,
      looks: [
        for (final paper in papers)
          IconLook.of(RidgeColors.day, RidgeColors.day.paint(paper.hue).tone),
      ],
    );
    // Only the shutters are painted again while they swing.
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final part in _Part.values)
          RepaintBoundary(
            child: CustomPaint(
              painter: _BoardPainter(
                part,
                ground,
                scale: scale,
                land: land,
                closed: part == _Part.shutters ? _closed : null,
              ),
            ),
          ),
      ],
    );
  }
}

/// From the back to the front.
enum _Part { board, shutters, roof }

/// Where the board stands, from the horizon at 0.
Rect boardAt(double w) =>
    Rect.fromLTRB(_middle(w) - 66, -68, _middle(w) + 66, 0);

/// The middle of the board, as far to the right as the page is wide.
double _middle(double w) => w > 400 ? w - 150 : w * .70;

class _BoardPainter extends CustomPainter {
  const _BoardPainter(
    this.part,
    this.ground, {
    required this.scale,
    required this.land,
    this.closed,
  }) : super(repaint: closed);

  final _Part part;
  final BoardGround ground;
  final double scale, land;
  final Animation<double>? closed;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / scale, m = _middle(w);
    canvas
      ..save()
      ..translate(0, size.height - land)
      ..clipRect(Rect.fromLTRB(0, -size.height, size.width, land))
      ..scale(scale);
    switch (part) {
      case _Part.board:
        ground.paint(canvas, w, land / scale, m);
      case _Part.shutters:
        ground.shutters(canvas, m, closed!.value);
      case _Part.roof:
        ground.roof(canvas, m);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BoardPainter old) =>
      !listEquals(old.ground.papers, ground.papers) ||
      old.ground.season != ground.season ||
      old.ground.light != ground.light ||
      old.scale != scale ||
      old.land != land;
}

/// A board with a small roof beside a path on the slopes.
class BoardGround extends YearGround {
  const BoardGround(
    super.light, {
    required this.season,
    required this.papers,
    required this.looks,
  });

  final CapeSeason season;
  final List<BoardPaper> papers;
  final List<IconLook> looks;

  static const _wood = Color(0xFF9A6A47), _dark = Color(0xFF6E4730);
  static const _cork = Color(0xFFDDB980), _tile = Color(0xFFBF6544);
  static const _paper = Color(0xFFFFF9EA);

  /// The inside of the frame.
  static Rect _panel(double m) => Rect.fromLTRB(m - 50, -40, m + 50, 12);

  Color get _grass => switch (season) {
    CapeSeason.summer => const Color(0xFFA9AE68),
    CapeSeason.autumn => const Color(0xFF9CA560),
    CapeSeason.winter => const Color(0xFF569C63),
    CapeSeason.spring => const Color(0xFF6DAF63),
  };

  @override
  void paint(Canvas c, double w, double deep, double m) {
    const foot = 27.0;
    c.drawPath(
      land(w, deep, const [-4, -9, -3, -8, -12, -6]),
      Paint()..color = far(const Color(0xFF5F8F76), .24),
    );
    PaperTrees()
      ..pine(m - 118, 5, 44, 11)
      ..pine(m - 92, 7, 34, 42)
      ..pine(m + 78, 6, 40, 7)
      ..oak(m - 146, 8, 28, 5)
      ..paint(c, light, far: .10);
    c.drawPath(
      land(w, deep, const [8, 3, 9, 5, 2, 8]),
      Paint()..color = mixed(light.on(_grass), light.sky.bottom, .10),
    );
    _path(c, m, deep);
    PaperTrees()
      ..bush(m - 58, foot - 2, 34, 13, 3)
      ..bush(m + 62, foot, 40, 17, 8)
      ..paint(c, light, leaf: const Color(0xFF5B8A58));
    _board(c, m, foot);
    c.drawPath(
      land(w, deep, [deep - 13, deep - 17, deep - 12, deep - 15, deep - 10]),
      Paint()..color = mixed(light.on(_grass), Colors.white, .07),
    );
    _tufts(c, w, deep);
    _fowl(c, Offset(m - 104, foot + 9), 1);
    _fowl(c, Offset(m - 128, foot + 4), .82, pecking: true);
  }

  /// Trodden earth that comes past the board.
  void _path(Canvas c, double m, double deep) => c.drawPath(
    Path()
      ..moveTo(m + 34, 6)
      ..cubicTo(m + 66, 14, m + 6, 24, m - 34, deep + 2)
      ..lineTo(m + 44, deep + 2)
      ..cubicTo(m + 52, 28, m + 82, 16, m + 40, 6)
      ..close(),
    Paint()
      ..color = mixed(light.on(const Color(0xFFE2C99A)), light.on(_grass), .12),
  );

  void _board(Canvas c, double m, double foot) {
    c.drawOval(
      Rect.fromCenter(center: Offset(m + 5, foot + 1), width: 122, height: 9),
      shadow,
    );
    // Two posts, lit from the left.
    for (final x in [m - 47.0, m + 47.0]) {
      c
        ..drawRect(Rect.fromLTRB(x - 3.2, -50, x + 3.2, foot + 1), on(_wood))
        ..drawRect(Rect.fromLTRB(x + .8, -50, x + 3.2, foot + 1), on(_dark));
    }
    final panel = _panel(m);
    c
      ..drawRRect(
        RRect.fromRectAndRadius(panel.inflate(3.4), const Radius.circular(2.4)),
        on(_dark),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          panel.inflate(3.4).translate(-.5, -.7).deflate(.5),
          const Radius.circular(2.2),
        ),
        on(_wood),
      )
      ..drawRect(panel, on(_cork));
    c.save();
    c.clipRect(panel);
    _corkGrain(c, panel);
    _eaves(c, panel);
    _papers(c, panel);
    c.restore();
  }

  /// The roof throws a shadow over the upper edge.
  void _eaves(Canvas c, Rect panel) => c.drawRect(
    Rect.fromLTRB(panel.left, panel.top, panel.right, panel.top + 5),
    Paint()..color = light.on(const Color(0xFF8A6238)).withValues(alpha: .34),
  );

  /// The roof, and the lamp under it.
  void roof(Canvas c, double m) {
    _roof(c, m);
    if (late) {
      final strength = light.lamps;
      paintGlow(c, Offset(m, -22), 74, 46, lampWarm, .34 * strength);
      c.drawOval(
        Rect.fromCenter(center: Offset(m, -41), width: 7, height: 4),
        lit(lampNear),
      );
    }
  }

  /// How far a shutter swings back, a little past square to the board.
  static const _wide = 103 * math.pi / 180;

  static const _iron = Color(0xFF3D3A38);

  /// Two shutters on hinges in the frame. The left one goes first and carries
  /// the latch, so it lies over the other at the end.
  void shutters(Canvas c, double m, double closed) {
    final panel = _panel(m);
    for (final right in const [true, false]) {
      final swung = Curves.easeInOutCubic.transform(
        (right ? const Interval(0, .86) : const Interval(.14, 1)).transform(
          closed,
        ),
      );
      final turn = _wide * (1 - swung);
      c
        ..save()
        ..translate(right ? panel.right : panel.left, panel.center.dy)
        ..scale(right ? -1 : 1, 1)
        ..transform(
          (Matrix4.identity()
                ..setEntry(3, 2, .002)
                ..rotateY(turn))
              .storage,
        )
        ..translate(0, -panel.center.dy);
      _shutter(c, panel, right: right, turn: turn);
      c.restore();
    }
    if (closed == 1) _eaves(c, panel);
  }

  /// One shutter from its hinges at 0 to its free edge: five upright planks on
  /// two ledges with a brace, as such doors are made.
  void _shutter(
    Canvas c,
    Rect panel, {
    required bool right,
    required double turn,
  }) {
    final inside = turn > math.pi / 2;
    // The light comes from the left, so the open right one catches it.
    final dim = math.sin(turn) * (inside && right ? .04 : .22);
    Color seen(Color own) => mixed(light.on(own), light.sky.shade, dim);
    Paint fill(Color own) => Paint()..color = seen(own);
    final wide = panel.width / 2;
    final top = panel.top, foot = panel.bottom;
    const tones = [.34, .20, .29, .15, .25];
    final plank = wide / tones.length;
    final random = math.Random(right ? 5 : 2);
    for (final (i, tone) in tones.indexed) {
      final x = i * plank;
      c.drawRect(
        Rect.fromLTRB(x, top, x + plank + .2, foot),
        fill(mixed(_wood, _cork, tone)),
      );
      final grain = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .45
        ..color = seen(_dark).withValues(alpha: .30);
      for (var n = 0; n < 2; n++) {
        final at = x + plank * (.28 + .4 * n) + random.nextDouble() * 1.6 - .8;
        final from = top + random.nextDouble() * 20;
        final to = foot - random.nextDouble() * 16;
        final bend = random.nextDouble() * 2.4 - 1.2;
        c.drawPath(
          Path()
            ..moveTo(at, from)
            ..quadraticBezierTo(at + bend, (from + to) / 2, at, to),
          grain,
        );
      }
      if (i == 0) continue;
      final lightSide = right ? -.75 : .75;
      c
        ..drawLine(
          Offset(x, top),
          Offset(x, foot),
          Paint()
            ..strokeWidth = .9
            ..color = seen(_dark).withValues(alpha: .8),
        )
        ..drawLine(
          Offset(x + lightSide, top),
          Offset(x + lightSide, foot),
          Paint()
            ..strokeWidth = .5
            ..color = seen(_paper).withValues(alpha: .26),
        );
    }
    if (!inside) _fittings(c, wide, seen, right: right);
    // Its own thickness, along the free edge and around.
    c.drawRect(
      Rect.fromLTRB(.3, top + .3, wide - .3, foot - .3),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = seen(_dark).withValues(alpha: .85),
    );
  }

  void _fittings(
    Canvas c,
    double wide,
    Color Function(Color) seen, {
    required bool right,
  }) {
    const ledges = [-33.5, -1.5], high = 7.0;
    final shade = Paint()..color = seen(_dark).withValues(alpha: .38);
    final body = Paint()..color = seen(mixed(_wood, _cork, .06));
    final edge = Paint()..color = seen(mixed(_wood, _paper, .34));
    void beam(Path path) => c
      ..drawPath(path.shift(Offset(right ? -.9 : .9, 1.3)), shade)
      ..drawPath(path, body);

    // From the lower hinge up to the free edge, where the weight hangs.
    beam(
      Path()..addPolygon([
        Offset(4, ledges[1]),
        Offset(wide - 12.5, ledges[0] + high),
        Offset(wide - 4, ledges[0] + high),
        Offset(12.5, ledges[1]),
      ], true),
    );
    c.drawLine(
      Offset(4.4, ledges[1]),
      Offset(wide - 12.1, ledges[0] + high),
      Paint()
        ..strokeWidth = .6
        ..color = edge.color,
    );
    for (final y in ledges) {
      beam(Path()..addRect(Rect.fromLTRB(2.4, y, wide - 2.4, y + high)));
      c.drawRect(Rect.fromLTRB(2.4, y, wide - 2.4, y + .7), edge);

      // A strap hinge on each ledge, with its knuckle on the frame.
      final middle = y + high / 2;
      final iron = Paint()..color = seen(_iron);
      c
        ..drawPath(
          Path()
            ..moveTo(0, middle - 1.7)
            ..lineTo(19, middle - 1)
            ..arcToPoint(
              Offset(19, middle + 1),
              radius: const Radius.circular(1.9),
              largeArc: true,
            )
            ..lineTo(0, middle + 1.7)
            ..close(),
          iron,
        )
        ..drawRRect(
          RRect.fromLTRBR(
            -1.7,
            middle - 3.2,
            1.3,
            middle + 3.2,
            const Radius.circular(1.2),
          ),
          iron,
        )
        ..drawPoints(
          ui.PointMode.points,
          [Offset(5, middle), Offset(11, middle), Offset(20.4, middle)],
          Paint()
            ..strokeWidth = 1.1
            ..strokeCap = StrokeCap.round
            ..color = seen(const Color(0xFF9C948B)),
        );
    }
    if (right) return;

    // The latch reaches over the gap to the other shutter.
    const at = -10.0;
    final iron = Paint()..color = seen(_iron);
    c
      ..drawRRect(
        RRect.fromLTRBR(
          wide - 6.4,
          at - 1.6,
          wide + 6.6,
          at + 1.6,
          const Radius.circular(1.6),
        ),
        iron,
      )
      ..drawCircle(
        Offset(wide - 4, at + 3.6),
        2.3,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = seen(_iron),
      )
      ..drawPoints(
        ui.PointMode.points,
        [Offset(wide - 4, at), Offset(wide + 4.2, at)],
        Paint()
          ..strokeWidth = 1.1
          ..strokeCap = StrokeCap.round
          ..color = seen(const Color(0xFF9C948B)),
      );
  }

  void _corkGrain(Canvas c, Rect panel) {
    final random = math.Random(3);
    c.drawPoints(
      ui.PointMode.points,
      [
        for (var i = 0; i < 90; i++)
          Offset(
            panel.left + random.nextDouble() * panel.width,
            panel.top + random.nextDouble() * panel.height,
          ),
      ],
      Paint()
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round
        ..color = light.on(const Color(0xFFB98F58)).withValues(alpha: .55),
    );
  }

  static const _places = [
    (x: -31.0, y: -17.0, turn: -.05),
    (x: 0.0, y: -14.0, turn: .035),
    (x: 31.0, y: -18.0, turn: -.02),
  ];

  void _papers(Canvas c, Rect panel) {
    final m = panel.center.dx;
    // The sun has bleached the cork around what used to hang there.
    for (final (i, place) in _places.indexed) {
      if (i < papers.length) continue;
      c
        ..save()
        ..translate(m + place.x, place.y + 3)
        ..rotate(place.turn)
        ..drawRect(
          Rect.fromCenter(center: Offset.zero, width: 23, height: 31),
          Paint()
            ..color = light.on(const Color(0xFFC99F66)).withValues(alpha: .55),
        )
        ..restore();
      _pin(c, Offset(m + place.x, place.y - 9), const Color(0xFFE9E1CF));
    }
    for (final (i, look) in looks.take(_places.length).indexed) {
      final place = _places[i];
      c
        ..save()
        ..translate(m + place.x, place.y + 3)
        ..rotate(place.turn);
      final sheet = Rect.fromCenter(center: Offset.zero, width: 27, height: 37);
      c
        ..drawRect(
          sheet.translate(1.1, 1.5),
          Paint()..color = const Color(0xFF5B3D22).withValues(alpha: .26),
        )
        ..drawRect(
          sheet,
          lit(mixed(light.on(_paper), _paper, .35 + .4 * light.lamps)),
        )
        ..save()
        ..translate(-10, -14.5);
      IconPainter(papers[i].icon, look).paint(c, const Size(20, 20));
      c.restore();
      final ink = Paint()
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF6D6656).withValues(alpha: .62);
      for (final (line, long) in const [
        (8.0, 18.0),
        (11.4, 18.0),
        (14.8, 11.0),
      ]) {
        c.drawLine(Offset(-9, line), Offset(-9 + long, line), ink);
      }
      c.restore();
      _pin(c, Offset(m + place.x, place.y - 14), const Color(0xFFD0503C));
    }
  }

  void _pin(Canvas c, Offset at, Color color) => c
    ..drawCircle(
      at + const Offset(.8, 1),
      1.9,
      Paint()..color = const Color(0xFF5B3D22).withValues(alpha: .3),
    )
    ..drawCircle(at, 1.9, on(color))
    ..drawCircle(
      at - const Offset(.6, .6),
      .6,
      lit(Colors.white.withValues(alpha: .75)),
    );

  /// Tiles in rows, as on the roofs of Upper Campus.
  void _roof(Canvas c, double m) {
    final left = Path()
      ..addPolygon([
        Offset(m - 64, -44),
        Offset(m - 56, -62),
        Offset(m + 56, -62),
        Offset(m + 64, -44),
      ], true);
    c
      ..drawPath(left, on(_tile))
      ..save()
      ..clipPath(left);
    for (var row = 0; row < 3; row++) {
      final y = -62.0 + row * 6;
      for (var x = m - 68 + (row.isOdd ? 4.0 : 0.0); x < m + 68; x += 8) {
        c.drawArc(
          Rect.fromLTWH(x, y - 1, 8, 8),
          0,
          math.pi,
          true,
          Paint()
            ..color = light.on(
              mixed(_tile, Colors.white, ((x ~/ 8 + row * 3) % 4) * .06),
            ),
        );
        c.drawArc(
          Rect.fromLTWH(x, y - 1, 8, 8),
          0,
          math.pi,
          false,
          line(const Color(0xFF8E4530), .7),
        );
      }
    }
    c
      ..restore()
      ..drawRRect(
        RRect.fromLTRBR(m - 58, -65, m + 58, -61, const Radius.circular(2)),
        on(const Color(0xFFD07C58)),
      )
      ..drawRect(Rect.fromLTRB(m - 64, -45, m + 64, -42.4), on(_dark));
  }

  void _tufts(Canvas c, double w, double deep) {
    final random = math.Random(8);
    final blades = Path();
    for (var i = 0; i < w ~/ 13; i++) {
      final x = random.nextDouble() * w, y = deep - 8 - random.nextDouble() * 8;
      final high = 3.5 + random.nextDouble() * 4;
      for (final lean in const [-1.6, 0.0, 1.7]) {
        blades
          ..moveTo(x, y)
          ..quadraticBezierTo(x + lean * .3, y - high * .6, x + lean, y - high);
      }
    }
    c.drawPath(blades, line(mixed(_grass, const Color(0xFF35593C), .42), .9));
  }

  /// A guineafowl, as they walk over the lawns of the campus: a round grey back
  /// with white dots, a bare blue head and a red helmet.
  void _fowl(Canvas c, Offset at, double size, {bool pecking = false}) {
    c
      ..drawOval(
        Rect.fromCenter(center: at, width: 17 * size, height: 2.6 * size),
        shadow,
      )
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(size);
    final legs = line(const Color(0xFF4A4038), 1);
    c
      ..drawLine(const Offset(-.6, -4), const Offset(-1.6, 0), legs)
      ..drawLine(const Offset(2.2, -4), const Offset(3, 0), legs)
      ..drawLine(const Offset(-1.6, 0), const Offset(.2, 0), legs)
      ..drawLine(const Offset(3, 0), const Offset(4.8, 0), legs);
    final body = Path()
      ..moveTo(-9.4, -5)
      ..cubicTo(-9, -11, -3.6, -14.6, 1.4, -13.6)
      ..cubicTo(6, -12.8, 7.6, -9.6, 6.2, -6.4)
      ..cubicTo(4.6, -3.2, -1, -2.4, -4.4, -3.6)
      ..cubicTo(-6.4, -3.4, -8.4, -3.4, -9.4, -5)
      ..close();
    final neck = pecking
        ? (Path()
            ..moveTo(4, -11.5)
            ..quadraticBezierTo(9.4, -10, 10.4, -3.6))
        : (Path()
            ..moveTo(4.6, -11)
            ..quadraticBezierTo(7.4, -13.6, 7.4, -17.6));
    c
      ..drawPath(neck, line(const Color(0xFF3B4049), 2.6))
      ..drawPath(body, on(const Color(0xFF474D57)));
    c
      ..save()
      ..clipPath(body);
    final dots = <Offset>[
      for (var row = 0; row < 6; row++)
        for (var i = 0; i < 9; i++)
          Offset(-9 + i * 2 + (row.isOdd ? 1 : 0), -13 + row * 1.9),
    ];
    c
      ..drawPoints(
        ui.PointMode.points,
        dots,
        Paint()
          ..strokeWidth = .72
          ..strokeCap = StrokeCap.round
          ..color = light.on(const Color(0xFFE9EDF0)),
      )
      ..restore();
    final head = pecking ? const Offset(10.6, -2.8) : const Offset(7.8, -18.4);
    final beak = pecking ? const Offset(.9, 1.9) : const Offset(2.6, .5);
    c
      ..drawCircle(head, 1.8, on(const Color(0xFF6FB3CC)))
      ..drawLine(
        head + beak * .6,
        head + beak,
        line(const Color(0xFFD9A24A), 1.1),
      )
      ..drawCircle(
        head + (pecking ? const Offset(1.6, -.8) : const Offset(-.4, -2)),
        1,
        on(const Color(0xFFC8452F)),
      )
      ..restore();
  }
}
