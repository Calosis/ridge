import 'package:material_ui/material_ui.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/amathuba/learning_api.dart';
import '../../data/amathuba/assignment_deadline.dart';
import '../../data/freshness.dart';
import '../../data/portal/student_models.dart' show uctTime;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import 'assignments/work_lead.dart';
import 'assignments/work_picture.dart' show WorkSheet;
import 'course_labels.dart';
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
    this.checking = false,
    this.remembered = false,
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

  /// It has been [loading] for so long that it is worth a word.
  final bool checking;

  /// [work] is from the last time Ridge ran. It is what was due then, without
  /// what is past its time by now, so it never says that nothing is due.
  final bool remembered;
  final String? error;

  /// When [work] was read, once that is worth knowing.
  final DateTime? oldSince;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final work = remembered
        ? this.work?.where((item) => item.due?.isAfter(now) ?? false).toList()
        : this.work;
    if (work == null || remembered && work.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const RidgeSection('Due next', first: true),
          _Line(
            checking ? const _Quiet('Still looking for your deadlines') : null,
          ),
          RidgeArrival(
            stamp: error == null && loading ? null : 'unknown',
            child: error != null
                ? RidgeNote(
                    error!,
                    title: 'Your deadlines haven’t loaded yet',
                    action: onRetry == null ? null : 'Try again',
                    onAction: onRetry,
                  )
                : loading
                ? const _DueSkeleton()
                : const RidgeNote('Your deadlines haven’t loaded yet.'),
          ),
        ],
      );
    }

    final late = filterAmathubaWork(work, AmathubaWorkFilter.overdue, now)
      ..sort((a, b) => b.due!.compareTo(a.due!));
    final due = filterAmathubaWork(work, AmathubaWorkFilter.dueSoon, now)
      ..sort((a, b) => a.due!.compareTo(b.due!));
    final undated = work.where((w) => !w.completed && w.due == null).length;
    // The first deadline after those seven days, so that "nothing" has an end.
    final next =
        (work
                .where(
                  (w) =>
                      !w.completed &&
                      w.due != null &&
                      w.due!.isAfter(now.add(const Duration(days: 7))),
                )
                .toList()
              ..sort((a, b) => a.due!.compareTo(b.due!)))
            .firstOrNull;
    // Only what Amathuba said today can be nothing.
    final nothing =
        late.isEmpty &&
        due.isEmpty &&
        !remembered &&
        !(checking && oldSince != null && isOld(oldSince!, now, GoodFor.today));
    final lead = nothing ? null : due.firstOrNull ?? next;
    final after = due.skip(1).take(late.isEmpty ? 3 : 2).toList();
    final more = due.length - 1 - after.length;
    final campusNow = uctTime(now);
    final c = context.rc;
    final rows = [
      if (nothing && next != null) _row(next, campusNow),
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
      for (final item in after) _row(item, campusNow),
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
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeSection(
          'Due next',
          first: true,
          action: 'All work',
          onAction: () => onWork(AmathubaWorkFilter.toDo),
        ),
        _Line(switch (oldSince) {
          null => null,
          final readAt when checking => _Quiet(
            '${updatedWords(uctTime(readAt), campusNow)}. '
            'Still checking for changes.',
          ),
          final readAt => RidgeUpdated(
            readAt,
            goodFor: GoodFor.today,
            loading: loading,
            onRetry: onRetry,
          ),
        }),
        RidgeArrival(
          stamp: [
            nothing,
            lead?.id,
            next?.id,
            late.length,
            for (final item in after) item.id,
            more,
            undated,
          ].join(' '),
          child: nothing
              ? WorkClear(title: 'Nothing due in the next 7 days', doors: rows)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: RidgeSpace.m,
                  children: [
                    if (lead != null) _lead(lead, campusNow),
                    if (rows.isNotEmpty)
                      RidgeGroup(inset: workRowInset, children: rows),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _lead(AmathubaActivity item, DateTime campusNow) {
    final course = courseOf?.call(item);
    final label = courseLabel(item.course);
    return WorkLead(
      key: ValueKey(item.id),
      course: WorkRow.seedOf(item, course),
      sheet: WorkSheet.open,
      until: item.due!,
      now: campusNow,
      title: item.title,
      when: 'Due ${inSentence(plainDeadline(item.due!, campusNow))}',
      place:
          (course == null
                  ? [label.code, label.title]
                  : [learningCourseCode(course), learningCourseTitle(course)])
              .where((part) => part.isNotEmpty)
              .join(' · '),
      onTap: () => onOpen(item),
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

/// The one line under the heading. The list moves to make room for it.
class _Line extends StatelessWidget {
  const _Line(this.child);

  final Widget? child;

  @override
  Widget build(BuildContext context) => RidgeResize(
    alignment: Alignment.topLeft,
    child: child == null
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.m),
            child: Align(alignment: Alignment.centerLeft, child: child),
          ),
  );
}

class _Quiet extends StatelessWidget {
  const _Quiet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: context.type.micro.copyWith(color: context.rc.ink3));
}

/// The card of the first deadline. No more than that, so that the courses are
/// within reach when Amathuba takes long.
class _DueSkeleton extends StatelessWidget {
  const _DueSkeleton();

  @override
  Widget build(BuildContext context) => const RidgeSkeleton(
    child: SkeletonBlock(
      width: double.infinity,
      height: 292,
      radius: RidgeRadius.card,
    ),
  );
}
