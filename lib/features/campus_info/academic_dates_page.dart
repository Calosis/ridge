import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus_info/academic_dates.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/live/live.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_skeleton.dart';
import '../practical/practical_topics.dart';
import 'date_leaf.dart';
import 'uct_files_page.dart';
import 'year_ribbon.dart';

enum _Show {
  all('All'),
  terms('Terms and vacations'),
  exams('Exams'),
  holidays('Public holidays');

  const _Show(this.label);

  final String label;

  bool includes(AcademicKind kind) => switch (this) {
    all => true,
    terms => const {
      AcademicKind.quarter,
      AcademicKind.vacation,
      AcademicKind.shortTerm,
      AcademicKind.registration,
      AcademicKind.lecturesEnd,
    }.contains(kind),
    exams => const {
      AcademicKind.consolidation,
      AcademicKind.exams,
      AcademicKind.supplementary,
      AcademicKind.results,
    }.contains(kind),
    holidays => kind == AcademicKind.holiday,
  };
}

/// Quarters, vacations, exams and public holidays, from today on.
class AcademicDatesPage extends StatefulWidget {
  const AcademicDatesPage({super.key, required this.store, this.day});

  final CampusStore store;

  /// Opens at what is on this campus date, such as a holiday in the timetable.
  final DateTime? day;

  @override
  State<AcademicDatesPage> createState() => _AcademicDatesPageState();
}

