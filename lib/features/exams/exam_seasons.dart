import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus_info/academic_dates.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/exams/exam_outlook.dart';
import '../../data/exams/exam_release.dart';
import '../../data/exams/exam_sync.dart';
import '../../data/freshness.dart';
import '../../data/live/live.dart';
import '../../data/portal/student_models.dart' show uctTime;
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart' show linkLeaves, openLink;
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';
import '../campus_info/academic_dates_page.dart';
import '../campus_info/year_ribbon.dart' show academicColor;
import '../schedule/schedule_agenda.dart' show dateOnly;
import 'exam_dates.dart';
import 'exam_reminder_switch.dart';
import 'exam_season_words.dart';

/// When the next exam timetables come out and when exams are written, for the
/// months in which there are no exams to show. Nobody needs to sign in for it.
class ExamSeasonsView extends StatefulWidget {
  const ExamSeasonsView({super.key, required this.sync, required this.store});

  final ExamSync sync;
  final CampusStore store;

  @override
  State<ExamSeasonsView> createState() => _ExamSeasonsViewState();
}

class _ExamSeasonsViewState extends State<ExamSeasonsView> {
  LiveData get live => widget.store.live;
  ExamSync get sync => widget.sync;
  bool opened = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (opened) return;
    opened = true;
    widget.store.examWatch.openSeasons(ClockScope.now(context));
  }

  /// "Updated 14:14" once UCT said that it has nothing for this student in
  /// [season].
  String? _nothingFor(ExamSeason season, DateTime now) {
    final checked = sync.portal.examsUpdated;
    return checked != null &&
            sync.none &&
            sync.period?.cycle == season.cycle &&
            sync.period?.year == season.year
        ? examCheckedAt(checked, now)
        : null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([live.examChanges, sync, sync.portal]),
    builder: (context, _) {
      final now = ClockScope.now(context);
      final outlook = live.examOutlook(now);
      // While exams are on, it is the one after that nobody has yet.
      final next =
          outlook.semesters.where((s) => !s.hasBegunBy(now)).firstOrNull ??
          outlook.semesters.firstOrNull;
      if (outlook.isEmpty) {
        final waiting = [
          live.academicDays.value,
          live.examNotice.value,
        ].any((state) => state is LiveWaiting);
        return waiting
            ? const RidgeLoadingCards()
            : const RidgeEmpty(
                title: 'No exams here yet',
                message: 'They show up here when UCT publishes them.',
              );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (outlook.extra case final extra?)
            Padding(
              padding: EdgeInsets.only(bottom: next == null ? 0 : RidgeSpace.l),
              child: _extra(context, extra, now),
            ),
          if (next != null)
            _SeasonCard(
              outlook: outlook,
              next: next,
              now: now,
              checked: _nothingFor(next, now),
              calendar: live.academicDays.value.valueOrNull != null,
              onSources: () => _showSources(context, outlook, now),
            ),
          ExamReminderSwitch(watch: widget.store.examWatch),
        ],
      );
    },
  );

  /// Most students have no part in these, so it is a question and a small row.
  Widget _extra(BuildContext context, ExamSeason extra, DateTime now) {
    final checked = _nothingFor(extra, now);
    return RidgeGroup(
      children: [
        RidgeRow(
          title: checked == null
              ? 'Supplementary or deferred exam?'
              : 'No supplementary or deferred exams',
          subtitle: checked != null
              ? 'UCT lists none for you, '
                    '${rangeWords(extra.first!, extra.last!, now)}.'
              : [
                  '${rangeWords(extra.first!, extra.last!, now)}.',
                  switch (extra.stage) {
                    ExamStage.provisional =>
                      'The provisional timetable is out.',
                    null => '',
                    _ => 'The timetable is out.',
                  },
                ].join(' ').trim(),
          icon: checked == null
              ? PhosphorIconsDuotone.arrowCounterClockwise
              : PhosphorIconsDuotone.checkCircle,
          onTap: () => ridgePush<void>(
            context,
            AcademicDatesPage(store: widget.store, day: extra.first),
          ),
        ),
      ],
    );
  }

  void _showSources(BuildContext page, ExamOutlook outlook, DateTime now) {
    final notice = live.examNotice.value;
    final estimate = outlook.semesters
        .where((season) => season.finalOn == null && !season.isOut)
        .map((season) => season.usually)
        .nonNulls
        .firstOrNull;
    final period = outlook.semesters
        .where((season) => season.first != null)
        .firstOrNull;
    showRidgeSheet<void>(
      page,
      title: 'Where this comes from',
      builder: (context) {
        void leave(VoidCallback next) {
          Navigator.of(context).pop();
          next();
        }

        return RidgeGroup(
          children: [
            RidgeRow(
              title: 'UCT’s exam site',
              subtitle: [
                'Announces the day.',
                if (notice case LiveCopy(:final checkedAt))
                  '${updatedWords(uctTime(checkedAt), now)}.',
              ].join(' '),
              icon: PhosphorIconsDuotone.megaphone,
              external: true,
              onTap: () =>
                  leave(() => openLink(page, OfficialPage.examSite.address)),
            ),
            if (estimate != null)
              RidgeRow(
                title: 'UCT’s exam rules',
                subtitle:
                    'Final timetable in ${weekWords(estimate)}. '
                    'It can come a little earlier or later.',
                subtitleLines: 3,
                icon: PhosphorIconsDuotone.scroll,
                external: linkLeaves(OfficialPage.examPolicy.uri),
                onTap: () => leave(
                  () => openLink(page, OfficialPage.examPolicy.address),
                ),
              ),
            if (period != null)
              RidgeRow(
                title: 'UCT’s academic calendar',
                subtitle:
                    'Exams ${rangeWords(period.first!, period.last ?? period.first!, now)}.',
                icon: PhosphorIconsDuotone.calendarBlank,
                onTap: () => leave(
                  () => ridgePush<void>(
                    page,
                    AcademicDatesPage(store: widget.store, day: period.first),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The answer first, and then both semesters on one thread, with the sun where
/// today is.
class _SeasonCard extends StatelessWidget {
  const _SeasonCard({
    required this.outlook,
    required this.next,
    required this.now,
    required this.checked,
    required this.calendar,
    required this.onSources,
  });

  final ExamOutlook outlook;

  /// The season that the headline is about.
  final ExamSeason next;
  final DateTime now;
  final String? checked;

  /// UCT's calendar has been read.
  final bool calendar;
  final VoidCallback onSources;

  @override
  Widget build(BuildContext context) {
    final state = releaseState(next, now, checked: checked);
    final stops = [for (final season in outlook.semesters) ..._stops(season)];
    // Today goes in front of the first thing that is not over.
    final ahead = stops.indexWhere((stop) => !stop.past);
    final today = ahead < 0 ? stops.length : ahead;
    return RidgeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(state.about, style: context.type.meta),
          Text(state.title, style: context.type.heading),
          if (state.detail case final detail?)
            Padding(
              padding: const EdgeInsets.only(top: RidgeSpace.xs),
              child: Text(detail, style: context.type.meta),
            ),
          if (outlook.quote.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: RidgeSpace.s),
              child: Text(
                'UCT says: “${outlook.quote}”',
                style: context.type.meta,
              ),
            ),
          const SizedBox(height: RidgeSpace.l),
          for (var i = 0; i <= stops.length; i++) ...[
            if (i == today)
              _Stop(
                mark: _Mark.today,
                title: 'Today',
                detail: dateName(now, now),
                last: i == stops.length,
              ),
            if (i < stops.length) ...[
              if (stops[i].heading case final heading?)
                _Season(heading, first: i == 0 && today > 0),
              _Stop(
                mark: stops[i].mark,
                title: stops[i].title,
                detail: stops[i].detail,
                last: i == stops.length - 1 && today <= i,
              ),
            ],
          ],
          const SizedBox(height: RidgeSpace.s),
          Align(
            alignment: Alignment.centerLeft,
            child: RidgeButton(
              label: 'Where this comes from',
              variant: RidgeButtonStyle.quiet,
              small: true,
              onPressed: onSources,
            ),
          ),
        ],
      ),
    );
  }

  List<_StopData> _stops(ExamSeason season) {
    final due = season.due;
    final first = season.first, last = season.last ?? season.first;
    final provisional = season.stage == ExamStage.provisional;
    final name = seasonName(season, now);
    final begun = season.hasBegunBy(now);
    return [
      if (provisional && !begun)
        (
          mark: _Mark.done,
          title: 'Provisional timetable',
          detail: 'Out now',
          past: true,
          heading: name,
        ),
      if (!begun)
        (
          mark: season.isOut ? _Mark.done : _Mark.awaited,
          title: provisional ? 'Final timetable' : 'Timetable',
          detail: season.isOut
              ? 'Out now'
              : releaseWords(season, now) ?? 'Not announced yet',
          past: season.isOut || due != null && due.last.isBefore(dateOnly(now)),
          heading: provisional ? null : name,
        ),
      (
        mark: _Mark.exams,
        title: 'Exams',
        // Nobody can say that before UCT's calendar has been read.
        detail: first == null
            ? (calendar ? 'Not out yet' : '')
            : [
                // The year stands above.
                rangeWords(first, last!, first),
                if (season.includes(now)) 'on now',
              ].join(', '),
        past: false,
        heading: begun ? name : null,
      ),
    ];
  }
}

enum _Mark { today, awaited, done, exams }

/// [heading] begins a semester.
typedef _StopData = ({
  _Mark mark,
  String title,
  String detail,
  bool past,
  String? heading,
});

class _Season extends StatelessWidget {
  const _Season(this.name, {required this.first});

  final String name;

  /// Nothing of the thread is above it.
  final bool first;

  @override
  Widget build(BuildContext context) => _OnThread(
    bare: first,
    child: Padding(
      padding: EdgeInsets.only(
        top: first ? 0 : RidgeSpace.s,
        bottom: RidgeSpace.m,
      ),
      child: Semantics(
        header: true,
        child: Text(name, style: context.type.meta),
      ),
    ),
  );
}

class _Stop extends StatelessWidget {
  const _Stop({
    required this.mark,
    required this.title,
    required this.detail,
    required this.last,
  });

  final _Mark mark;
  final String title;
  final String detail;
  final bool last;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: _OnThread(
      mark: mark,
      last: last,
      child: Padding(
        padding: EdgeInsets.only(bottom: last ? 0 : RidgeSpace.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: context.type.label),
            if (detail.isNotEmpty) Text(detail, style: context.type.meta),
          ],
        ),
      ),
    ),
  );
}

/// [child] beside the thread that runs through the whole year.
class _OnThread extends StatelessWidget {
  const _OnThread({
    required this.child,
    this.mark,
    this.last = false,
    this.bare = false,
  });

  final Widget child;
  final _Mark? mark;
  final bool last;

  /// Leaves the thread out.
  final bool bare;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final text = context.type.label;
    return CustomPaint(
      painter: bare
          ? null
          : _ThreadPainter(
              mark: mark,
              last: last,
              // The middle of the first line of text.
              line:
                  MediaQuery.textScalerOf(context).scale(text.fontSize ?? 14) *
                  (text.height ?? 1.3) /
                  2,
              thread: c.line,
              ink: c.ink3,
              sun: c.sun,
              exams: academicColor(context, AcademicKind.exams),
              ground: c.surface,
            ),
      child: Padding(padding: const EdgeInsets.only(left: 30), child: child),
    );
  }
}

