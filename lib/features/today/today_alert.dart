import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../core/course_names.dart';
import '../../data/portal/student_models.dart';
import '../../data/status/status_words.dart';
import '../../data/study/focus_session.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../notices/notice_look.dart';
import '../notices/open_notice.dart';
import '../notices/ridge_notice.dart';
import '../status/status_page.dart';
import '../study/study_entries.dart';
import 'tiles/tile_frame.dart';
import 'today_plan.dart';

/// One line above the day, for a notice that is new.
///
/// It leaves by itself: when it was opened, or after two days. The bell keeps
/// counting it. One that will not wait keeps the line.
class TodayAlert extends StatelessWidget {
  const TodayAlert({super.key, required this.store});

  final CampusStore store;

  /// The notice that has the line. Null when nothing is new enough for it.
  static RidgeNotice? leading(
    CampusStore store,
    DateTime now, {
    required bool alone,
  }) {
    final notice = store.notices.summary.lead;
    if (notice == null || notice.urgent) return notice;
    // Beside the day, the notices are in view already.
    final date = notice.date;
    return alone && date != null && campusDaysBetween(uctTime(date), now) < 2
        ? notice
        : null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store.notices,
    builder: (context, _) {
      final notice = leading(
        store,
        ClockScope.now(context),
        alone: context.window.compact,
      );
      return RidgeResize(
        curve: RidgeMotion.enter,
        clipBehavior: Clip.none,
        child: notice == null
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(bottom: TileFrame.between),
                child: _line(context, notice),
              ),
      );
    },
  );

  Widget _line(BuildContext context, RidgeNotice notice) {
    final look = NoticeLook.of(context, notice);
    return _Line(
      icon: look.icon,
      paint: look.paint,
      lead: notice.urgent ? 'Overdue' : 'New',
      text: notice.title,
      onTap: () => openNotice(context, store, notice),
    );
  }
}

/// Something a student uses is down, or will be within a day, and UCT has said
/// so. Only while it lasts.
class TodayStatus extends StatelessWidget {
  const TodayStatus({super.key, required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store.status,
    builder: (context, _) {
      final now = ClockScope.now(context);
      final alert = store.status.view.forHome;
      return RidgeResize(
        curve: RidgeMotion.enter,
        clipBehavior: Clip.none,
        child: alert == null
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(bottom: TileFrame.between),
                child: _line(context, alertLine(alert, now)),
              ),
      );
    },
  );

  Widget _line(BuildContext context, (String, String) words) {
    final c = context.rc;
    return _Line(
      icon: PhosphorIconsFill.warning,
      paint: RidgePaint(solid: c.amber, tone: c.amber, wash: c.washOf(c.amber)),
      lead: words.$1,
      text: words.$2,
      onTap: () => ridgePush<void>(context, StatusPage(store: store)),
    );
  }
}

/// The study timer, while it is running. Otherwise Today leaves it alone.
class TodayStudying extends StatelessWidget {
  const TodayStudying({super.key, required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store.study.focus,
    builder: (context, _) {
      // Counts down with the page, a minute at a time.
      ClockScope.now(context);
      final focus = store.study.focus;
      final session = focus.current;
      return RidgeResize(
        curve: RidgeMotion.enter,
        clipBehavior: Clip.none,
        child: session == null
            ? const SizedBox(width: double.infinity)
            : _line(context, session, focus.now),
      );
    },
  );

  Widget _line(BuildContext context, FocusSession session, DateTime now) {
    final paint = context.rc.coursePaint(session.course);
    final minutes = (session.left(now).inSeconds / 60).ceil();
    return Padding(
      padding: const EdgeInsets.only(bottom: TileFrame.between),
      child: _Line(
        icon: PhosphorIconsFill.timer,
        paint: paint,
        lead: session.restingAt(now) ? 'Break' : 'Studying',
        text: [
          if (session.title.isNotEmpty)
            session.title
          else if (session.course.isNotEmpty)
            CourseNames.instance.nameOf(session.course) ?? session.course,
          session.paused ? 'paused' : '$minutes min left',
        ].join(' · '),
        onTap: () => openFocusTimer(context, store),
      ),
    );
  }
}

/// One tinted line that opens something.
class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.paint,
    required this.lead,
    required this.text,
    required this.onTap,
  });

  final IconData icon;
  final RidgePaint paint;
  final String lead;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => RidgePress(
    onTap: onTap,
    depth: .985,
    label: '$lead: $text',
    child: DecoratedBox(
      decoration: ShapeDecoration(
        color: paint.wash,
        shape: ridgeShape(RidgeRadius.tile),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(RidgeSpace.l, 8, 14, 8),
          child: Row(
            children: [
              Icon(icon, size: 18, color: paint.tone),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$lead  ',
                        style: TextStyle(color: paint.tone),
                      ),
                      TextSpan(text: text),
                    ],
                  ),
                  // Large type would leave only a word or two on one line.
                  maxLines: MediaQuery.textScalerOf(context).scale(1) > 1.3
                      ? 2
                      : 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.label,
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                PhosphorIconsBold.caretRight,
                size: 12,
                color: context.rc.ink3,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