class _AcademicDatesPageState extends State<AcademicDatesPage> {
  final _wanted = GlobalKey();
  var _show = _Show.all;
  late bool _earlier;
  bool _placed = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _earlier =
        widget.day != null &&
        daysFrom(ClockScope.now(context), widget.day!) < 0;
  }

  /// Once, when the date that was asked for has been laid out.
  void _goToWanted() {
    if (_placed || widget.day == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _wanted.currentContext;
      if (_placed || target == null || !target.mounted) return;
      _placed = true;
      Scrollable.ensureVisible(target, alignment: .3);
    });
  }

  @override
  Widget build(BuildContext context) {
    final live = widget.store.live;
    final now = ClockScope.now(context);
    return LiveBuilder(
      feed: live.terms,
      builder: (context, terms) => LiveBuilder(
        feed: live.academicDays,
        builder: (context, days) {
          final year = live.academicYear;
          _goToWanted();
          return RidgePage(
            title: 'Academic dates',
            onRefresh: () =>
                refreshLive(context, [live.terms, live.academicDays]),
            pinned: year == null
                ? null
                : RidgeChipBar<_Show>(
                    value: _show,
                    values: {for (final show in _Show.values) show: show.label},
                    onChanged: (show) => setState(() => _show = show),
                  ),
            children: [
              if (year == null && (terms is LiveWaiting || days is LiveWaiting))
                const RidgeLoadingCards(count: 3),
              if (year != null) ...[
                AcademicYearCard(year: year, now: now),
                const SizedBox(height: RidgeSpace.m),
                ..._list(context, year, now),
              ],
              LiveMissingNote(live.terms, what: 'Term dates'),
              LiveMissingNote(
                live.academicDays,
                what: 'Exam dates and holidays',
              ),
              // Both are the Registrar's. One line speaks for them unless one
              // of the two is missing or old.
              if (!_fresh(terms, now) || !_fresh(days, now))
                LiveSourceLine(live.terms),
              LiveSourceLine(live.academicDays),
              const RidgeSection('Other dates'),
              RidgeGroup(
                children: [
                  RidgeRow(
                    icon: PhosphorIconsDuotone.notebook,
                    color: context.rc.erica,
                    title: 'Changing or dropping a course',
                    onTap: () =>
                        openPracticalGuide(context, widget.store, 'courses'),
                  ),
                  RidgeRow(
                    icon: PhosphorIconsDuotone.bookOpenText,
                    color: context.rc.atlantic,
                    title: 'UCT handbooks',
                    onTap: () => openHandbooks(context, widget.store),
                  ),
                  RidgeRow(
                    icon: PhosphorIconsDuotone.stethoscope,
                    color: context.rc.atlantic,
                    title: 'Health Sciences calendar',
                    external: linkLeaves(
                      OfficialPage.healthSciencesCalendar.uri,
                    ),
                    onTap: () => openLink(
                      context,
                      OfficialPage.healthSciencesCalendar.address,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  static bool _fresh(LiveState<Object> state, DateTime now) =>
      state is LiveCopy && state.problem == null && !state.saysItsAge(now);

  List<Widget> _list(BuildContext context, AcademicYear year, DateTime now) {
    final today = DateTime.utc(now.year, now.month, now.day);
    bool past(AcademicDate date) => date.last.isBefore(today);
    final chosen = year.dates.where((date) => _show.includes(date.kind));
    final shown = [
      for (final date in chosen)
        if (_earlier || !past(date)) date,
    ];
    final wanted = widget.day == null
        ? null
        : year.holidayOn(widget.day!) ?? year.seasonOn(widget.day!);

    final widgets = <Widget>[];
    var printed = today.year;
    for (final (:season, :dates) in _parts(shown)) {
      final first = (season ?? dates.first).first;
      if (first.year != printed) {
        widgets.add(RidgeSection('${first.year}', first: widgets.isEmpty));
      } else if (widgets.isNotEmpty) {
        widgets.add(const SizedBox(height: RidgeSpace.m));
      }
      printed = first.year;
      widgets.add(
        _YearPart(
          season: season,
          dates: dates,
          now: now,
          wanted: wanted,
          wantedKey: _wanted,
          partly: season != null && _isPartly(year, season, today),
        ),
      );
    }
    // One column rather than a lazy list: a few dozen lines, and the date that
    // was asked for has to exist to be scrolled to.
    return [
      if (chosen.any(past))
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: RidgeButton(
            label: _earlier ? 'Hide earlier dates' : 'Show earlier dates',
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: () => setState(() => _earlier = !_earlier),
          ),
        ),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widgets),
      if (chosen.every(past))
        const RidgeEmpty(
          compact: true,
          title: 'No dates ahead',
          message: 'UCT hasn’t given any later ones yet.',
        ),
      const SizedBox(height: RidgeSpace.s),
    ];
  }

  /// Whether a month of [quarter] that is still ahead is missing from UCT's
  /// day-by-day calendar. Without a word about it, a quarter would look as if
  /// it had no exams.
  static bool _isPartly(
    AcademicYear year,
    AcademicDate quarter,
    DateTime today,
  ) {
    if (quarter.kind != AcademicKind.quarter || !year.hasDays) return false;
    final from = quarter.first.isAfter(today) ? quarter.first : today;
    for (
      var month = DateTime.utc(from.year, from.month);
      !month.isAfter(quarter.last);
      month = DateTime.utc(month.year, month.month + 1)
    ) {
      if (!year.covers(month)) return true;
    }
    return false;
  }

  /// The quarters and vacations, each with the dates that begin in it. Dates
  /// outside all of them, or all dates of a filter without them, stand by the
  /// year.
  static List<({AcademicDate? season, List<AcademicDate> dates})> _parts(
    List<AcademicDate> shown,
  ) {
    bool isSeason(AcademicDate date) =>
        date.kind == AcademicKind.quarter || date.kind == AcademicKind.vacation;
    final seasons = shown.where(isSeason).toList();
    final parts = <({AcademicDate? season, List<AcademicDate> dates})>[
      for (final season in seasons) (season: season, dates: []),
    ];
    for (final date in shown.where((date) => !isSeason(date))) {
      final within = parts
          .where((part) => part.season?.includes(date.first) ?? false)
          .firstOrNull;
      final loose = parts
          .where(
            (part) =>
                part.season == null &&
                part.dates.first.first.year == date.first.year,
          )
          .firstOrNull;
      if (within ?? loose case final part?) {
        part.dates.add(date);
      } else {
        parts.add((season: null, dates: [date]));
      }
    }
    DateTime start(({AcademicDate? season, List<AcademicDate> dates}) part) =>
        (part.season ?? part.dates.first).first;
    return parts..sort((a, b) => start(a).compareTo(start(b)));
  }
}

/// The year at a glance: where today is in it, and what comes next.
class AcademicYearCard extends StatelessWidget {
  const AcademicYearCard({
    super.key,
    required this.year,
    required this.now,
    this.onTap,
  });

  final AcademicYear year;
  final DateTime now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final season = year.seasonOn(now);
    final next = year.after(now).firstOrNull;
    final shown = YearRibbon.yearAt(year, now);
    return RidgeCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            season == null
                ? '$shown'
                : '${season.name}, until ${dateName(season.last, now)}',
            style: context.type.heading,
          ),
          if (next != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(academicWords(next, now), style: context.type.meta),
            ),
          const SizedBox(height: RidgeSpace.l),
          // Late in the year the next one is shown, and has to say so.
          if (season != null && shown != now.year)
            Text('$shown', style: context.type.label),
          YearRibbon(year: year, calendarYear: shown, now: now),
          const SizedBox(height: RidgeSpace.s),
          const YearRibbonKey(),
        ],
      ),
    );
  }
}

/// A quarter or a vacation, and under its name the dates that begin in it.
class _YearPart extends StatelessWidget {
  const _YearPart({
    required this.season,
    required this.dates,
    required this.now,
    required this.wanted,
    required this.wantedKey,
    this.partly = false,
  });

  final AcademicDate? season;
  final List<AcademicDate> dates;
  final DateTime now;
  final AcademicDate? wanted;
  final Key wantedKey;

  /// Whether UCT may have more for it than Ridge could read.
  final bool partly;

  @override
  Widget build(BuildContext context) {
    final season = this.season;
    return RidgeCard(
      padding: EdgeInsets.only(
        top: season == null ? RidgeSpace.s : 0,
        bottom: dates.isEmpty ? 0 : RidgeSpace.s,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (season != null) _head(context, season),
          for (final date in dates)
            _DateLine(
              key: date == wanted ? wantedKey : null,
              date: date,
              now: now,
              wanted: date == wanted,
            ),
          if (partly)
            Padding(
              padding: EdgeInsets.fromLTRB(
                RidgeSpace.l,
                dates.isEmpty ? 0 : RidgeSpace.s,
                RidgeSpace.l,
                dates.isEmpty ? RidgeSpace.l : RidgeSpace.s,
              ),
              child: Text(
                'Some dates are missing here. For exams, check UCT’s own '
                'calendar.',
                style: context.type.meta,
              ),
            ),
        ],
      ),
    );
  }

  Widget _head(BuildContext context, AcademicDate season) {
    final c = context.rc;
    final current = season.includes(now);
    final over = !current && season.last.isBefore(now);
    final range = rangeWords(season.first, season.last, now);
    final length = _length(season.days);
    return Semantics(
      key: season == wanted ? wantedKey : null,
      container: true,
      header: true,
      label: [season.name, range, length, if (current) 'now'].join(', '),
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          RidgeSpace.l,
          RidgeSpace.l,
          RidgeSpace.l,
          dates.isEmpty ? RidgeSpace.l : RidgeSpace.s,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: RidgeSpace.s,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  season.name,
                  style: context.type.title.copyWith(
                    color: over ? c.ink2 : null,
                  ),
                ),
                if (current) const RidgeTag('Now', now: true),
              ],
            ),
            const SizedBox(height: 2),
            Text('$range · $length', style: context.type.meta),
          ],
        ),
      ),
    );
  }

  /// "9 days", or whole weeks once days are hard to picture.
  static String _length(int days) =>
      days < 21 ? '$days days' : '${(days / 7).round()} weeks';
}

