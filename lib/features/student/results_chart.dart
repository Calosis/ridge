import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';

/// One mark in a [ResultsChart].
typedef ChartMark = ({
  /// Its place among the courses of the range.
  int index,
  String number,

  /// "CSC". The whole code is too long for a slice.
  String letters,
  String band,
  String spoken,
  RidgePaint paint,
});

/// How a ring of equal slices stands in a box, with a word beside each group
/// of them. The first slice begins at the top, and they run clockwise.
@immutable
class RingLayout {
  const RingLayout._(
    this.counts,
    this.center,
    this.radius,
    this.words, [
    this.turned = 0,
  ]);

  /// How many slices each group has.
  final List<int> counts;
  final Offset center;
  final double radius;

  /// Where the word of each group stands, or nothing if there is no room.
  final List<Rect> words;

  /// How far from the top the first slice begins.
  final double turned;

  /// A ring with less than this can't be read.
  static const least = 62.0;

  /// The largest ring that fits into [box] with [words] of these sizes around
  /// it. It is turned if that makes it clearly larger, because the words then
  /// stand above and below it. When it is still too small, it stands alone.
  factory RingLayout.fit(Size box, List<int> counts, List<Size> words) {
    final most = math.min(box.width, box.height) / 2;
    final upright = _largest(box, counts, words, most, const [0]);
    final turned = _largest(box, counts, words, most, [
      for (var step = 1; step < 12; step++) ...[
        step * math.pi / 12,
        -step * math.pi / 12,
      ],
    ]);
    final best = (turned?.radius ?? 0) > (upright?.radius ?? 0) * 1.1
        ? turned
        : upright;
    return best ??
        RingLayout._(counts, box.center(Offset.zero), most, const []);
  }

  static RingLayout? _largest(
    Size box,
    List<int> counts,
    List<Size> words,
    double most,
    List<double> turns,
  ) {
    for (var radius = most; radius >= least; radius -= 2) {
      for (final turn in turns) {
        final bare = RingLayout._(counts, Offset.zero, radius, const [], turn);
        final places = [
          for (final (i, size) in words.indexed) _beside(bare, i, size),
        ];
        final all = places.fold(
          Rect.fromCircle(center: Offset.zero, radius: radius),
          (all, place) => all.expandToInclude(place),
        );
        if (all.width > box.width || all.height > box.height) continue;
        if ([
          for (final (i, place) in places.indexed)
            for (final other in places.skip(i + 1)) place.overlaps(other),
        ].contains(true)) {
          continue;
        }
        final center = box.center(Offset.zero) - all.center;
        return RingLayout._(counts, center, radius, [
          for (final place in places) place.shift(center),
        ], turn);
      }
    }
    return null;
  }

  /// Right outside the middle of group [index], and as close as it can be.
  static Rect _beside(RingLayout ring, int index, Size size) {
    final before = ring.counts.take(index).fold(0, (sum, count) => sum + count);
    final (from, _) = ring.slice(before);
    final (last, sweep) = ring.slice(before + ring.counts[index] - 1);
    final to = Offset.fromDirection((from + last + sweep) / 2);
    for (var out = ring.radius; ; out++) {
      final place = Rect.fromCenter(
        center: to * out,
        width: size.width,
        height: size.height,
      );
      final near = Offset(
        0.0.clamp(place.left, place.right),
        0.0.clamp(place.top, place.bottom),
      );
      if (near.distance >= ring.radius + 9) return place;
    }
  }

  int get count => counts.fold(0, (sum, count) => sum + count);

  double get hole => radius * .55;
  double get thick => radius - hole;

  /// The gap between two groups, as an angle.
  double get _apart => counts.length < 2 ? 0 : 7 / radius;

  /// Where slice [index] begins, and how far it reaches. All are equal.
  (double, double) slice(int index) {
    final sweep = (2 * math.pi - counts.length * _apart) / count;
    var group = 0, rest = index;
    while (rest >= counts[group]) {
      rest -= counts[group++];
    }
    return (
      turned - math.pi / 2 + (group + .5) * _apart + index * sweep,
      sweep,
    );
  }

  /// Which way slice [index] lies.
  Offset towards(int index) {
    if (count == 1) return const Offset(0, 1);
    final (from, sweep) = slice(index);
    return Offset.fromDirection(from + sweep / 2);
  }

  Offset middle(int index) => center + towards(index) * ((radius + hole) / 2);

  /// The slice at [point], or null beside the ring and in its middle.
  int? at(Offset point) {
    final from = point - center;
    if (from.distance < hole - 4 || from.distance > radius + 10) return null;
    var near = 0;
    for (var i = 1; i < count; i++) {
      final to = from / from.distance;
      if ((to - towards(i)).distance < (to - towards(near)).distance) near = i;
    }
    return near;
  }

