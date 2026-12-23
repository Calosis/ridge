import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/amathuba/learning_api.dart';
import '../../data/freshness.dart';
import '../../data/portal/student_models.dart' show uctTime;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import 'work_row.dart';

/// What the student owes next, most urgent first.
///
/// Presentation only. Deadlines that have not loaded stay unknown and never
/// read as "nothing due", and an older list says that it is older.
class LearningSnapshot extends StatelessWidget {
  const LearningSnapshot({
    super.key,
    required this.work,
    required this.now,
    required this.onOpen,
    required this.onWork,
    this.courseOf,
    this.loading = false,
    this.error,
    this.oldSince,
    this.onRetry,
  });

  /// Null while nothing has loaded.
  final List<AmathubaActivity>? work;

  /// The moment to count from.
  final DateTime now;
  final ValueChanged<AmathubaActivity> onOpen;
  final ValueChanged<AmathubaWorkFilter> onWork;
  final AmathubaCourse? Function(AmathubaActivity)? courseOf;
  final bool loading;
  final String? error;

  /// When [work] was read, once that is so long ago that it could mislead.
  final DateTime? oldSince;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final work = this.work;
    if (work == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const RidgeSection('Due next', first: true),
          if (error == null)
            loading
                ? const _DueSkeleton()
                : const RidgeNote('Your deadlines haven’t loaded yet.')
          else
            RidgeNote(
              error!,
              title: 'Your deadlines haven’t loaded yet',
              action: onRetry == null ? null : 'Try again',
              onAction: onRetry,
            ),
        ],
      );
    }

    final late = filterAmathubaWork(work, AmathubaWorkFilter.overdue, now)
      ..sort((a, b) => b.due!.compareTo(a.due!));
    final due = filterAmathubaWork(work, AmathubaWorkFilter.dueSoon, now)
      ..sort((a, b) => a.due!.compareTo(b.due!));
    final undated = work.where((w) => !w.completed && w.due == null).length;
    final shown = due.take(late.isEmpty ? 4 : 3).toList();
    final more = due.length - shown.length;
    final nothing = late.isEmpty && due.isEmpty;
    // The first deadline after those seven days, so that "nothing" has an end.
    final next =
        work
            .where(
              (w) =>
                  !w.completed &&
                  w.due != null &&
                  w.due!.isAfter(now.add(const Duration(days: 7))),
            )
            .toList()
          ..sort((a, b) => a.due!.compareTo(b.due!));
    final campusNow = uctTime(now);
    final c = context.rc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeSection(
          'Due next',
          first: true,
          action: 'All work',
          onAction: () => onWork(AmathubaWorkFilter.toDo),
        ),
        if (oldSince case final readAt?)
          Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.m),
            child: RidgeUpdated(
              readAt,
              goodFor: GoodFor.today,
              loading: loading,
              onRetry: onRetry,
            ),
          ),
        RidgeGroup(
          inset: workRowInset,
          children: [
            if (nothing)
              RidgeRow(
                leading: SizedBox(
                  width: 52,
                  child: Center(
                    child: RidgeGlyph(
                      PhosphorIconsDuotone.checkCircle,
                      color: c.fynbos,
                      size: 44,
                    ),
                  ),
                ),
                title: 'Nothing due in the next 7 days',
              ),
            if (nothing && next.isNotEmpty) _row(next.first, campusNow),
            if (late.length == 1)
              _row(late.single, campusNow)
            else if (late.isNotEmpty)
              RidgeRow(
                leading: DueFigure(
                  value: '${late.length}',
                  unit: 'overdue',
                  color: c.washOf(c.signal),
                  ink: c.signal,
                ),
                title: '${late.length} overdue',
                subtitle: late.map((item) => item.title).join(', '),
                subtitleLines: 1,
                onTap: () => onWork(AmathubaWorkFilter.overdue),
              ),
            for (final item in shown) _row(item, campusNow),
            if (more > 0)
              RidgeRow(
                title: '$more more in the next 7 days',
                onTap: () => onWork(AmathubaWorkFilter.dueSoon),
              ),
            if (undated > 0)
              RidgeRow(
                title:
                    '$undated ${undated == 1 ? 'activity' : 'activities'} without a due date',
                onTap: () => onWork(AmathubaWorkFilter.toDo),
              ),
          ],
        ),
      ],
    );
  }

  Widget _row(AmathubaActivity item, DateTime campusNow) => WorkRow(
    key: ValueKey(item.id),
    item: item,
    now: campusNow,
    course: courseOf?.call(item),
    onTap: () => onOpen(item),
  );
}

class _DueSkeleton extends StatelessWidget {
  const _DueSkeleton();

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: RidgeCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          for (final width in [.72, .5, .62])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                children: [
                  const SkeletonBlock(
                    width: 52,
                    height: 52,
                    radius: RidgeRadius.control,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FractionallySizedBox(
                          widthFactor: width,
                          child: const SkeletonBlock(height: 15),
                        ),
                        const SizedBox(height: 9),
                        const FractionallySizedBox(
                          widthFactor: .42,
                          child: SkeletonBlock(),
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
