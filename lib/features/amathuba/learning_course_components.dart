import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';

const coursePagePadding = EdgeInsets.fromLTRB(20, 24, 20, 36);

bool learningMatches(String query, Iterable<String> fields) {
  final terms = query.trim().toLowerCase().split(RegExp(r'\s+'));
  final text = fields.join(' ').toLowerCase();
  return terms.every(text.contains);
}

/// The line that opens every section of a course: the answer first, then at
/// most one sentence of fact.
///
/// Fall back to the section's plain name while a count is unknown. Never guess.
class CourseAnswer extends StatelessWidget {
  const CourseAnswer(this.answer, {super.key, this.detail, this.trailing});

  final String answer;
  final String? detail;

  /// One 44 px [RidgeRoundButton] at most. Filters go below.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: RidgeSpace.l),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  container: true,
                  header: true,
                  child: Text(answer, style: context.type.figure(26)),
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: RidgeSpace.m),
                trailing!,
              ],
            ],
          ),
        ),
        if (detail != null) Text(detail!, style: context.type.meta),
      ],
    ),
  );
}

/// Keeps messages and single lists readable on a page that is wider than text
/// should be.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: RidgeSpace.maxContent),
      child: child,
    ),
  );
}

/// Text about a third larger than normal, or more. Rows then get more lines and
/// things that sit side by side go under each other.
bool largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 12.9;

/// Whether two columns of rows fit next to each other on this page.
bool fitsTwoColumns(BuildContext context) =>
    MediaQuery.sizeOf(context).width -
        ridgeGutters(context, max: RidgeSpace.maxWide).horizontal >=
    2 * MediaQuery.textScalerOf(context).scale(300) + RidgeSpace.xl;

/// Rows with a leading glyph that have not arrived yet.
class RowsSkeleton extends StatelessWidget implements RidgeStandIn {
  const RowsSkeleton({super.key, this.count = 3});

  final int count;

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: RidgeCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          for (var i = 0; i < count; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                children: [
                  const SkeletonBlock(
                    width: 52,
                    height: 52,
                    radius: RidgeRadius.tile,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FractionallySizedBox(
                          widthFactor: const [.8, .56, .68][i % 3],
                          child: const SkeletonBlock(height: 15),
                        ),
                        const SizedBox(height: 9),
                        FractionallySizedBox(
                          widthFactor: const [.4, .5, .36][i % 3],
                          child: const SkeletonBlock(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
