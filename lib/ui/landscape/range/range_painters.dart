import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../data/campus/campus_weather.dart';
import '../../../theme/ridge_theme.dart';
import '../campus_landscape_painter.dart';
import '../celestial.dart';
import '../landscape_look.dart';
import '../landscape_view.dart';
import '../sky_art.dart';
import '../weather_art.dart' show Precipitation;
import 'range_art.dart';

/// The sky over a [RangeArt]. It is calm where the words are, and over every
/// summit that has a number.
class RangeSkyPainter extends CustomPainter {
  const RangeSkyPainter({
    required this.look,
    required this.date,
    required this.words,
    this.art,
  });

  final LandscapeLook look;
  final DateTime date;

  /// How much of the top left belongs to the words: how far their first line
  /// goes, and how low the last one. Only beside the first line, on the right,
  /// is there room for a high sun.
  final Size words;

  /// What stands in front, if anything does.
  final RangeArt? art;

  /// Whether the sun is up, and how far through its day or night the sun or
  /// moon has come.
  (bool, double) get _moment {
    final solar = capeTownSun(date);
    final hour = date.hour + date.minute / 60;
    final length = solar.set - solar.rise;
    return hour >= solar.rise && hour <= solar.set
        ? (true, (hour - solar.rise) / length)
        : (false, ((hour - solar.set + 24) % 24) / (24 - length));
  }

  /// The numbers over the summits, in a picture of [size].
  List<Rect> _numbers(Size size) => [
    if (art case final art?)
      for (var i = 0; i < art.peaks.length; i++)
        if (art.numberOf(i) case final rect?)
          rect.shift(Offset(0, size.height)),
  ];

  /// Where the sun or the moon is. Null while it stands behind the range.
  @visibleForTesting
  Offset? place(Size size) {
    final t = _moment.$2.clamp(0.0, 1.0);
    final up = math.sin(t * math.pi);
    // Nothing that is read touches it.
    final numbers = _numbers(size);
    bool clear(Offset at) {
      final disc = Rect.fromCircle(center: at, radius: SkyArt.sunRadius + 8);
      return !numbers.any(disc.overlaps);
    }

    if (up > .3) {
      final x = size.width - (size.width < 300 ? 31 : 38);
      final at = Offset(x, 52 - 16 * up);
      return x - SkyArt.sunRadius < words.width + 4 || !clear(at) ? null : at;
    }

    final art = this.art;
    if (art == null || art.layout.width > size.width) return null;
    // It comes up and goes down in a gap between two summits.
    final gaps = [
      for (var i = 0; i < art.peaks.length; i++)
        art.layout.middle(i) + art.layout.step / 2,
      art.layout.first - art.layout.step / 2,
    ].where((x) => x > size.width * .4 && x < size.width - 24).toList();
    gaps.sort((a, b) => t < .5 ? a.compareTo(b) : b.compareTo(a));
    for (final x in gaps) {
      final at = Offset(x, size.height - art.skyline(x) - 10 + (.15 - up) * 60);
      if (clear(at)) return at;
    }
    return null;
  }

