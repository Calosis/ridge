import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../api/amathuba/learning_api.dart';
import '../../../data/amathuba/amathuba_overview.dart';
import '../../../data/portal/student_models.dart' show uctTime;
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_skeleton.dart';
import '../learning_blank.dart';
import '../learning_course_components.dart' show RowsSkeleton;
import '../update_row.dart' show distinctUpdates;
import '../updates_seen.dart';
import 'news_lead.dart';
import 'news_line.dart';
import 'news_plan.dart';

/// "What's new" on the Amathuba tab: the one thing that leads, and under it a
/// few more on one sheet.
class OverviewNews extends StatefulWidget {
  const OverviewNews({
    super.key,
    required this.controller,
    required this.onOpen,
    required this.onAll,
    required this.gradeOf,
    this.note,
    this.first = false,
  });

  final AmathubaOverviewController controller;
  final ValueChanged<AmathubaUpdate> onOpen;
  final VoidCallback onAll;
  final AmathubaGrade? Function(AmathubaUpdate update) gradeOf;

  /// What has to be said when the news didn't load.
  final Widget? note;

  /// At the top of its column.
  final bool first;

  @override
  State<OverviewNews> createState() => _OverviewNewsState();
}

class _OverviewNewsState extends State<OverviewNews> {
  /// What stands here while one of them opens. It is read by then, but nothing
  /// moves up under the finger before its page covers this one.
  NewsPlan? _held;
  Timer? _covered;

  List<AmathubaUpdate>? _read;
  Set<String> _known = const {};

  /// The one that came while this page was open.
  String? _arrived;

  @override
  void dispose() {
    _covered?.cancel();
    super.dispose();
  }

  void _open(NewsPlan plan, AmathubaUpdate update) {
    _held = plan;
    _covered?.cancel();
    _covered = Timer(RidgeMotion.emphasized * 1.5, () {
      if (mounted) setState(() => _held = null);
    });
    widget.onOpen(update);
  }

  /// Remembers what was here before, to know a letter that has just come.
  void _look(List<AmathubaUpdate>? updates, NewsPlan plan) {
    if (identical(updates, _read)) return;
    final lead = plan.lead?.id;
    _arrived = _read != null && plan.leadIsNew && !_known.contains(lead)
        ? lead
        : null;
    _read = updates;
    _known = {for (final update in updates ?? const []) update.id};
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: UpdatesSeen.instance,
    builder: (context, _) {
      final section = widget.controller.updates;
      final now = uctTime(widget.controller.now());
      final gradeOf = widget.gradeOf;
      final current = NewsPlan.of(
        distinctUpdates(section.value ?? const []),
        UpdatesSeen.instance.isNew,
      );
      _look(section.value, current);
      final plan = _held ?? current;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RidgeSection(
            plan.lead == null || plan.leadIsNew ? 'What’s new' : 'Latest news',
            first: widget.first,
            action: plan.lead == null ? null : 'All updates',
            onAction: widget.onAll,
          ),
          ?widget.note,
          RidgeArrival(
            stamp: section.value == null
                ? null
                : [
                    for (final update in plan.shown)
                      '${update.id} ${gradeOf(update)?.value}',
                    plan.leadIsNew,
                    plan.alsoNew.length,
                    plan.moreNew,
                  ].join(' '),
            child: switch (plan.lead) {
              final lead? => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  NewsLead(
                    key: ValueKey(lead.id),
                    update: lead,
                    now: now,
                    isNew: plan.leadIsNew,
                    grade: gradeOf(lead),
                    arrives: lead.id == _arrived,
                    onOpen: () => _open(plan, lead),
                  ),
                  if (plan.shown.length > 1) ...[
                    const SizedBox(height: RidgeSpace.l),
                    _More(
                      plan: plan,
                      now: now,
                      gradeOf: gradeOf,
                      onOpen: (update) => _open(plan, update),
                      onAll: widget.onAll,
                    ),
                  ],
                ],
              ),
              null when section.value != null => const LearningBlank(
                title: 'No news yet',
                message: 'Announcements and new marks show up here.',
                place: LearningPlace.news,
              ),
              null when section.loading => const _Waiting(),
              null => const SizedBox(width: double.infinity),
            },
          ),
        ],
      );
    },
  );
}

/// What comes after the one that leads, in the words "Also new" and "Earlier".
class _More extends StatelessWidget {
  const _More({
    required this.plan,
    required this.now,
    required this.gradeOf,
    required this.onOpen,
    required this.onAll,
  });

  final NewsPlan plan;
  final DateTime now;
  final AmathubaGrade? Function(AmathubaUpdate update) gradeOf;
  final ValueChanged<AmathubaUpdate> onOpen;
  final VoidCallback onAll;

  @override
  Widget build(BuildContext context) {
    Widget name(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: context.type.label.copyWith(color: context.rc.ink2),
        ),
      ),
    );
    Widget line(AmathubaUpdate update, {required bool isNew}) => NewsLine(
      key: ValueKey(update.id),
      update: update,
      now: now,
      isNew: isNew,
      grade: gradeOf(update),
      // The envelope above says it for all of them.
      showCourse: !plan.oneCourse,
      onOpen: () => onOpen(update),
    );
    return RidgeCard(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (plan.alsoNew.isNotEmpty) name('Also new'),
          for (final update in plan.alsoNew) line(update, isNew: true),
          if (plan.earlier.isNotEmpty) name('Earlier'),
          for (final update in plan.earlier) line(update, isNew: false),
          if (plan.moreNew > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: RidgeButton(
                  label: 'See ${plan.moreNew} more',
                  variant: RidgeButtonStyle.quiet,
                  small: true,
                  onPressed: onAll,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// As high as a lead with two lines, and the lines after it.
class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RidgeSkeleton(
        child: SkeletonBlock(height: 200, radius: RidgeRadius.card),
      ),
      SizedBox(height: RidgeSpace.l),
      RowsSkeleton(),
    ],
  );
}
