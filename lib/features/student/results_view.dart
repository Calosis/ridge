import 'package:material_ui/material_ui.dart';

import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/results_summary.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import 'service_states.dart';

/// One year of official results, laid out like the printed record: courses on
/// the left, marks in a column on the right. With more room the year's summary
/// stands beside its marks.
Widget resultsContent(BuildContext context, List<CourseResult> results) {
  if (results.isEmpty) {
    return const RidgeEmpty(
      title: 'No results for this year yet',
      message: 'They show up here when UCT publishes them.',
    );
  }

  final released = results.where((r) => r.finalGrade.isNotEmpty).toList();
  final pending = results.where((r) => r.finalGrade.isEmpty).toList();
  final ordered = [...released, ...pending];
  final averaged = released.any((r) => numericGrade(r.finalGrade) != null);
  return RidgeColumns(
    flow: true,
    maxColumns: 2,
    children: [
      if (averaged)
        RidgeCard(
          padding: const EdgeInsets.all(20),
          child: ResultsSummary(results: ordered),
        ),
      if (released.isNotEmpty)
        RidgeGroup(
          inset: 36,
          children: [
            for (final result in released) _CourseMark(result: result),
          ],
        ),
      if (pending.isNotEmpty)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const RidgeSection('Not released yet', first: true),
            RidgeGroup(
              inset: 36,
              children: [
                for (final result in pending) _CourseMark(result: result),
              ],
            ),
          ],
        ),
      Text(
        'These marks can still change until they’re final. UCT decides your '
        'academic standing.',
        style: context.type.meta,
      ),
    ],
  );
}

class _CourseMark extends StatelessWidget {
  const _CourseMark({required this.result});

  final CourseResult result;

  @override
  Widget build(BuildContext context) {
    final mark = numericGrade(result.finalGrade);
    final title = result.title.isEmpty ? result.code : result.title;
    final band = mark == null ? null : resultBand(mark);
    final link = Uri.tryParse(result.link)?.scheme == 'https';
    final figure = Text(
      result.finalGrade,
      style: context.type.figure(mark == null ? 24 : 32, tabular: true),
    );
    final word = band == null ? null : Text(band, style: context.type.micro);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 18, link ? 4 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            container: true,
            label: [
              title,
              if (result.title.isNotEmpty) result.code,
              result.finalGrade.isEmpty
                  ? 'Not released yet'
                  : 'Final grade: ${result.finalGrade}',
              ?band,
              if (result.midtermGrade.isNotEmpty)
                'Midterm grade: ${result.midtermGrade}',
              if (result.details.isNotEmpty) result.details,
            ].join(', '),
            excludeSemantics: true,
            child: LayoutBuilder(
              builder: (context, box) {
                // Large text on a narrow screen: the mark goes under the
                // course, before its title has to break inside a word.
                final under =
                    box.maxWidth / MediaQuery.textScalerOf(context).scale(1) <
                    190;
                return Row(
                  children: [
                    // The same pigment as this course's arc above.
                    RidgeCourseMark(result.code),
                    const SizedBox(width: RidgeSpace.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: context.type.lead),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (result.title.isNotEmpty) result.code,
                              if (result.midtermGrade.isNotEmpty)
                                'Midterm ${result.midtermGrade}',
                              if (result.details.isNotEmpty) result.details,
                            ].join(' · '),
                            style: context.type.code,
                          ),
                          if (under && result.finalGrade.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: RidgeSpace.s),
                              child: Wrap(
                                spacing: RidgeSpace.m,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [figure, ?word],
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (!under && result.finalGrade.isNotEmpty) ...[
                      const SizedBox(width: RidgeSpace.l),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        spacing: 3,
                        children: [figure, ?word],
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
          if (link)
            Padding(
              padding: const EdgeInsets.only(left: 20),
              child: RidgeButton(
                label: 'More about this result',
                variant: RidgeButtonStyle.quiet,
                small: true,
                onPressed: () => openLink(context, result.link),
              ),
            ),
        ],
      ),
    );
  }
}

/// The shape of a year of results.
class ResultsSkeleton extends StatelessWidget {
  const ResultsSkeleton({super.key});

  @override
  Widget build(BuildContext context) => RidgeColumns(
    flow: true,
    maxColumns: 2,
    children: [
      RidgeCard(
        padding: const EdgeInsets.all(20),
        child: RidgeSkeleton(
          child: Row(
            children: [
              Container(
                width: 126,
                height: 126,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: context.rc.sunk, width: 12),
                ),
              ),
              const SizedBox(width: RidgeSpace.xl),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonLine(.8, height: 26),
                    SizedBox(height: 14),
                    SkeletonLine(1),
                    SizedBox(height: 8),
                    SkeletonLine(.6),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      RidgeCard(
        padding: const EdgeInsets.all(20),
        child: RidgeSkeleton(
          child: Column(
            spacing: 28,
            children: [
              for (final width in const [.8, .55, .7, .62])
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SkeletonLine(width, height: 15),
                          const SizedBox(height: 8),
                          const SkeletonLine(.35),
                        ],
                      ),
                    ),
                    const SizedBox(width: 40),
                    const SkeletonBlock(width: 40, height: 28),
                  ],
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// The years beside the chosen one, on tablets.
class YearList extends StatelessWidget {
  const YearList({
    super.key,
    required this.years,
    required this.value,
    required this.onChanged,
  });

  /// Code to name, latest first. Empty while they load.
  final Map<String, String> years;
  final String? value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => years.isEmpty
      ? const RidgeCard(
          child: RidgeSkeleton(
            child: Column(
              spacing: 34,
              children: [
                SkeletonLine(.5, height: 16),
                SkeletonLine(.5, height: 16),
                SkeletonLine(.5, height: 16),
              ],
            ),
          ),
        )
      : RidgeGroup(
          inset: 16,
          children: [
            for (final MapEntry(key: code, value: name) in years.entries)
              RidgeRow(
                title: name,
                selected: code == value,
                trailing: const SizedBox.shrink(),
                onTap: () => onChanged(code),
              ),
          ],
        );
}
