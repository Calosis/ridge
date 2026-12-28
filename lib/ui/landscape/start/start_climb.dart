import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart';
import '../art_cache.dart';
import '../icons/icon_paper.dart' show corners;
import '../scene_light.dart';
import '../year/year_ground.dart';
import 'start_things.dart';

/// The way up to the hall, in front of the header's picture of it: a bag that
/// climbs a little with every thing that is done, and a flag beside the steps
/// for each of them.
class StartClimb extends StatelessWidget {
  const StartClimb({
    super.key,
    required this.light,
    required this.scale,
    required this.land,
    required this.season,
    required this.done,
    required this.of,
  });

  final SceneLight light;

  /// How large one unit of the ground is, and how much of it there is.
  final double scale, land;
  final CapeSeason season;
  final int done;

  /// How many things there are to do. None before the student has a list.
  final int of;

  /// The hall over the horizon, on a ground of [w].
  static Rect covers(double w) =>
      Rect.fromLTRB(_middle(w) - 58, -46, _middle(w) + 58, 0);

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(painter: _Campus(light, scale, land, season)),
        ),
        RepaintBoundary(
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: done.toDouble()),
            duration: context.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 720),
            curve: Curves.easeInOutCubic,
            builder: (context, at, _) => CustomPaint(
              size: Size.infinite,
              painter: _Climb(light, scale, land, at, of),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Where the hall stands on a ground of [w].
double _middle(double w) => w > 400 ? w - 170 : w * .66;

class _Campus extends CustomPainter {
  const _Campus(this.light, this.scale, this.land, this.season);

  final SceneLight light;
  final double scale, land;
  final CapeSeason season;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / scale;
    canvas
      ..translate(0, size.height - land)
      ..clipRect(Rect.fromLTRB(0, -size.height, size.width, land))
      ..scale(scale);
    YearGround.of((
      season: season,
      away: false,
    ), light).paint(canvas, w, land / scale, _middle(w));
  }

  @override
  bool shouldRepaint(_Campus old) =>
      old.light != light ||
      old.scale != scale ||
      old.land != land ||
      old.season != season;
}

class _Climb extends CustomPainter {
  const _Climb(this.light, this.scale, this.land, this.at, this.of);

  final SceneLight light;
  final double scale, land;

  /// How many things are done, and on its way in between.
  final double at;
  final int of;

  /// The first step under the columns, in the units of the ground.
  static const _door = 14.0;

  static final _bags = PictureCache<SceneLight>(3);

  double get _depth => land / scale;

  /// From the lowest step that is seen, to the door.
  double _y(double part) {
    final low = _depth - 5;
    // What is further off is closer together.
    return low - (low - _door) * (1 - math.pow(1 - part, 1.25));
  }

  double _size(double y) => .30 + .34 * (y - _door) / (_depth - 5 - _door);

  @override
  void paint(Canvas canvas, Size size) {
    final middle = _middle(size.width / this.scale);
    final part = of == 0 ? 0.0 : (at / of).clamp(0.0, 1.0);
    canvas
      ..save()
      ..translate(0, size.height - _depth * this.scale)
      ..scale(this.scale);
    final paper = StartPaper(canvas, light);
    for (var i = of - 1; i >= 0; i--) {
      _flag(paper, middle, i);
    }

    final y = _y(part), scale = _size(y);
    final hop = math.sin((at - at.floorToDouble()) * math.pi) * 13 * scale;
    canvas
      ..translate(middle - 13 * (1 - part), y - hop)
      ..scale(scale)
      ..drawPicture(_bags.of(light, (c) => paintBackpack(StartPaper(c, light))))
      ..restore();
  }

  void _flag(StartPaper p, double middle, int index) {
    final y = _y((index + .5) / of), s = _size(y) * 1.5;
    // The steps get wider the nearer they are.
    final x = middle + 38 + (y - 12.5) * .82;
    final up = (at - index).clamp(0.0, 1.0);
    p.canvas
      ..save()
      ..translate(x, y)
      ..scale(s);
    p.line(corners([0, 0, 0, -15], close: false), const Color(0xFF7A5C44), 1.1);
    if (up > 0) {
      final top = -5 - 9.6 * up;
      p.lay(
        corners([.4, top, 9.4, top + 2.9, .4, top + 6]),
        index.isEven ? StartPaper.gold : StartPaper.coral,
      );
    }
    p.canvas.restore();
  }

  @override
  bool shouldRepaint(_Climb old) =>
      old.at != at ||
      old.of != of ||
      old.light != light ||
      old.scale != scale ||
      old.land != land;
}
