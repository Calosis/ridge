import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../data/campus/campus_weather.dart';
import '../art_cache.dart';
import '../campus_landscape_painter.dart';
import '../campus_sky.dart';
import '../landscape_look.dart';
import '../landscape_view.dart';
import '../scene_light.dart';
import '../sky_art.dart';
import 'year_ground.dart';

export 'year_ground.dart' show CapeSeason, YearPlace;

/// A term or a vacation in its season, for the head of a card: calm sky on the
/// left for the words, the mountain and what is typical on the right.
///
/// The light is that of its season, not of this minute: a bright day, or the
/// blue hour when Ridge is dark.
class YearBannerPainter extends CustomPainter {
  const YearBannerPainter(this.place, {required this.dark, this.veil});

  /// How high it is made to be. Its upper left is calm sky for a name and a
  /// line under it, [words] high.
  static const height = 150.0, words = 62.0;

  final YearPlace place;
  final bool dark;

  /// Lies over what is past, but not over its words.
  final Color? veil;

  /// How much of the picture is land, and the size of what stands on it.
  /// Nothing reaches up to the words.
  static const _land = .29, _scale = .82;

  static const _view = LandscapeView(
    center: .5,
    wide: WideFraming(center: .5, anchor: .74, reach: .33, sink: 0),
  );

  /// When its picture was taken, so to say, and the weather then. The sun
  /// stands there in every year.
  static (DateTime, CampusWeatherKind?) _moment(YearPlace place, bool dark) {
    DateTime at(int month, int day, int hour, int minute) =>
        DateTime.utc(1, month, day, hour, minute);
    return switch (place.season) {
      CapeSeason.summer => (dark ? at(1, 15, 20, 22) : at(1, 15, 9, 0), null),
      CapeSeason.autumn => (dark ? at(4, 25, 18, 24) : at(4, 25, 16, 20), null),
      CapeSeason.winter => (
        dark ? at(7, 10, 18, 50) : at(7, 10, 12, 30),
        CampusWeatherKind.rain,
      ),
      CapeSeason.spring => (
        dark ? at(9, 20, 19, 4) : at(9, 20, 8, 20),
        CampusWeatherKind.partlyCloudy,
      ),
    };
  }

  static LandscapeLook _look(YearPlace place, bool dark) {
    final (time, weather) = _moment(place, dark);
    final sky = CampusSky.at(time)
        .forAppearance(dark ? Brightness.dark : Brightness.light)
        .forWeather(weather);
    return LandscapeLook(
      sky: sky,
      light: MountainLight.at(time, weather),
      canvas: sky.bottom,
      weather: weather,
    );
  }

  /// The words on it.
  static Color ink(YearPlace place, {required bool dark}) =>
      _look(place, dark).sky.text;

  /// A year in one theme has about nine of them.
  static final _cache = PictureCache<(YearPlace, bool, Size)>(24);

  void _paint(Canvas c, Size size) {
    final look = _look(place, dark);
    final horizon = size.height * (1 - _land);
    final high = heightOver(horizon);
    final scene = LandscapeScene(
      look: look,
      date: _moment(place, dark).$1,
      height: high,
      pan: const LandscapePan.still(_view),
      words: [
        Rect.fromLTRB(0, 0, math.min(size.width * .56, 268), horizon * .8),
      ],
      trees: false,
    );
    for (final painter in [
      SkyPainter(scene),
      CloudPainter(scene),
      MountainPainter(scene),
      ForegroundPainter(scene),
    ]) {
      c.save();
      painter.paint(c, Size(size.width, high));
      c.restore();
    }
    // The clouds part behind the words.
    if (look.weather != null) {
      c.drawRRect(
        RRect.fromLTRBR(
          -40,
          -40,
          math.max(size.width * .62, 268),
          words - 4,
          const Radius.circular(30),
        ),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, high),
            [look.sky.top, look.sky.mid, look.sky.bottom],
            const [0, SkyArt.middle, 1],
          )
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11),
      );
    }
    final light = SceneLight(look.sky, look.light.city);
    final w = size.width / _scale;
    c
      ..save()
      ..translate(0, horizon)
      ..scale(_scale);
    YearGround.of(place, light).paint(
      c,
      w,
      (size.height - horizon) / _scale,
      w > 540 ? w - 170 : w * .72,
    );
    c.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawPicture(
        _cache.of((place, dark, size), (canvas) => _paint(canvas, size)),
      );
    if (veil case final veil?) {
      canvas.drawRect(Offset.zero & size, Paint()..color = veil);
    }
  }

  @override
  bool shouldRepaint(YearBannerPainter old) =>
      old.place != place || old.dark != dark || old.veil != veil;
}