  /// Whether a block of [size] stands within every slice.
  bool holds(Size size) {
    final arc = count == 1
        ? double.infinity
        : slice(0).$2 * (radius + hole) / 2;
    return [for (var i = 0; i < count; i++) towards(i)].every((to) {
      final x = to.dx.abs(), y = to.dy.abs();
      return size.width * x + size.height * y <= thick + 6 &&
          size.width * y + size.height * x <= arc + 6;
    });
  }

  @override
  bool operator ==(Object other) =>
      other is RingLayout &&
      other.center == center &&
      other.radius == radius &&
      other.turned == turned &&
      listEquals(other.counts, counts) &&
      listEquals(other.words, words);

  @override
  int get hashCode => Object.hash(
    center,
    radius,
    turned,
    Object.hashAll(counts),
    Object.hashAll(words),
  );
}

/// The marks of a year as everybody knows them from school: a ring with one
/// slice for each, the best class first.
///
/// Every mark counts equally in the average, so the slices are equal, and how
/// much of the ring a class has is how many marks fell in it. That word stands
/// beside its slices, and the marks stand on them.
class ResultsChart extends StatelessWidget {
  const ResultsChart({
    super.key,
    required this.marks,
    required this.layout,
    required this.answer,
    required this.open,
    required this.front,
    required this.forward,
    required this.chosen,
    required this.onChoose,
  });

  /// In the order of the ring.
  final List<ChartMark> marks;
  final RingLayout layout;

  /// The number and the word in the middle, or nothing if they stand elsewhere.
  final Widget? answer;

  /// How far the ring has opened, and how far a slice is on its way out.
  final Animation<double> open, front;

  /// How far course [ChartMark.index] has come forward, from 0 to 1.
  final double Function(int index) forward;
  final int chosen;
  final ValueChanged<int?> onChoose;

  /// How far a slice comes out.
  static const _out = 7.0;

  /// The words beside the groups.
  static TextStyle words(BuildContext context) => context.type.lead;

