import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../api/amathuba/learning_api.dart';
import '../../../ui/landscape/campus_sky.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/range/range_art.dart';
import '../../../ui/landscape/range/range_painters.dart';
import '../../../ui/landscape/sky_art.dart';
import '../../../ui/ridge_components.dart';
import '../course_labels.dart';
import '../learning_course_components.dart' show largeText;
import 'course_standing.dart';
import 'mark_scene.dart';

/// The courses of a year side by side: the mark of each large, over its own
/// mountain, which is as high as the mark.
///
/// All mountains are measured alike, so they compare at a glance. The size of a
/// card depends on the names alone. Marks that arrive later fade into it.
class CourseStandings extends StatelessWidget {
  const CourseStandings({
    super.key,
    required this.standings,
    required this.onOpen,
  });

  final List<CourseStanding> standings;
  final ValueChanged<AmathubaCourse> onOpen;

  static const _gap = 12.0;

  /// The size of the mark.
  static const double _figure = 34;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final style = context.type.lead;
      // As many as have room for their longest word, and for "100%".
      final word = [
        measureText(context, '100%', context.type.figure(_figure)).width,
        for (final standing in standings)
          for (final word in standing.name.split(' '))
            measureText(context, word, style).width,
      ].reduce(math.max);
      final across = ((box.maxWidth + _gap) / (math.max(124, word + 30) + _gap))
          .floor()
          .clamp(1, 4);
      final rows = <List<CourseStanding>>[];
      for (var i = 0; i < standings.length; i += across) {
        rows.add(standings.sublist(i, math.min(i + across, standings.length)));
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: _gap,
        children: [
          for (final row in rows)
            _row(
              context,
              box.maxWidth,
              math.min(across, standings.length),
              row,
            ),
        ],
      );
    },
  );

  Widget _row(
    BuildContext context,
    double width,
    int across,
    List<CourseStanding> row,
  ) {
    final type = context.type;
    final each = (width - _gap * (across - 1)) / across;
    final tall = [
      for (final standing in row)
        measureText(context, standing.name, type.lead, each - 28).height +
            switch (standing.note) {
              null => 0.0,
              final note =>
                4 + measureText(context, note, type.meta, each - 28).height,
            },
    ].reduce(math.max);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, standing) in row.indexed) ...[
          if (i > 0) const SizedBox(width: _gap),
          SizedBox(
            width: each,
            child: RidgePress(
              label: standing.heard,
              onTap: () => onOpen(standing.course),
              focusRadius: RidgeRadius.card,
              child: RidgeCard(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Peak(standing, width: each),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 11, 14, 14),
                      child: SizedBox(
                        height: tall,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            EvenText(standing.name, style: type.lead),
                            if (standing.note case final note?)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: EvenText(note, style: type.meta),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// A course of an earlier year: its name and its mark on one line.
class EarlierStanding extends StatelessWidget {
  const EarlierStanding(this.standing, {super.key, required this.onTap});

  final CourseStanding standing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    final figure = RidgeArrival(
      stamp: standing.loading ? null : standing.figure ?? standing.word,
      resize: false,
      child: Text(
        standing.figure ?? standing.word ?? '',
        style: standing.figure == null ? type.meta : type.figure(20),
      ),
    );
    final name = Text(standing.name, style: type.body);
    return RidgePress(
      label: standing.heard,
      onTap: onTap,
      depth: .985,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 26),
          child: largeText(context)
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [name, figure],
                )
              : Row(
                  children: [
                    Expanded(child: name),
                    const SizedBox(width: RidgeSpace.m),
                    figure,
                  ],
                ),
        ),
      ),
    );
  }
}

class _Peak extends StatefulWidget {
  const _Peak(this.standing, {required this.width});

  final CourseStanding standing;
  final double width;

  @override
  State<_Peak> createState() => _PeakState();
}

class _PeakState extends State<_Peak> {
  static const _still = AlwaysStoppedAnimation(1.0);

  /// The height of 100, and how far the foot lies under the edge.
  static const _high = 62.0, _sunk = 16.0;

  /// How much of the right side a mountain can take.
  static const _foot = 150.0;

  RangeArt? _art;

