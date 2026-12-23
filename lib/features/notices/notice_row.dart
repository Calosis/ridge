import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/portal/student_models.dart' show hhmm;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'notice_look.dart';
import 'ridge_notice.dart';

/// One notice in a list: who sent it, when, and what it says. An unread one
/// is set in strong type and shows the start of its text.
class NoticeRow extends StatelessWidget {
  const NoticeRow(
    this.notice, {
    super.key,
    required this.onTap,
    this.when,
    this.onRead,
    this.selected = false,
  });

  /// Where the hairline of a group of these starts.
  static const inset = 74.0;

  final RidgeNotice notice;
  final VoidCallback onTap;

  /// Replaces the time where no heading names the day.
  final String? when;

  /// Shows a button that puts an unread notice aside without opening it.
  final VoidCallback? onRead;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final look = NoticeLook.of(context, notice);
    final unread = notice.unread;
    final large = MediaQuery.textScalerOf(context).scale(10) > 14;
    final time =
        when ??
        switch (notice.date) {
          // Overdue work says when it was due in its own words.
          final date? when notice.kind != NoticeKind.overdue => hhmm(date),
          _ => null,
        };
    final onRead = this.onRead;

    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                // The stamp shows an announcement. A mark has to be a word: its
                // title is only the name of the test.
                [
                  if (notice.from.isNotEmpty) notice.from,
                  if (notice.kind == NoticeKind.mark) ?look.word,
                ].join(' · '),
                semanticsLabel: [notice.from, ?look.word].join(', '),
                maxLines: large ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: context.type.micro.copyWith(
                  color: unread ? look.paint.tone : c.ink3,
                ),
              ),
            ),
            if (time != null && !large) ...[
              const SizedBox(width: RidgeSpace.s),
              Text(time, style: context.type.micro),
            ],
          ],
        ),
        const SizedBox(height: 2),
        Padding(
          padding: EdgeInsets.only(right: onRead == null ? 0 : 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                notice.title,
                maxLines: large ? 6 : 3,
                overflow: TextOverflow.ellipsis,
                style: unread
                    ? context.type.lead
                    : context.type.body.copyWith(color: c.ink2),
              ),
              if (notice.excerpt.isNotEmpty &&
                  (unread || notice.kind != NoticeKind.official))
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    notice.excerpt,
                    maxLines: large
                        ? 5
                        : notice.kind == NoticeKind.overdue
                        ? 3
                        : 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.meta,
                  ),
                ),
              if (time != null && large) Text(time, style: context.type.micro),
            ],
          ),
        ),
      ],
    );

    return Stack(
      children: [
        MergeSemantics(
          child: Semantics(
            selected: selected ? true : null,
            label: unread ? 'Unread' : null,
            child: RidgePress(
              depth: .985,
              onTap: onTap,
              child: AnimatedContainer(
                duration: context.reduceMotion
                    ? Duration.zero
                    : RidgeMotion.quick,
                decoration: ShapeDecoration(
                  color: c.neutralFill.withValues(
                    alpha: selected ? c.neutralFill.a : 0,
                  ),
                  shape: ridgeShape(RidgeRadius.control),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: RidgeSpace.l,
                  vertical: 14,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NoticeStamp(look, unread: unread),
                    const SizedBox(width: 14),
                    Expanded(child: words),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Under the time, so that all times stand in one column.
        if (onRead != null)
          Positioned(
            right: 5,
            top: 30,
            child: Tooltip(
              message: 'Mark as read',
              excludeFromSemantics: true,
              child: RidgePress(
                label: 'Mark as read: ${notice.title}',
                onTap: onRead,
                child: SizedBox.square(
                  dimension: 44,
                  child: Icon(
                    PhosphorIconsRegular.check,
                    size: 20,
                    color: c.ink2,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
