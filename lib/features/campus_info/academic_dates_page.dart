import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus_info/academic_dates.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/campus_info/year_chapters.dart';
import '../../data/campus_info/year_way.dart';
import '../../data/live/live.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_refresh.dart';
import '../../ui/ridge_skeleton.dart';
import '../practical/practical_topics.dart';
import 'academic_pictures.dart';
import 'pinned_chips.dart';
import 'uct_files_page.dart';
import 'year_chapter_card.dart';
import 'year_header.dart';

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

/// The academic year from today on: where it is now and how long until the next
/// big date, then its quarters and vacations one after the other.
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
  final _top = GlobalKey();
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

  /// Another choice is read from its first date on.
  void _choose(_Show show) {
    setState(() => _show = show);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final top = _top.currentContext;
      if (top == null || !top.mounted) return;
      Scrollable.ensureVisible(
        top,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    });
  }

  /// Once, when the date that was asked for has been laid out.
  void _goToWanted() {
    if (_placed || widget.day == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _wanted.currentContext;
      if (_placed || target == null || !target.mounted) return;
      _placed = true;
      Scrollable.ensureVisible(target, alignment: .4);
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
          // Without the other page a quarter would look as if nothing was on.
          final waiting = terms is LiveWaiting || days is LiveWaiting;
          _goToWanted();
          return Scaffold(
            body: RidgeRefresh(
              onRefresh: () =>
                  refreshLive(context, [live.terms, live.academicDays]),
              child: CustomScrollView(
                key: const PageStorageKey('ridge-page-academic-dates'),
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                slivers: [
                  _header(year, now),
                  if (year != null && !waiting)
                    PinnedChips<_Show>(
                      value: _show,
                      values: {
                        for (final show in _Show.values) show: show.label,
                      },
                      onChanged: _choose,
                    ),
                  SliverPadding(
                    padding: ridgeGutters(
                      context,
                    ).copyWith(top: year == null || waiting ? RidgeSpace.l : 0),
                    sliver: SliverList.list(
                      children: [
                        // Before the dates, which look complete without it.
                        ..._missing(context, terms, days),
                        if (year != null && !waiting) _list(context, year, now),
                        ...ridgeCascade([
                          if (waiting) const RidgeLoadingCards(count: 3),
                          // Both are the Registrar's. One line speaks for them
                          // unless one of the two is missing or old.
                          if (!_fresh(terms, now) || !_fresh(days, now))
                            LiveSourceLine(live.terms),
                          LiveSourceLine(live.academicDays),
                          const RidgeSection('Other dates'),
                          _others(context),
                        ]),
                      ],
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height:
                          RidgeSpace.xl + MediaQuery.paddingOf(context).bottom,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _header(AcademicYear? year, DateTime now) {
    final way = year == null ? null : YearWay.of(year, now);
    final days = way?.days(now);
    return YearHeader(
      name: 'Academic dates',
      place: placeNow(year, now),
      exams:
          year?.on(now).any((date) => date.kind == AcademicKind.exams) ?? false,
      count: days == null ? '' : '$days',
      unit: days == 1 ? 'day' : 'days',
      words: way == null
          ? year?.seasonOn(now)?.name ?? '${now.year}'
          : wayWords(way.until),
      detail: dayName(way?.until.first ?? now, now),
    );
  }

  /// What couldn't be loaded, said once if it is both for the same reason.
  List<Widget> _missing(
    BuildContext context,
    LiveState<Object> terms,
    LiveState<Object> days,
  ) {
    final live = widget.store.live;
    if (terms is LiveMissing &&
        days is LiveMissing &&
        terms.problem == days.problem) {
      return [
        LiveMissingNote(
          live.academicDays,
          what: 'The academic dates',
          onRetry: () => refreshLive(context, [live.terms, live.academicDays]),
        ),
      ];
    }
    return [
      LiveMissingNote(live.terms, what: 'Term dates'),
      LiveMissingNote(live.academicDays, what: 'Exam dates and holidays'),
    ];
  }

  Widget _others(BuildContext context) => RidgeGroup(
    children: [
      RidgeRow(
        icon: PhosphorIconsDuotone.notebook,
        color: context.rc.erica,
        title: 'Changing or dropping a course',
        titleLines: 4,
        onTap: () => openPracticalGuide(context, widget.store, 'courses'),
      ),
      RidgeRow(
        icon: PhosphorIconsDuotone.bookOpenText,
        color: context.rc.atlantic,
        title: 'UCT handbooks',
        titleLines: 4,
        onTap: () => openHandbooks(context, widget.store),
      ),
      RidgeRow(
        icon: PhosphorIconsDuotone.stethoscope,
        color: context.rc.atlantic,
        title: 'Health Sciences calendar',
        titleLines: 4,
        external: linkLeaves(OfficialPage.healthSciencesCalendar.uri),
        onTap: () =>
            openLink(context, OfficialPage.healthSciencesCalendar.address),
      ),
    ],
  );

  static bool _fresh(LiveState<Object> state, DateTime now) =>
      state is LiveCopy && state.problem == null && !state.saysItsAge(now);

  /// One column rather than a lazy list: a few dozen lines, and the date that
  /// was asked for has to exist to be scrolled to.
  Widget _list(BuildContext context, AcademicYear year, DateTime now) {
    final chapters = YearChapter.of(
      year,
      now,
      includes: _show.includes,
      earlier: _earlier,
    );
    final wanted = widget.day == null
        ? null
        : year.holidayOn(widget.day!) ?? year.seasonOn(widget.day!);
    final today = DateTime.utc(now.year, now.month, now.day);
    bool past(AcademicDate date) => date.last.isBefore(today);
    final chosen = year.dates.where((date) => _show.includes(date.kind));
    final toggle = chosen.any(past)
        ? RidgeButton(
            label: _earlier ? 'Hide earlier dates' : 'Earlier dates',
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: () => setState(() => _earlier = !_earlier),
          )
        : null;

    final widgets = <Widget>[];
    int? printed;
    for (final chapter in chapters) {
      final season = chapter.season;
      final opens = widgets.isEmpty;
      if (opens && season != null && season.includes(now)) {
        widgets.add(
          CurrentChapterTitle(season: season, now: now, action: toggle),
        );
        if (chapter.dates.isNotEmpty || chapter.partly) {
          widgets.add(
            YearChapterCard(
              chapter: YearChapter(
                dates: chapter.dates,
                partly: chapter.partly,
              ),
              now: now,
              wanted: wanted,
              wantedKey: _wanted,
            ),
          );
        }
      } else {
        if (chapter.first.year != printed) {
          widgets.add(
            RidgeSection(
              '${chapter.first.year}',
              first: opens,
              trailing: opens ? toggle : null,
            ),
          );
        } else {
          widgets.add(const SizedBox(height: RidgeSpace.m));
        }
        widgets.add(
          YearChapterCard(
            chapter: chapter,
            now: now,
            wanted: wanted,
            wantedKey: _wanted,
          ),
        );
      }
      printed = chapter.first.year;
    }
    // Exams and holidays stand by their year here, not in a quarter that says
    // so itself.
    final gaps =
        (_show == _Show.exams || _show == _Show.holidays) &&
        YearChapter.hasGaps(year, now);
    if (chapters.isEmpty) {
      if (toggle != null) {
        widgets.add(
          Align(alignment: AlignmentDirectional.centerStart, child: toggle),
        );
      }
      final live = widget.store.live;
      final whole =
          live.terms.value is LiveCopy && live.academicDays.value is LiveCopy;
      if (whole && !gaps) {
        widgets.add(
          const RidgeEmpty(
            compact: true,
            title: 'No dates ahead',
            message: 'UCT hasn’t given any later ones yet.',
          ),
        );
      }
    }
    if (gaps) {
      widgets
        ..add(const SizedBox(height: RidgeSpace.m))
        ..add(
          YearChapterCard(
            chapter: const YearChapter(dates: [], partly: true),
            now: now,
          ),
        );
    }
    return Column(
      key: _top,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, child) in widgets.indexed)
          RidgeEntrance(order: i, replay: (_show, _earlier), child: child),
        const SizedBox(height: RidgeSpace.s),
      ],
    );
  }
}
