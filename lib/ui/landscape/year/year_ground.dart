import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../campus_hall.dart';
import '../paper_trees.dart';
import '../scene_light.dart';

part 'campus_ground.dart';
part 'vacation_grounds.dart';

/// The seasons as they are in Cape Town: a hot dry summer, an autumn with red
/// creepers, a green winter with rain, and a spring full of flowers.
enum CapeSeason {
  summer,
  autumn,
  winter,
  spring;

  /// The season on a campus date. The Cape flowers in late August, and it is
  /// still summer when lectures begin.
  factory CapeSeason.on(DateTime day) => switch (day.month * 100 + day.day) {
    < 315 || > 1130 => summer,
    < 601 => autumn,
    < 821 => winter,
    _ => spring,
  };
}

/// One picture of the year: the campus in a term, or somewhere outside in a
/// vacation, in its season.
typedef YearPlace = ({CapeSeason season, bool away});

/// How high a landscape is whose horizon is [horizon] from its top. It ends in
/// bare ground under that, and the land of a [YearGround] lies over them.
double heightOver(double horizon) =>
    horizon + (horizon * .15 / .85).clamp(24, 50);

/// What lies in front of the mountain at one time of the year.
///
/// It is painted from the horizon at 0 down to a depth, in the units of the
/// posters. Trees and houses stand up over the horizon.
abstract class YearGround {
  const YearGround(this.light);

  factory YearGround.of(YearPlace place, SceneLight scene) =>
      YearGround._in(place, _LandLight(scene.sky, scene.lamps));

  factory YearGround._in(YearPlace place, SceneLight light) => !place.away
      ? CampusGround(light, place.season)
      : switch (place.season) {
          CapeSeason.summer => BeachGround(light),
          CapeSeason.autumn => VineyardGround(light),
          CapeSeason.winter => ArumGround(light),
          CapeSeason.spring => DaisyGround(light),
        };

  final SceneLight light;

  /// Whether the lamps are lit.
  bool get late => light.lamps > .5;

  /// [w] by [deep], with [m] as the middle of what it shows.
  void paint(Canvas c, double w, double deep, double m);

  Paint on(Color own) => Paint()..color = light.on(own);
  Paint shaded(Color own, [double by = .22]) =>
      Paint()..color = light.shaded(own, by);

  /// Something that has its own light, or none of the evening's blue.
  Paint lit(Color own) => Paint()..color = own;

  /// The air between here and there.
  Color far(Color own, double by) => mixed(light.on(own), light.sky.bottom, by);

  Paint line(Color own, double wide) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = wide
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = light.on(own);

  Paint get shadow => Paint()
    ..color = mixed(light.sky.shade, Colors.black, .3).withValues(alpha: .20);

  /// Land from edge to edge, as high as [ys] at even distances.
  Path land(double w, double deep, List<double> ys) {
    final path = Path()..moveTo(-2, ys.first);
    final step = (w + 4) / (ys.length - 1);
    for (var i = 1; i < ys.length; i++) {
      final x = -2 + step * i;
      path.cubicTo(x - step * .55, ys[i - 1], x - step * .45, ys[i], x, ys[i]);
    }
    return path
      ..lineTo(w + 2, deep + 2)
      ..lineTo(-2, deep + 2)
      ..close();
  }

  void shape(Canvas c, List<Offset> points, Paint paint) =>
      c.drawPath(Path()..addPolygon(points, true), paint);
}

/// Evening on wide land. It makes the colours of the land deeper, where the
/// light of the small scenes would turn a whole lawn grey.
class _LandLight extends SceneLight {
  const _LandLight(super.sky, super.lamps);

  @override
  Color on(Color own) {
    final evening = mixed(mixed(sky.shade, Colors.white, .5), sky.bottom, .2);
    final light = mixed(
      Colors.white,
      evening,
      sky.isDark ? .34 + .66 * lamps : .8 * lamps,
    );
    return Color.from(
      alpha: own.a,
      red: own.r * light.r,
      green: own.g * light.g,
      blue: own.b * light.b,
    );
  }
}
