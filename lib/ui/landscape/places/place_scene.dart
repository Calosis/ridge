import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/campus_clock.dart';
import '../../../theme/ridge_theme.dart';
import '../../ridge_components.dart' show RidgeSkyScope;
import '../art_cache.dart';
import '../mountain_relief.dart';
import '../paper_trees.dart';
import '../scene_light.dart';
import 'place_things.dart';

export 'place_things.dart' show LearningPlace, PlacePaper;

/// What the windows show: the sky of this minute, unless the student has turned
/// that off.
SceneLight placeLight(BuildContext context) {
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

/// A room is this high, with its floor from [placeFloor] on.
const placeHigh = 100.0, placeFloor = 80.0;

/// A page without anything on it is a place: one thing in the long corridor of
/// a department, with nothing in it. The window has the sky of this minute.
class PlaceScene extends StatelessWidget {
  const PlaceScene(this.place, {super.key, this.height = 132});

  final LearningPlace place;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(
            painter: PlacePainter(
              place,
              placeLight(context),
              dark: context.isNight,
            ),
          ),
        ),
      ),
    );
  }
}

class PlacePainter extends CustomPainter {
  const PlacePainter(this.place, this.light, {required this.dark});

  final LearningPlace place;

  /// Outside the window.
  final SceneLight light;

  /// Ridge's night look: the lamp on the wall is lit.
  final bool dark;

  static final _cache = PictureCache<(LearningPlace, SceneLight, bool, double)>(
    12,
  );

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final scale = size.height / placeHigh;
    final wide = (size.width / scale).roundToDouble();
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(scale)
      ..drawPicture(
        _cache.of((
          place,
          light,
          dark,
          wide,
        ), (canvas) => _paint(canvas, wide + 1)),
      )
      ..restore();
  }

  void _paint(Canvas c, double w) {
    final p = PlacePaper(c, place.wall, dark: dark);
    // The window is at the left, so the thing stands a little to the right of
    // the middle where there is room for both.
    final m = w / 2 + (w > 200 ? 15 : 0);
    place == LearningPlace.failed
        ? _nearWall(p, w)
        : _paintRoom(p, light, w, m);
    c
      ..save()
      ..translate(m, placeFloor);
    paintPlaceThing(p, place);
    c.restore();
  }

  @override
  bool shouldRepaint(PlacePainter old) =>
      old.place != place || old.light != light || old.dark != dark;
}

const _frame = Color(0xFFFFF8E9);

/// The empty room, [w] wide. Whatever stands in it has its middle at [m] and
/// its feet on [placeFloor]; a window is to the left of it and a lamp to the
/// right, 72 from the middle each.
void _paintRoom(PlacePaper p, SceneLight light, double w, double m) {
  final c = p.canvas;
  _wall(p, w);
  if (!p.dark) {
    // The sun through the window across the corridor.
    for (final x in [m + 40, m + 72]) {
      c.drawPath(
        corners([
          x,
          6,
          x + 26,
          6,
          x + 4,
          placeFloor - 6,
          x - 22,
          placeFloor - 6,
        ]),
        Paint()..color = Colors.white.withValues(alpha: .26),
      );
    }
  }
  for (var x = m - 108; x > -30; x -= 150) {
    _window(p, light, Rect.fromLTRB(x - 25, 10, x + 25, 56));
  }
  for (var x = m + 104; x < w + 30; x += 150) {
    _lamp(p, x);
    if (x + 46 < w) _window(p, light, Rect.fromLTRB(x + 40, 10, x + 90, 56));
  }
  _ground(p, w, placeFloor - 5);
}

void _wall(PlacePaper p, double w) {
  final wall = p.wallColor;
  p.canvas.drawRect(
    Rect.fromLTRB(0, 0, w, placeFloor),
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, placeFloor), [
        mixed(wall, p.dark ? const Color(0xFF14142A) : Colors.white, .22),
        wall,
      ]),
  );
}

/// From close by: only the foot of the wall.
void _nearWall(PlacePaper p, double w) {
  _wall(p, w);
  _ground(p, w, placeFloor - 12);
}

void _ground(PlacePaper p, double w, double skirting) {
  p
    ..lay(box(0, skirting, w, placeFloor), const Color(0xFFFBF1DE))
    ..lay(box(0, skirting, w, skirting + .8), const Color(0xFFFFFBF1))
    ..lay(box(0, placeFloor, w, placeHigh + 1), const Color(0xFFCB9D6C))
    ..lay(box(0, placeFloor, w, placeFloor + 1.6), const Color(0xFFA87B4E))
    ..lay(box(0, placeHigh - 7, w, placeHigh + 1), const Color(0xFFBD8D5D));
  final joints = Path();
  for (var x = 18.0; x < w; x += 64) {
    joints
      ..moveTo(x, placeFloor + 1.6)
      ..lineTo(x - 5, placeHigh - 7)
      ..moveTo(x + 30, placeHigh - 7)
      ..lineTo(x + 27, placeHigh + 1);
  }
  p.line(joints, const Color(0xFFAF8050), .7);
}

void _window(PlacePaper p, SceneLight light, Rect at) {
  final c = p.canvas, sky = light.sky;
  p.cut(
    box(at.left - 3.4, at.top - 3.4, at.right + 3.4, at.bottom + 3.4, 1.6),
    _frame,
    lift: .5,
  );
  c
    ..save()
    ..clipRect(at)
    ..drawRect(
      at,
      Paint()
        ..shader = ui.Gradient.linear(
          at.topCenter,
          at.bottomCenter,
          [sky.top, sky.mid, sky.bottom],
          const [0, .5, 1],
        ),
    );
  const wide = 104.0, high = 21.0;
  final horizon = at.bottom - 11;
  c
    ..save()
    ..translate(at.center.dx - wide * .46, horizon - high)
    ..scale(wide / MountainRelief.width, high / MountainRelief.height)
    ..drawPicture(MountainRelief.on(mixed(sky.ridge, sky.bottom, .3)).bright)
    ..restore()
    ..drawRect(
      Rect.fromLTRB(at.left, horizon - .5, at.right, at.bottom),
      Paint()
        ..color = mixed(
          light.on(const Color(0xFF8FAE78)),
          light.sky.ridge,
          p.dark ? .6 : 0,
        ),
    );
  (PaperTrees()
        ..bush(at.left + 7, at.bottom + 1, 26, 11, 4)
        ..pine(at.right - 12, at.bottom + 1, 25, 9))
      .paint(c, light, far: .1);
  c.restore();
  p
    ..lay(
      box(at.center.dx - 1.1, at.top, at.center.dx + 1.1, at.bottom),
      _frame,
    )
    ..cut(
      box(at.left - 7, at.bottom + 2, at.right + 7, at.bottom + 5.4, 1),
      const Color(0xFFFFFCF3),
      lift: .5,
    );
}

/// On the wall, and lit in the night look.
void _lamp(PlacePaper p, double x) {
  if (p.dark) paintGlow(p.canvas, Offset(x, 34), 86, 58, lampWarm, .42);
  final shade = corners([x - 5, 22, x + 5, 22, x + 9, 38, x - 9, 38]);
  p
    ..lay(box(x - 2, 36, x + 2, 45, 1), const Color(0xFFB98B45))
    ..cut(shade, const Color(0xFFF7DFAE), lift: .4);
  if (p.dark) {
    p.canvas.drawPath(
      shade,
      Paint()
        ..shader = ui.Gradient.linear(Offset(x, 20), Offset(x, 38), const [
          lampWarm,
          lampNear,
        ]),
    );
  }
}
