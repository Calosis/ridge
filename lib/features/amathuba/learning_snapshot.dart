import 'package:material_ui/material_ui.dart';

import '../../api/amathuba/learning_api.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

/// Presentation only: missing feeds remain unknown, never an invented zero.
class LearningSnapshot extends StatelessWidget {
  const LearningSnapshot({
    super.key,
    required this.courses,
    required this.dueSoon,
    required this.overdue,
    required this.undated,
    required this.onCourses,
    required this.onWork,
    this.nextTitle,
    this.nextWhen,
    this.error,
  });

  final int? courses;
  final int? dueSoon;
  final int? overdue;
  final int undated;
  final String? nextTitle;
  final String? nextWhen;
  final String? error;
  final VoidCallback onCourses;
  final ValueChanged<AmathubaWorkFilter> onWork;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Column(
      key: const ValueKey('learning-week'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Learning snapshot',
                style: RidgeType.display(24, color: c.ink),
              ),
            ),
            IconButton(
              tooltip: 'View all upcoming work',
              onPressed: () => onWork(AmathubaWorkFilter.toDo),
              icon: Icon(Icons.arrow_forward_rounded, size: 20, color: c.ink2),
            ),
          ],
        ),
        const SizedBox(height: 10),
        RidgeCard(
          key: const ValueKey('learning-snapshot-panel'),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, box) {
                  final stacked =
                      box.maxWidth < 280 &&
                      MediaQuery.textScalerOf(context).scale(12) > 14;
                  final stats = [
                    (
                      label: 'Courses',
                      count: courses,
                      range: '',
                      action: onCourses,
                      attention: false,
                    ),
                    (
                      label: 'Due soon',
                      count: dueSoon,
                      range: 'Next 7 days',
                      action: () => onWork(AmathubaWorkFilter.dueSoon),
                      attention: false,
                    ),
                    (
                      label: 'Overdue',
                      count: overdue,
                      range: 'Past 14 days',
                      action: () => onWork(AmathubaWorkFilter.overdue),
                      attention: (overdue ?? 0) > 0,
                    ),
                  ];
                  if (stacked) {
                    return Column(
                      children: [
                        for (var i = 0; i < stats.length; i++) ...[
                          _metric(
                            context,
                            stats[i].label,
                            stats[i].count,
                            stats[i].range,
                            stats[i].action,
                            attention: stats[i].attention,
                            horizontal: true,
                          ),
                          if (i < stats.length - 1)
                            Divider(color: c.line, height: 20),
                        ],
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < stats.length; i++) ...[
                        Expanded(
                          child: _metric(
                            context,
                            stats[i].label,
                            stats[i].count,
                            stats[i].range,
                            stats[i].action,
                            attention: stats[i].attention,
                          ),
                        ),
                        if (i < stats.length - 1)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Container(
                              width: 1,
                              height: 44,
                              color: c.line.withValues(alpha: .7),
                            ),
                          ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),
              Divider(height: 1, color: c.line.withValues(alpha: .7)),
              const SizedBox(height: 18),
              if (nextTitle != null)
                RidgePress(
                  onTap: () => onWork(AmathubaWorkFilter.toDo),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.event_outlined, size: 19, color: c.ink2),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Next deadline',
                              style: TextStyle(fontSize: 11, color: c.ink2),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              nextTitle!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                height: 1.3,
                                fontWeight: FontWeight.w600,
                                color: c.ink,
                              ),
                            ),
                            if (nextWhen != null) ...[
                              const SizedBox(height: 5),
                              Text(
                                nextWhen!,
                                style: TextStyle(fontSize: 12, color: c.ink2),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      dueSoon == null
                          ? Icons.cloud_off_outlined
                          : Icons.event_available_outlined,
                      size: 19,
                      color: c.ink2,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        dueSoon == null
                            ? 'Your deadlines haven’t loaded yet.'
                            : 'No dated activities due in the next 7 days.',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: c.ink2,
                        ),
                      ),
                    ),
                  ],
                ),
              if (undated > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: _undated(context),
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: TextStyle(fontSize: 12, height: 1.4, color: c.ink2),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _undated(BuildContext context) {
    final c = context.rc;
    final label = Text(
      '$undated ${undated == 1 ? 'activity' : 'activities'} without a due date',
      style: TextStyle(fontSize: 12, height: 1.4, color: c.ink2),
    );
    final link = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'View work',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: c.primary,
          ),
        ),
        const SizedBox(width: 4),
        Icon(Icons.chevron_right_rounded, size: 16, color: c.primary),
      ],
    );
    return RidgePress(
      onTap: () => onWork(AmathubaWorkFilter.toDo),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth < 280 &&
                MediaQuery.textScalerOf(context).scale(12) > 14) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [label, const SizedBox(height: 10), link],
              );
            }
            return Row(
              children: [
                Expanded(child: label),
                const SizedBox(width: 8),
                link,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _metric(
    BuildContext context,
    String label,
    int? count,
    String range,
    VoidCallback action, {
    bool attention = false,
    bool horizontal = false,
  }) {
    final c = context.rc;
    final number = Text(
      count?.toString() ?? '—',
      style: TextStyle(
        fontSize: 30,
        height: 1.1,
        letterSpacing: -1,
        fontWeight: FontWeight.w500,
        color: c.ink,
      ),
    );
    final caption = Text(
      label,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: c.ink),
    );
    final period = range.isEmpty
        ? const SizedBox(height: 14)
        : Text(
            range,
            style: TextStyle(fontSize: 10.5, height: 1.4, color: c.ink2),
          );
    return Semantics(
      button: true,
      onTap: action,
      label: '$label: ${count ?? 'not loaded'}',
      excludeSemantics: true,
      child: RidgePress(
        onTap: action,
        child: horizontal
            ? Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        caption,
                        if (range.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          period,
                        ],
                      ],
                    ),
                  ),
                  if (attention) ...[
                    Icon(Icons.circle, size: 6, color: c.disa),
                    const SizedBox(width: 10),
                  ],
                  number,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(fit: BoxFit.scaleDown, child: number),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (attention) ...[
                        Icon(Icons.circle, size: 5, color: c.disa),
                        const SizedBox(width: 4),
                      ],
                      Flexible(child: caption),
                    ],
                  ),
                  const SizedBox(height: 4),
                  period,
                ],
              ),
      ),
    );
  }
}
