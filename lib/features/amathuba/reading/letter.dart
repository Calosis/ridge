import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/subjects/course_scene.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_skeleton.dart';

/// The world of a course under the title of something that was written in it.
RidgeHeaderScene letterScene(BuildContext context, String seed) =>
    RidgeHeaderScene(
      height: (MediaQuery.sizeOf(context).width * .27).clamp(96, 168),
      builder: (context, clear) => CourseScene(seed, words: clear),
    );

/// Where a letter is from and when it came, on the pigment of its course.
class LetterHead extends StatelessWidget implements PreferredSizeWidget {
  const LetterHead._(this.from, this.when, this.paint, this._height);

  factory LetterHead.of(
    BuildContext context, {
    required String from,
    required String? when,
    required RidgePaint paint,
  }) => LetterHead._(
    from,
    when,
    paint,
    MediaQuery.textScalerOf(context)
            .clamp(maxScaleFactor: _most)
            .scale(when == null ? 21 : 41) +
        _above +
        6,
  );

  final String from;
  final String? when;
  final RidgePaint paint;
  final double _height;

  /// The lines have a fixed place under the title.
  static const _most = 1.5;
  static const _above = 7.0;

  @override
  Size get preferredSize => Size.fromHeight(_height);

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: _most,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: _above),
        Text(
          from,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.type.label.copyWith(
            color: paint.onSolid,
            height: 1.35,
          ),
        ),
        if (when case final date?)
          Text(
            date,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.type.meta.copyWith(color: paint.onSolid2),
          ),
      ],
    ),
  );
}

/// A sheet of paper with a text on it. The wider it is, the wider its margins,
/// so that a line never gets longer than one can follow.
class LetterSheet extends StatelessWidget {
  const LetterSheet({super.key, required this.child});

  final Widget child;

  /// About 75 letters of reading text.
  static const _line = 540.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final line = MediaQuery.textScalerOf(context).scale(_line);
      final least = box.maxWidth < 560 ? 20.0 : 32.0;
      final side = math.min(math.max(least, (box.maxWidth - line) / 2), 56.0);
      final above = side > 28 ? 32.0 : 20.0;
      return RidgeCard(
        padding: EdgeInsets.fromLTRB(side, above, side, above),
        child: SizedBox(width: double.infinity, child: child),
      );
    },
  );
}

/// The lines of a letter that is on its way.
class LetterSkeleton extends StatelessWidget implements RidgeStandIn {
  const LetterSkeleton({super.key});

  static const _lines = [.38, 0.0, .96, 1.0, .92, .54, 0.0, .98, .9, .97, .3];

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: RidgeSpace.l),
    child: RidgeSkeleton(
      child: LetterSheet(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            for (final width in _lines)
              if (width == 0)
                const SizedBox.shrink()
              else
                FractionallySizedBox(
                  widthFactor: width,
                  child: const SkeletonBlock(),
                ),
          ],
        ),
      ),
    ),
  );
}