/// One date on its leaf of the calendar.
class _DateLine extends StatelessWidget {
  const _DateLine({
    super.key,
    required this.date,
    required this.now,
    required this.wanted,
  });

  final AcademicDate date;
  final DateTime now;
  final bool wanted;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final current = date.includes(now);
    final over = !current && date.last.isBefore(now);
    final weekday = campusDays[date.first.weekday - 1];
    return Semantics(
      container: true,
      label: [
        date.name,
        if (date.isOneDay)
          dayName(date.first, now)
        else
          rangeWords(date.first, date.last, now),
        if (current) 'now',
      ].join(', '),
      excludeSemantics: true,
      child: Container(
        color: c.neutralFill.withValues(alpha: wanted ? c.neutralFill.a : 0),
        padding: const EdgeInsets.symmetric(
          horizontal: RidgeSpace.l,
          vertical: RidgeSpace.s,
        ),
        child: Row(
          children: [
            DateLeaf(
              date.first,
              isToday: current && date.isOneDay,
              isOver: over,
              lifted: wanted,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: RidgeSpace.s,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        date.name,
                        style: context.type.lead.copyWith(
                          color: over ? c.ink2 : null,
                        ),
                      ),
                      if (current) const RidgeTag('Now', now: true),
                    ],
                  ),
                  Text(
                    date.isOneDay
                        ? weekday
                        : '$weekday to ${dayName(date.last, now)}',
                    style: context.type.meta,
                  ),
                  // Whose results they are is only in UCT's own words.
                  if (date.kind == AcademicKind.results &&
                      date.published.isNotEmpty)
                    Text(date.published, style: context.type.meta),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