  /// What stands on a slice: the mark, and the letters of the course under it.
  /// It grows with the ring, but not on top of large text.
  static TextStyle number(BuildContext context, RingLayout ring) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return context.type.figure(
      (ring.thick * .4 / scale).clamp(17, 24).roundToDouble(),
    );
  }

  static TextStyle letters(BuildContext context) => context.type.micro;

  /// The classes that have a mark, with how many.
  static Map<String, int> groups(List<ChartMark> marks) {
    final counts = <String, int>{};
    for (final mark in marks) {
      counts.update(mark.band, (count) => count + 1, ifAbsent: () => 1);
    }
    return counts;
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    Size measure(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout();
      final size = painter.size;
      painter.dispose();
      return size;
    }

    final numbers = [
      for (final mark in marks) measure(mark.number, number(context, layout)),
    ];
    final names = [
      for (final mark in marks) measure(mark.letters, letters(context)),
    ];
    final wide = [...numbers, ...names].map((s) => s.width).reduce(math.max);
    final numbered = layout.holds(numbers.first);
    final lettered = layout.holds(
      Size(wide, numbers.first.height + names.first.height - 4),
    );
    final words = groups(marks).keys.toList();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTapUp: (tap) {
        final at = layout.at(tap.localPosition);
        final index = at == null ? null : marks[at].index;
        onChoose(index == chosen ? null : index);
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: RingPainter(
                  layout: layout,
                  colors: [for (final mark in marks) mark.paint.solid],
                  shadow: context.rc.shadow,
                  open: open,
                  front: front,
                  forward: (i) => forward(marks[i].index),
                ),
              ),
            ),
          ),
          for (final (i, place) in layout.words.indexed)
            Positioned.fromRect(
              rect: place,
              child: ExcludeSemantics(
                child: FadeTransition(
                  opacity: open,
                  child: Text(
                    wordFor(words[i]),
                    textAlign: TextAlign.center,
                    softWrap: false,
                    style: ResultsChart.words(context),
                  ),
                ),
              ),
            ),
          if (answer case final answer?)
            Positioned.fromRect(
              rect: Rect.fromCircle(center: layout.center, radius: layout.hole),
              child: Center(child: answer),
            ),
          for (final (i, mark) in marks.indexed)
            Positioned.fromRect(
              rect: Rect.fromCenter(
                center: layout.middle(i),
                width: math.max(44, wide),
                height: math.max(44, layout.thick),
              ),
              child: Semantics(
                container: true,
                button: true,
                selected: mark.index == chosen,
                label: mark.spoken,
                sortKey: OrdinalSortKey(1 + i / 100),
                onTap: () => onChoose(mark.index == chosen ? null : mark.index),
                excludeSemantics: true,
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: front,
                    builder: (context, child) => Transform.translate(
                      offset: layout.towards(i) * _out * forward(mark.index),
                      child: child,
                    ),
                    child: FadeTransition(
                      opacity: open,
                      child: OverflowBox(
                        minWidth: 0,
                        minHeight: 0,
                        maxWidth: double.infinity,
                        maxHeight: double.infinity,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (numbered)
                              Text(
                                mark.number,
                                style: number(
                                  context,
                                  layout,
                                ).copyWith(color: mark.paint.onSolid),
                              ),
                            if (lettered)
                              Transform.translate(
                                offset: const Offset(0, -3),
                                child: Text(
                                  mark.letters,
                                  style: letters(context)
                                      .copyWith(color: mark.paint.onSolid),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// "Upper second" stands on two lines, so that the ring can be larger.
  static String wordFor(String band) => band.replaceFirst(' ', '\n');
}

/// Slices of coloured paper, with the light from the right as on the mountains.
class RingPainter extends CustomPainter {
  RingPainter({
    required this.layout,
    required this.colors,
    required this.shadow,
    required this.open,
    required this.front,
    required this.forward,
  }) : super(repaint: Listenable.merge([open, front]));

  final RingLayout layout;
  final List<Color> colors;
  final Color shadow;
  final Animation<double> open, front;

  /// How far slice [index] has come out, from 0 to 1.
  final double Function(int index) forward;

  /// Half the cut between two slices, and how round their corners are.
  static const _cut = 1.25, _round = 2.5;

  /// Up and to the right.
  static const _light = -math.pi / 4;

  /// A slice around the origin, without its round edge.
  Path _slice(int index) {
    final outer = layout.radius - _round, inner = layout.hole + _round;
    if (layout.count == 1) {
      return Path()
        ..fillType = PathFillType.evenOdd
        ..addOval(Rect.fromCircle(center: Offset.zero, radius: outer))
        ..addOval(Rect.fromCircle(center: Offset.zero, radius: inner));
    }
    final (from, sweep) = layout.slice(index);
    const edge = _cut + _round;
    return Path()
      ..arcTo(
        Rect.fromCircle(center: Offset.zero, radius: outer),
        from + edge / outer,
        sweep - 2 * edge / outer,
        true,
      )
      ..arcTo(
        Rect.fromCircle(center: Offset.zero, radius: inner),
        from + sweep - edge / inner,
        -(sweep - 2 * edge / inner),
        false,
      )
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(layout.center.dx, layout.center.dy);
    final whole = Rect.fromCircle(center: Offset.zero, radius: layout.radius);
    if (open.value < 1) {
      canvas.clipPath(
        Path()
          ..moveTo(0, 0)
          ..arcTo(
            whole.inflate(24),
            -math.pi / 2,
            2 * math.pi * open.value.clamp(0.0, .9999),
            false,
          )
          ..close(),
      );
    }
    final slices = [for (var i = 0; i < colors.length; i++) _slice(i)];
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    // The one that comes out lies over its neighbours.
    final order = [for (var i = 0; i < colors.length; i++) i]
      ..sort((a, b) => forward(a).compareTo(forward(b)));
    for (final i in order) {
      final out = forward(i);
      final at = layout.towards(i) * ResultsChart._out * out;
      canvas
        ..save()
        ..translate(at.dx - 1 - out, at.dy + 2 + 2 * out);
      for (final wide in const [2.0, 5.0, 9.0]) {
        canvas.drawPath(
          slices[i],
          edge
            ..strokeWidth = _round * 2 + wide
            ..color = shadow.withValues(alpha: shadow.a * (.45 + .3 * out)),
        );
      }
      canvas.restore();
    }
    for (final i in order) {
      final own = colors[i];
      final at = layout.towards(i) * ResultsChart._out * forward(i);
      final face = LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [own, own, Color.lerp(own, Colors.black, .2)!],
        stops: const [0, .35, 1],
      ).createShader(whole);
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..drawPath(slices[i], Paint()..shader = face)
        ..drawPath(
          slices[i],
          Paint()
            ..shader = face
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = _round * 2,
        );
      _rims(canvas, i);
      canvas.restore();
    }
  }

  /// The cut edge catches the light: outside on the right, inside on the left.
  void _rims(Canvas canvas, int index) {
    final (from, sweep) = layout.slice(index);
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.1;
    const part = math.pi / 24;
    for (final (radius, side) in [
      (layout.radius - .6, 1),
      (layout.hole + .6, -1),
    ]) {
      final inset = layout.count == 1 ? 0 : (_cut + _round) / radius;
      final start = from + inset, end = from + sweep - inset;
      for (var a = start; a < end; a += part) {
        final light = side * math.cos(a + part / 2 - _light);
        if (light <= .05) continue;
        canvas.drawArc(
          Rect.fromCircle(center: Offset.zero, radius: radius),
          a,
          math.min(part, end - a),
          false,
          rim..color = Colors.white.withValues(alpha: .42 * light),
        );
      }
    }
  }

  @override
  bool shouldRepaint(RingPainter old) =>
      old.layout != layout ||
      old.shadow != shadow ||
      !listEquals(old.colors, colors);
}
