import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/campus/campus_weather.dart';
import '../../../theme/oklch.dart';
import '../art_cache.dart';
import '../campus_sky.dart';
import '../landscape_look.dart';
import '../scene_light.dart';
import 'range_shapes.dart';

/// The light on a range at [date]. The words have the left of its sky, so the
/// sun and the moon keep to the right, and that is where the light comes from:
/// the morning is a mirrored afternoon. Around noon the real sun stands behind
/// whoever looks at the mountain and makes it flat, so it never gets that high.
MountainLight lightFromTheRight(DateTime date, CampusWeatherKind? weather) {
  final solar = capeTownSun(date);
  final noon = (solar.rise + solar.set) / 2;
  final hour = date.hour + date.minute / 60;
  final late = noon + math.max((hour - noon).abs(), 2.8);
  return MountainLight.at(
    DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).add(Duration(minutes: (late * 60).round() % (24 * 60))),
    weather,
  );
}

/// One mountain of a [RangeArt]. Without a [height] nobody knows yet how high
/// it will be, and its place stays empty.
@immutable
class RangePeak {
  const RangePeak({required this.seed, required this.color, this.height});

  /// Picks the outline, and always the same one.
  final String seed;
  final Color color;

  /// From 0 to 1.
  final double? height;

  @override
  bool operator ==(Object other) =>
      other is RangePeak &&
      other.seed == seed &&
      other.color == color &&
      other.height == height;

  @override
  int get hashCode => Object.hash(seed, color, height);
}

/// Where the mountains stand.
@immutable
class RangeLayout {
  const RangeLayout({
    required this.width,
    required this.high,
    required this.first,
    required this.step,
    this.number = Size.zero,
  });

  final double width;

  /// The height of a mountain of 1, in pixels above the ground. It is the same
  /// whatever else is in the range.
  final double high;

  /// The middle of the first column, and how far it is to the next.
  final double first, step;

  /// The room for the number over each summit, or nothing.
  final Size number;

  double middle(int index) => first + step * index;

  /// Half the foot of a mountain. Neighbours stand in one another.
  double get reach => (step * 1.5).clamp(56, high * 1.15);

  @override
  bool operator ==(Object other) =>
      other is RangeLayout &&
      other.width == width &&
      other.high == high &&
      other.first == first &&
      other.step == step &&
      other.number == number;

  @override
  int get hashCode => Object.hash(width, high, first, step, number);
}

/// A mountain that has been painted, with its summit [height] above the ground.
typedef RangeMountain = ({Path outline, double height, ui.Picture picture});

/// The mountains of one range in one light. Each is a picture of its own, so
/// that they can rise and come forward without being painted again.
///
/// The ground is y = 0, and x runs over [RangeLayout.width].
class RangeArt {
  RangeArt(this.peaks, this.layout, this.look)
    : light = SceneLight(look.sky, look.light.city) {
    _shapes = _shapesOf(peaks);
    _sides = [for (var i = 0; i < peaks.length; i++) _sidesOf(i)];
    order = [
      for (final (i, peak) in peaks.indexed)
        if (peak.height != null) i,
    ]..sort((a, b) => _far(b).compareTo(_far(a)));

    final painted = <int, RangeMountain>{};
    var behind = Path();
    for (final i in order) {
      final cut = _cut(i);
      final outline = cut.outline.shift(Offset(layout.middle(i), 0));
      painted[i] = (
        outline: outline,
        height: _high(i),
        picture: recordPicture((c) {
          _shadow(c, outline, behind);
          c.translate(layout.middle(i), 0);
          _mountain(c, _seen(peaks[i].color), cut, _high(i), .58);
        }),
      );
      behind = Path.combine(PathOperation.union, behind, outline);
    }
    _whole = behind;
    mountains = [for (var i = 0; i < peaks.length; i++) painted[i]];
    ground = recordPicture(_hills);
  }

  final List<RangePeak> peaks;
  final RangeLayout layout;
  final LandscapeLook look;
  final SceneLight light;

  /// One for each of [peaks], or null where the height isn't known.
  late final List<RangeMountain?> mountains;

