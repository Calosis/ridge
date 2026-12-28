import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/campus_clock.dart';
import '../../../data/start/start_task.dart';
import '../../../theme/ridge_theme.dart';
import '../../ridge_components.dart';
import '../art_cache.dart';
import '../icons/icon_paper.dart' show corners;
import '../mountain_relief.dart';
import '../paper_trees.dart';
import '../scene_light.dart';
import 'start_things.dart';

/// The light outside at this minute, as in the header of the page.
SceneLight startLight(BuildContext context) {
  final now = ClockScope.now(context);
  final scope = RidgeSkyScope.maybeOf(context);
  return SceneLight.at(
    scope?.campusLight ?? true
        ? now
        : DateTime.utc(now.year, now.month, now.day, 13),
    Theme.of(context).brightness,
    weather: scope?.weather,
  );
}

/// What a step is about, in front of the mountain: the picture over its words.
class StartScene extends StatelessWidget {
  const StartScene(this.task, {super.key, this.height = 148, this.bag = true});

  final StartTask task;
  final double height;

  /// Whether the bag stands beside it, where there is room for both.
  final bool bag;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: StartScenePainter(task, startLight(context), bag: bag),
        ),
      ),
    ),
  );
}

/// The same thing from close by, at the end of a line. Beside very large words
/// there is no room for it.
class StartPiece extends StatelessWidget {
  const StartPiece(this.task, {super.key, this.isOver = false});

  final StartTask task;
  final bool isOver;

  static bool fits(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) < 1.4;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipPath(
      clipper: ShapeBorderClipper(shape: ridgeShape(RidgeRadius.tile)),
      child: SizedBox(
        width: 68,
        height: 54,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: StartScenePainter(
              task,
              startLight(context),
              near: true,
              veil: isOver ? context.rc.surface.withValues(alpha: .5) : null,
            ),
          ),
        ),
      ),
    ),
  );
}

class StartScenePainter extends CustomPainter {
  const StartScenePainter(
    this.task,
    this.light, {
    this.near = false,
    this.bag = false,
    this.veil,
  });

  final StartTask task;
  final SceneLight light;
  final bool near;
  final bool bag;
  final Color? veil;

