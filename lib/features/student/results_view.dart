import 'package:material_ui/material_ui.dart';

import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/landscape/subjects/subject_piece.dart';
import '../../ui/results_summary.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import 'results_range.dart';
import 'service_states.dart';

/// One year of official results: its marks as a mountain range, and under it
/// the printed record, a course on the left and its mark on the right. With
/// more room the range stands beside the marks.
Widget resultsContent(BuildContext context, List<CourseResult> results) =>
    results.isEmpty
    ? const RidgeEmpty(
        title: 'No results for this year yet',
        message: 'They show up here when UCT publishes them.',
      )
    : _Year(results);

class _Year extends StatefulWidget {
  const _Year(this.results);

  final List<CourseResult> results;

  @override
  State<_Year> createState() => _YearState();
}

class _YearState extends State<_Year> {
  final _range = GlobalKey();

  /// The course whose peak stands in front.
  String? _chosen;

  @override
  void didUpdateWidget(_Year old) {
    super.didUpdateWidget(old);
    if (!widget.results.any((result) => result.code == _chosen)) _chosen = null;
  }

  /// From a row: its peak comes forward, and into view if it isn't.
  void _show(CourseResult result) {
    final next = result.code == _chosen ? null : result.code;
    setState(() => _chosen = next);
    final range = _range.currentContext;
    if (next == null || range == null) return;
    Scrollable.ensureVisible(
      range,
      duration: context.reduceMotion ? Duration.zero : RidgeMotion.emphasized,
      curve: RidgeMotion.enter,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    );
  }

  @override
  Widget build(BuildContext context) {
    final released = widget.results.where((r) => r.finalGrade.isNotEmpty);
    final pending = widget.results.where((r) => r.finalGrade.isEmpty);
    final ordered = [...released, ...pending];
    final shows = ResultsRange.shows(ordered);
    Widget rows(Iterable<CourseResult> results) => RidgeGroup(
      inset: RidgeSpace.l,
      children: [
        for (final result in results)
          _CourseMark(
            result: result,
            chosen: result.code == _chosen,
            onTap: shows ? () => _show(result) : null,
          ),
      ],
    );
    return RidgeColumns(
      flow: true,
      maxColumns: 2,
      children: [
        if (shows)
          ResultsRange(
            key: _range,
            results: ordered,
            chosen: _chosen,
            onChosen: (code) => setState(() => _chosen = code),
          ),
        if (released.isNotEmpty) rows(released),
        if (pending.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const RidgeSection('Not released yet', first: true),
              rows(pending),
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
}

class _CourseMark extends StatelessWidget {
  const _CourseMark({required this.result, required this.chosen, this.onTap});

  final CourseResult result;

  /// Its peak stands in front of the range.
  final bool chosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final mark = numericGrade(result.finalGrade);
    final title = result.title.isEmpty ? result.code : result.title;
    final band = mark == null ? null : resultBand(mark);
    final link = Uri.tryParse(result.link)?.scheme == 'https';
    // In the pigment of its peak while that stands in front.
    final figure = AnimatedDefaultTextStyle(
      duration: context.motion(RidgeMotion.quick),
      style: context.type
          .figure(mark == null ? 24 : 34, tabular: true)
          .copyWith(color: chosen ? context.rc.course(result.code) : null),
      child: Text(result.finalGrade),
    );
    final word = band == null ? null : Text(band, style: context.type.micro);
    final course = Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 18, link ? 4 : 14),
      child: LayoutBuilder(
        builder: (context, box) {
          // Titles must not break inside a word. So a narrow row gets a smaller
          // picture first, and then the mark goes under the course.
          final room = box.maxWidth / MediaQuery.textScalerOf(context).scale(1);
          final narrow = room < 300;
          final under = room < 260;
          return Row(
            children: [
              if (SubjectPiece.fits(context)) ...[
                SubjectPiece(result.code, size: narrow && !under ? 48 : 60),
                SizedBox(width: narrow ? RidgeSpace.m : RidgeSpace.l),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.type.lead),
                    const SizedBox(height: 3),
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
                SizedBox(width: narrow ? RidgeSpace.m : RidgeSpace.l),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 2,
                  children: [figure, ?word],
                ),
              ],
            ],
          );
        },
      ),
    );
    final label = [
      title,
      if (result.title.isNotEmpty) result.code,
      result.finalGrade.isEmpty
          ? 'Not released yet'
          : 'Final grade: ${result.finalGrade}',
      ?band,
      if (result.midtermGrade.isNotEmpty)
        'Midterm grade: ${result.midtermGrade}',
      if (result.details.isNotEmpty) result.details,
    ].join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          container: true,
          selected: onTap == null ? null : chosen,
          child: onTap == null
              ? Semantics(label: label, excludeSemantics: true, child: course)
              : RidgePress(label: label, onTap: onTap, depth: 1, child: course),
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
    );
  }
}

/// The shape of a year of results.
class ResultsSkeleton extends StatelessWidget implements RidgeStandIn {
  const ResultsSkeleton({super.key});

  @override
  Widget build(BuildContext context) => RidgeColumns(
    flow: true,
    maxColumns: 2,
    children: [
      const ResultsRangeSkeleton(),
      RidgeCard(
        padding: const EdgeInsets.all(20),
        child: RidgeSkeleton(
          child: Column(
            spacing: 28,
            children: [
              for (final width in const [.8, .55, .7, .62])
                Row(
                  children: [
                    const SkeletonBlock(
                      width: 60,
                      height: 60,
                      radius: RidgeRadius.tile,
                    ),
                    const SizedBox(width: RidgeSpace.l),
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