  /// How far the gradient is drawn out, so that the bright horizon begins under
  /// the lowest thing there is to read.
  double _calm(Size size) {
    final sky = look.sky;
    final low = _numbers(size)
        .fold(words.height, (y, rect) => math.max(y, rect.bottom));
    var reach = 1.1;
    for (; reach < 2.2; reach += .05) {
      final at = low / (size.height * reach);
      final color = at < SkyArt.middle
          ? Color.lerp(sky.top, sky.mid, at / SkyArt.middle)!
          : Color.lerp(sky.mid, sky.bottom, (at - SkyArt.middle) / .32)!;
      if (sky.behindText(color) == color) break;
    }
    return reach;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final sky = look.sky;
    final (day, t) = _moment;
    final art = SkyArt.of(sky, moon: day ? null : moonPhase(date));
    canvas
      ..save()
      ..scale(size.width, size.height * _calm(size))
      ..drawPicture(art.gradient)
      ..restore();

    final rects = [
      Rect.fromLTWH(0, 0, size.width * .72, words.height),
      ..._numbers(size),
    ];
    if (sky.stars > .1) {
      StarField.of(size, rects).paint(canvas, size, rects, sky.stars);
    }
    final shown = switch (look.weather) {
      null || CampusWeatherKind.clear || CampusWeatherKind.partlyCloudy => 1.0,
      CampusWeatherKind.fog => .4,
      _ => 0.0,
    };
    if (shown > 0) {
      final at = place(size);
      final glow =
          at ?? Offset(size.width * (t < .5 ? .6 : .85), size.height * .7);
      final low = math.pow((2 * t - 1).abs(), 1.5) as double;
      canvas
        ..save()
        ..translate(glow.dx, glow.dy)
        ..save()
        ..scale(size.height * (day ? .34 + .2 * low : .28))
        ..drawPicture(art.glow)
        ..restore();
      if (shown == 1 && at != null) canvas.drawPicture(art.disc);
      canvas.restore();
    }
    if ((look.weather?.cloudCover ?? 0) == 0) return;

    canvas.save();
    CloudPainter(
      LandscapeScene(
        look: look,
        date: date,
        height: size.height,
        pan: const LandscapePan.still(LandscapeView.today),
        words: rects,
      ),
    ).paint(canvas, size);
    canvas.restore();
    if (Precipitation.falls(look.weather)) {
      Precipitation.of(size, look.weather!).paint(canvas, size, look, 0);
    }
  }

  @override
  bool shouldRepaint(RangeSkyPainter old) =>
      old.look != look ||
      old.date != date ||
      old.words != words ||
      old.art != art;
}

/// The mountains of [art] on their way up, and one of them in front.
///
/// Nothing is painted again here: pictures move, and what stands behind goes
/// under a thin sheet of air.
class RangePainter extends CustomPainter {
  RangePainter(
    this.art, {
    this.last,
    required this.rise,
    required this.front,
    required this.forward,
  }) : super(repaint: Listenable.merge([rise, front]));

  final RangeArt art;

  /// What stood here before. It goes down first.
  final RangeArt? last;
  final Animation<double> rise, front;

  /// How far a peak has come forward, from 0 to 1.
  final double Function(int index) forward;

  /// The share of [rise] that the way down takes, and that one peak takes.
  static const _down = .2, _one = .5;

  /// When mountain [index] of [count] is on its way up.
  static Interval way(int index, int count, {required bool again}) {
    final start = again ? _down : 0.0;
    final late = count < 2 ? 0.0 : index / (count - 1) * (1 - start - _one);
    return Interval(
      start + late,
      start + late + _one,
      curve: RidgeMotion.enter,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..translate(0, size.height)
      ..drawPicture(art.ground);

    if (last case final last? when rise.value < _down) {
      final gone = Curves.easeIn.transform(rise.value / _down);
      canvas
        ..save()
        ..translate(0, gone * last.layout.high);
      for (final i in last.order) {
        canvas.drawPicture(last.mountains[i]!.picture);
      }
      canvas.restore();
    }

    final count = art.peaks.length;
    double up(int i) =>
        way(i, count, again: last != null).transform(rise.value);

    final most = [for (var i = 0; i < count; i++) forward(i)].reduce(math.max);
    void draw(int i) {
      final mountain = art.mountains[i]!;
      canvas
        ..save()
        ..translate(0, (1 - up(i)) * (mountain.height + 12))
        ..drawPicture(mountain.picture);
      final behind = most - forward(i);
      if (behind > 0) {
        canvas.drawPath(
          mountain.outline,
          Paint()..color = art.air.withValues(alpha: .7 * behind),
        );
      }
      canvas.restore();
    }

    art.order.forEach(draw);
    for (final i in art.order) {
      final f = forward(i);
      if (f <= 0) continue;
      final mountain = art.mountains[i]!;
      final x = art.layout.middle(i);
      // It grows wider on its way, but never higher than its mark.
      canvas
        ..save()
        ..translate(x, 0)
        ..scale(1 + .08 * f, 1)
        ..translate(-x, 0);
      if (f < 1) {
        canvas.saveLayer(
          mountain.outline.getBounds().inflate(12),
          Paint()..color = Colors.black.withValues(alpha: f),
        );
      }
      canvas.drawPicture(art.front(i));
      if (f < 1) canvas.restore();
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(RangePainter old) => old.art != art || old.last != last;
}
