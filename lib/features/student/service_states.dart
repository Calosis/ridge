import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';

/// A note above the content. It is a sentence, so it keeps a readable width on
/// pages that spread into columns.
class ServiceNote extends StatelessWidget {
  const ServiceNote(this.note, {super.key});

  final RidgeNote note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: RidgeSpace.m),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: RidgeSpace.maxContent),
        child: note,
      ),
    ),
  );
}

/// A placeholder line, as a share of the width it is given.
class SkeletonLine extends StatelessWidget {
  const SkeletonLine(this.width, {super.key, this.height = 12});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    widthFactor: width,
    alignment: AlignmentDirectional.centerStart,
    child: SkeletonBlock(height: height),
  );
}

/// Dated rows on paper, for notices and the timetable.
class DatedRowsSkeleton extends StatelessWidget implements RidgeStandIn {
  const DatedRowsSkeleton({super.key});

  @override
  Widget build(BuildContext context) => RidgeColumns(
    minWidth: 300,
    gap: RidgeSpace.xl,
    runGap: 0,
    stretch: false,
    children: [
      for (final rows in const [2, 3])
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: RidgeSkeleton(
                  child: SkeletonBlock(width: 120, height: 20),
                ),
              ),
            ),
            RidgeCard(
              child: RidgeSkeleton(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < rows; i++) ...[
                      if (i > 0) const SizedBox(height: 26),
                      SkeletonLine(i.isEven ? .72 : .54, height: 15),
                      const SizedBox(height: 9),
                      const SkeletonLine(.9),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
    ],
  );
}