  @override
  void dispose() {
    _art?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final standing = widget.standing, width = widget.width;
    final type = context.type;
    final look = markLight(context, clouds: false).look;
    final ink = look.sky.text;
    final figure = type.figure(CourseStandings._figure).copyWith(color: ink);
    final word = type.label.copyWith(color: ink);
    final number = measureText(context, '100%', figure);
    final top = 10 + number.height;
    // A narrow card has the mountain under its number, so that they never meet,
    // not even over 100. In a wide one they stand side by side.
    final land =
        (width - _foot > 14 + number.width
                ? math.max(top + 10, _high + 18)
                : top + _high + 6)
            .roundToDouble();

    final layout = RangeLayout(
      width: width,
      high: _high + _sunk,
      first: math.max(width * .64, width - 74),
      step: 56,
    );
    // Without a mark there is only the land.
    final peaks = [
      if (standing.height case final height?)
        RangePeak(
          seed: courseSeed(standing.course),
          color: coursePaintOf(context, standing.course).solid,
          height:
              (_sunk + _high * height.clamp(0, 108) / 100) / (_high + _sunk),
        ),
    ];
    if (_art?.shows(peaks, layout, look) != true) {
      _art?.dispose();
      _art = RangeArt(peaks, layout, look);
    }

    return SizedBox(
      height: land,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(painter: _SkyPainter(look.sky, words: top)),
          ),
          RidgeArrival(
            stamp: standing.loading ? null : standing.figure ?? standing.word,
            resize: false,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_art case final art?)
                  Positioned.fill(
                    bottom: -_sunk,
                    child: CustomPaint(
                      painter: art.peaks.isEmpty
                          ? _LandPainter(
                              Color.lerp(
                                coursePaintOf(context, standing.course).solid,
                                look.sky.bottom,
                                .3,
                              )!,
                            )
                          : RangePainter(
                              art,
                              rise: _still,
                              front: _still,
                              forward: (_) => 0,
                            ),
                    ),
                  ),
                Positioned(
                  left: 14,
                  right: 14,
                  top: 10,
                  child: standing.loading
                      ? Align(
                          alignment: AlignmentDirectional.topStart,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 7),
                            child: SizedBox(
                              width: 74,
                              height: 24,
                              child: DecoratedBox(
                                decoration: ShapeDecoration(
                                  color: ink.withValues(alpha: .16),
                                  shape: ridgeShape(RidgeRadius.tag),
                                ),
                              ),
                            ),
                          ),
                        )
                      : EvenText(
                          standing.figure ?? standing.word!,
                          style: standing.figure == null ? word : figure,
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Only the light of the hour. The sun, the moon and the clouds are in the
/// large picture at the top, and would be too much in each of these.
class _SkyPainter extends CustomPainter {
  const _SkyPainter(this.sky, {required this.words});

  final CampusSky sky;

  /// How low the mark reaches. The bright horizon begins under it.
  final double words;

  /// How far the gradient is drawn out for that.
  static double reach(CampusSky sky, double words, double height) {
    var reach = 1.3;
    for (; reach < 3; reach += .05) {
      final at = words / (height * reach);
      final color = at < SkyArt.middle
          ? Color.lerp(sky.top, sky.mid, at / SkyArt.middle)!
          : Color.lerp(
              sky.mid,
              sky.bottom,
              ((at - SkyArt.middle) / .32).clamp(0, 1),
            )!;
      if (sky.behindText(color) == color) break;
    }
    return reach;
  }

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..clipRect(Offset.zero & size)
    ..scale(size.width, size.height * reach(sky, words, size.height))
    ..drawPicture(SkyArt.of(sky).gradient);

  @override
  bool shouldRepaint(_SkyPainter old) => old.sky != sky || old.words != words;
}

/// Low land in the colour of the course, where no mountain stands yet.
class _LandPainter extends CustomPainter {
  const _LandPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Size(:width, :height) = size;
    // The foot of the picture lies under the edge of the card.
    final edge = height - _PeakState._sunk;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawPath(
        Path()
          ..moveTo(0, edge - 7)
          ..cubicTo(
            width * .3,
            edge - 5,
            width * .5,
            edge - 17,
            width * .76,
            edge - 17,
          )
          ..quadraticBezierTo(width * .9, edge - 17, width, edge - 12)
          ..lineTo(width, height)
          ..lineTo(0, height)
          ..close(),
        Paint()..color = color,
      );
  }

  @override
  bool shouldRepaint(_LandPainter old) => old.color != color;
}