  static const _high = 100.0;
  static final _cache =
      PictureCache<(StartTask, SceneLight, bool, bool, double)>(24);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final scale = size.height / _high;
    final wide = (size.width / scale).roundToDouble();
    canvas
      ..clipRect(Offset.zero & size)
      ..save()
      ..scale(scale)
      ..drawPicture(
        _cache.of((
          task,
          light,
          near,
          bag,
          wide,
        ), (canvas) => _paint(canvas, wide + 1)),
      )
      ..restore();
    if (veil case final veil?) canvas.drawPaint(Paint()..color = veil);
  }

  /// How much closer the piece is, and what of the thing is in its middle.
  (double, double) get _closer => switch (task) {
    StartTask.arrive => (1.36, 15),
    StartTask.lectures => (1.1, 0),
    StartTask.card => (1.26, 2),
    StartTask.account => (1.16, 0),
    StartTask.fees => (1.24, -7),
    _ => (1.3, 0),
  };

  void _paint(Canvas c, double w) {
    final p = StartPaper(c, light);
    final road = isOnRoad(task);
    const floor = 79.0;
    final (closer, middle) = near ? _closer : (1.0, 0.0);
    // The picture is wider than it is about something, so it stands right of
    // the middle, and the bag to its left.
    final x = near
        ? w * .5 - middle * closer
        : w * .5 + (bag && !road ? 13 : 0);
    final y = near ? floor + 6 : floor;

    _behind(c, w, near ? 62 : 64);
    if (task == StartTask.orientation) {
      paintBunting(p, w, near ? 2 : 4, sag: near ? 5 : 11);
    }
    if (task == StartTask.lectures) {
      _lawn(c, w, 62);
    } else {
      road ? _road(c, w, x, y) : _steps(c, w, y);
    }

    if (task != StartTask.arrive) _lamp(c, x, y);
    if (bag && !road) {
      c
        ..save()
        ..translate(
          task == StartTask.lectures ? x - 72 : x - 62,
          task == StartTask.lectures ? y + 9 : y,
        )
        ..scale(1.12);
      paintBackpack(p);
      c.restore();
    }
    c
      ..save()
      ..translate(x, task == StartTask.lectures ? y + (near ? 0 : 5) : y)
      ..scale(closer);
    paintStartThing(p, task);
    c.restore();
  }

  void _behind(Canvas c, double w, double horizon) {
    final sky = light.sky;
    c.drawRect(
      Rect.fromLTRB(0, 0, w, horizon + 6),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, horizon), [
          sky.mid,
          sky.bottom,
        ]),
    );
    final wide = math.max(w * 1.1, 220.0), high = wide / 6.2;
    c
      ..save()
      ..translate((w - wide) * .5, horizon - high)
      ..scale(wide / MountainRelief.width, high / MountainRelief.height)
      ..drawPicture(MountainRelief.on(mixed(sky.ridge, sky.bottom, .3)).bright)
      ..restore();
    final trees = PaperTrees();
    final random = math.Random(5);
    for (var x = -6.0; x < w + 10; x += 13 + random.nextDouble() * 17) {
      if (random.nextDouble() > .34) {
        trees.bush(x, horizon + 6, 24, 10 + random.nextDouble() * 5, x.round());
      } else {
        trees.pine(x, horizon + 5, 22 + random.nextDouble() * 7, x.round());
      }
    }
    trees.paint(c, light, far: .24);
  }

  /// After dark, a lamp that stands outside the picture.
  void _lamp(Canvas c, double x, double y) =>
      paintGlow(c, Offset(x, y - 6), 96, 46, lampWarm, .46 * light.lamps);

  /// The broad steps in front of the hall, from the side of whoever sits there.
  void _steps(Canvas c, double w, double y) {
    void slab(double from, double to, Color color) => c.drawRect(
      Rect.fromLTRB(0, from, w, to),
      Paint()..color = light.on(color),
    );
    final back = y - 12;
    slab(back - 5.5, back, const Color(0xFFD6C19C));
    slab(back - 7.4, back - 5.2, const Color(0xFFFBF2DF));
    slab(back, y + 6.4, StartPaper.stone);
    // The shade that the step behind throws, and the front of this one.
    c.drawRect(
      Rect.fromLTRB(0, back, w, back + 1.6),
      Paint()..color = light.shaded(const Color(0xFFE4D2B0), .1),
    );
    slab(y + 6.4, y + 8, const Color(0xFFFFFAEC));
    slab(y + 8, _high + 1, const Color(0xFFD0BA94));
    // Joints between the stones.
    final joints = Path();
    for (var x = 24.0; x < w; x += 58) {
      joints
        ..moveTo(x, y + 9)
        ..lineTo(x, _high)
        ..moveTo(x + 30, back - 4.8)
        ..lineTo(x + 30, back);
    }
    c.drawPath(
      joints,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7
        ..color = light.shaded(const Color(0xFFBBA37B), .1),
    );
  }

  void _road(Canvas c, double w, double x, double y) {
    void band(double from, double to, Color color) => c.drawRect(
      Rect.fromLTRB(0, from, w, to),
      Paint()..color = light.on(color),
    );
    band(y - 15, y - 9, const Color(0xFF7FA068));
    band(y - 9.4, y - 7, const Color(0xFFF1E6CF));
    band(y - 7, y - 5, const Color(0xFFC5B392));
    band(y - 5, _high + 1, const Color(0xFF6F7480));
    final paint = Paint()..color = light.on(const Color(0xFFF7EFDC));
    if (task == StartTask.arrive) {
      for (var x = 10.0; x < w; x += 34) {
        c.drawRect(Rect.fromLTWH(x, y + 11.6, 18, 2), paint);
      }
      return;
    }
    // The bay the car stands in, and the ones beside it.
    final middle = x;
    for (final far in const [-3, -1, 1, 3]) {
      final top = middle + far * 37.0, low = middle + far * 47.0;
      c.drawPath(
        corners([
          top - 1,
          y - 5,
          top + 1,
          y - 5,
          low + 1.6,
          101,
          low - 1.6,
          101,
        ]),
        paint,
      );
    }
  }

  void _lawn(Canvas c, double w, double y) {
    c.drawPath(
      Path()
        ..moveTo(0, y + 2)
        ..quadraticBezierTo(w * .5, y - 4, w, y + 3)
        ..lineTo(w, _high + 1)
        ..lineTo(0, _high + 1)
        ..close(),
      Paint()..color = light.on(const Color(0xFF9DA864)),
    );
    final random = math.Random(3);
    final blades = Path();
    for (var i = 0; i < w ~/ 5; i++) {
      final x = random.nextDouble() * w, at = y + 8 + random.nextDouble() * 26;
      blades
        ..moveTo(x, at)
        ..lineTo(x + .8, at - 2.6);
    }
    c.drawPath(
      blades,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..strokeCap = StrokeCap.round
        ..color = light.on(const Color(0xFF7D8F52)),
    );
  }

  @override
  bool shouldRepaint(StartScenePainter old) =>
      old.task != task ||
      old.light != light ||
      old.near != near ||
      old.bag != bag ||
      old.veil != veil;
}