  /// From back to front.
  late final List<int> order;

  /// Low hills behind all of it.
  late final ui.Picture ground;

  late final List<RangeShape> _shapes;

  /// How far each mountain reaches to the left and to the right.
  late final List<(double, double)> _sides;

  /// All of them as one outline.
  late final Path _whole;

  CampusSky get _sky => look.sky;

  /// What lies between here and a mountain that has stepped back. By day that
  /// is haze, and in the evening the blue of the sky.
  Color get air => _sky.isDark
      ? mixed(_sky.mid, _sky.bottom, .1)
      : mixed(_sky.bottom, _sky.mid, .25);

  /// Whether this is what [peaks] look like at [layout] in the light of [look].
  bool shows(List<RangePeak> peaks, RangeLayout layout, LandscapeLook look) =>
      layout == this.layout &&
      look == this.look &&
      listEquals(peaks, this.peaks);

  void dispose() {
    ground.dispose();
    for (final mountain in mountains) {
      mountain?.picture.dispose();
    }
    for (final picture in _fronts.values) {
      picture.dispose();
    }
  }

  /// Even nothing out of a hundred is a little hill.
  double _high(int i) => math.max(peaks[i].height ?? 0, .02) * layout.high;

  /// Lower ones stand in front, so that every summit is seen. Of two that are
  /// about as high, every second one does.
  double _far(int i) => _high(i) + (i.isOdd ? 9 : 0);

  RangeCut _cut(int i) =>
      _shapes[i].cut(left: _sides[i].$1, right: _sides[i].$2, high: _high(i));

  final _fronts = <int, ui.Picture>{};

  /// Mountain [i] when it has come forward: out of the haze, with its shadow on
  /// the others. In the evening the last light is on it.
  ui.Picture front(int i) => _fronts[i] ??= recordPicture((c) {
    var own = _seen(peaks[i].color);
    if (_sky.isDark) {
      final look = oklchOf(own);
      own = oklch((l: look.l + .075, c: look.c * 1.12, h: look.h));
    }
    _shadow(c, mountains[i]!.outline, _whole);
    c.translate(layout.middle(i), 0);
    _mountain(c, own, _cut(i), _high(i), .3);
  });

  /// How high the range is at [x].
  double skyline(double x) {
    var high = 0.0;
    for (final i in order) {
      final (left, right) = _sides[i];
      final from = x - layout.middle(i);
      final side = from / (from < 0 ? left : right);
      high = math.max(high, _shapes[i].heightAt(side) * _high(i));
    }
    return high;
  }

  /// Where the number of mountain [i] stands: over its summit, in the sky.
  Rect? numberOf(int i) => layout.number.isEmpty || peaks[i].height == null
      ? null
      : Rect.fromLTWH(
          layout.middle(i) - layout.number.width / 2,
          -_high(i) - layout.number.height - 2,
          layout.number.width,
          layout.number.height,
        );

  /// The same course has the same outline every time, unless a neighbour has
  /// it too.
  static List<RangeShape> _shapesOf(List<RangePeak> peaks) {
    final all = RangeShape.all;
    final picked = <int>[];
    for (final peak in peaks) {
      var shape =
          peak.seed.codeUnits.fold(7, (h, c) => (h * 33 + c) & 0x7fffffff) %
          all.length;
      while (picked.reversed.take(3).contains(shape) ||
          peaks.length < 3 && all[shape].flat) {
        shape = (shape + 1) % all.length;
      }
      picked.add(shape);
    }
    return [for (final i in picked) all[i]];
  }

  /// A mountain falls away more steeply towards a much lower one, so that it
  /// doesn't stand behind the number of that.
  (double, double) _sidesOf(int i) {
    final shape = _shapes[i];
    var left = layout.reach * shape.left, right = layout.reach * shape.right;
    for (final (j, other) in peaks.indexed) {
      if (j == i || other.height == null) continue;
      final from = layout.middle(j) - layout.middle(i);
      final near = from.abs() - layout.number.width / 2 - 3;
      bool hides(double side) =>
          shape.heightAt(near / side * from.sign) * _high(i) > _high(j) + 1;
      while (from < 0 && hides(left)) {
        left *= .96;
      }
      while (from > 0 && hides(right)) {
        right *= .96;
      }
    }
    return (left, right);
  }