class _ThreadPainter extends CustomPainter {
  const _ThreadPainter({
    required this.mark,
    required this.last,
    required this.line,
    required this.thread,
    required this.ink,
    required this.sun,
    required this.exams,
    required this.ground,
  });

  final _Mark? mark;
  final bool last;
  final double line;
  final Color thread, ink, sun, exams, ground;

  static const _x = 9.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      const Offset(_x, 0),
      Offset(_x, last ? line : size.height),
      Paint()
        ..color = thread
        ..strokeWidth = 2,
    );
    final at = Offset(_x, line);
    switch (mark) {
      case null:
        break;
      case _Mark.today:
        canvas
          ..drawCircle(at, 9, Paint()..color = sun.withValues(alpha: .28))
          ..drawCircle(at, 5.5, Paint()..color = sun);
      case _Mark.done:
        canvas.drawCircle(at, 5, Paint()..color = ink);
      case _Mark.awaited:
        canvas
          ..drawCircle(at, 5, Paint()..color = ground)
          ..drawCircle(
            at,
            5,
            Paint()
              ..color = ink
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
      case _Mark.exams:
        canvas.drawCircle(at, 6, Paint()..color = exams);
    }
  }

  @override
  bool shouldRepaint(_ThreadPainter old) =>
      old.mark != mark ||
      old.last != last ||
      old.line != line ||
      old.thread != thread ||
      old.sun != sun ||
      old.exams != exams;
}