  /// A pigment in the light of this hour. The evening makes it deeper, not
  /// grey.
  Color _seen(Color own) {
    final evening = mixed(mixed(_sky.shade, Colors.white, .5), _sky.bottom, .2);
    final by = mixed(
      Colors.white,
      evening,
      _sky.isDark ? .12 + .55 * light.lamps : .7 * light.lamps,
    );
    return Color.from(
      alpha: 1,
      red: own.r * by.r,
      green: own.g * by.g,
      blue: own.b * by.b,
    );
  }

  /// [haze] is how much of the air lies at its foot.
  void _mountain(Canvas c, Color own, RangeCut cut, double high, double haze) {
    final lit = mixed(own, _sky.light, .62);
    final dark = mixed(own, mixed(_sky.shade, Colors.black, .72), .62);
    final top = Offset(0, -high);
    c
      ..drawPath(
        cut.outline,
        Paint()
          ..shader = ui.Gradient.linear(
            top,
            Offset.zero,
            [own, own, mixed(own, _sky.bottom, haze)],
            const [0, .35, 1],
          ),
      )
      ..save()
      ..clipPath(cut.outline);
    void face(Path path, double tone, [double strength = 1]) {
      final amount = (tone.abs() * strength).clamp(0.0, .7);
      if (amount < .015) return;
      final color = tone > 0 ? lit : dark;
      c.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            top,
            Offset.zero,
            [
              color.withValues(alpha: amount),
              color.withValues(alpha: amount * .8),
              color.withValues(alpha: 0),
            ],
            const [0, .5, .95],
          ),
      );
    }

    final tones = look.light;
    face(cut.away, -.3);
    face(cut.cliff, .1);
    face(cut.east, tones.east, 1.5);
    face(cut.west, tones.west, 1.5);
    face(cut.eastSteep, tones.eastSteep - tones.east, 1.7);
    face(cut.westSteep, tones.westSteep - tones.west, 1.7);
    // The cut edge catches the light from the right.
    c
      ..drawPath(
        Path.combine(
          PathOperation.difference,
          cut.outline,
          cut.outline.shift(const Offset(-1.1, 1.1)),
        ),
        Paint()
          ..color = mixed(
            own,
            _sky.light,
            .7,
          ).withValues(alpha: .35 + .4 * tones.rim.abs()),
      )
      ..restore();
  }

  /// What lies behind a sheet is a little deeper. The sky is far too far away
  /// to catch its shadow.
  void _shadow(Canvas c, Path outline, Path behind) {
    c
      ..save()
      ..clipPath(behind);
    final shadow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..color = mixed(_sky.shade, Colors.black, .3).withValues(alpha: .07);
    for (final wide in const [9.0, 6.0, 3.0]) {
      c.drawPath(outline, shadow..strokeWidth = wide);
    }
    c.restore();
  }

  /// Soft land far behind, in the colours of the air. It has no summit that
  /// could be taken for one.
  void _hills(Canvas c) {
    final h = layout.high;
    // With nothing in front of them they may be a little higher.
    final by = order.isEmpty ? 1.9 : 1.0;
    for (final (low, far, phase) in const [(.27, .6, .3), (.17, .4, 2.1)]) {
      final top = low * by;
      final path = Path()..moveTo(-60, 30);
      for (var x = -60.0; x <= layout.width + 60; x += 12) {
        path.lineTo(
          x,
          -h *
              (top +
                  .045 * by * math.sin(x / 61 + phase) +
                  .025 * math.sin(x / 27 + phase * 2)),
        );
      }
      path
        ..lineTo(layout.width + 60, 30)
        ..close();
      final color = mixed(_sky.back, _sky.bottom, far);
      c.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, -h * top), Offset.zero, [
            color,
            mixed(color, _sky.bottom, .7),
          ]),
      );
    }
  }
}
