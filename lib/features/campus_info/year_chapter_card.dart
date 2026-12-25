import 'package:material_ui/material_ui.dart';

import '../../core/campus_clock.dart' show campusDays;
import '../../data/campus_info/academic_dates.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/campus_info/year_chapters.dart';
import '../../data/campus_info/year_way.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/landscape/year/year_banner.dart';
import '../../ui/ridge_components.dart';
import 'academic_pictures.dart';
import 'date_leaf.dart';
import 'poster_piece.dart';

/// "9 days", or whole weeks once days are hard to picture.
String lengthWords(int days) =>
    days < 21 ? '$days days' : '${(days / 7).round()} weeks';

/// "8 February to 19 March · 6 weeks". The year stands over the chapter.
String _span(AcademicDate season) =>
    '${rangeWords(season.first, season.last, season.last)}\u00a0· '
    '${lengthWords(season.days)}';

String _spoken(AcademicDate season, DateTime now) => [
  season.name,
  rangeWords(season.first, season.last, now),
  lengthWords(season.days),
  if (season.includes(now)) 'now',
].join(', ');

/// A quarter or a vacation: its season as a picture with its name in the sky,
/// and under it the dates that begin in it.
class YearChapterCard extends StatelessWidget {
  const YearChapterCard({
    super.key,
    required this.chapter,
    required this.now,
    this.wanted,
    this.wantedKey,
  });

  final YearChapter chapter;
  final DateTime now;

  /// The date that the page was opened for, and the key to find it by.
  final AcademicDate? wanted;
  final Key? wantedKey;

  @override
  Widget build(BuildContext context) {
    final season = chapter.season;
    final rows = chapter.dates.isNotEmpty || chapter.partly;
    return RidgeCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (season != null)
            _Banner(
              key: season == wanted ? wantedKey : null,
              season: season,
              place: placeOf(season),
              now: now,
            ),
          if (rows) ...[
            const SizedBox(height: RidgeSpace.s),
            for (final date in chapter.dates)
              YearDateRow(
                key: date == wanted ? wantedKey : null,
                date: date,
                now: now,
                wanted: date == wanted,
              ),
            if (chapter.partly)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: RidgeSpace.l,
                  vertical: RidgeSpace.s,
                ),
                child: Text(
                  'Some dates are missing here. For exams, check UCT’s own '
                  'calendar.',
                  style: context.type.meta,
                ),
              ),
            const SizedBox(height: RidgeSpace.s),
          ],
        ],
      ),
    );
  }
}

/// Where the year is now, for a page that has more to say: its picture, and how
/// long it is until the next big date.
class YearNowCard extends StatelessWidget {
  const YearNowCard({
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
    final way = YearWay.of(year, now);
    final days = way?.days(now);
    return RidgeCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (season != null)
            _Banner(season: season, place: placeNow(year, now), now: now),
          Padding(
            padding: const EdgeInsets.all(RidgeSpace.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  way == null
                      ? 'No dates ahead'
                      : '$days ${days == 1 ? 'day' : 'days'} '
                            '${wayWords(way.until)}',
                  style: context.type.lead,
                ),
                if (way != null)
                  Text(dayName(way.until.first, now), style: context.type.meta),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    super.key,
    required this.season,
    required this.place,
    required this.now,
  });

  final AcademicDate season;
  final YearPlace place;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final current = season.includes(now);
    final over = !current && season.last.isBefore(now);
    // Larger words, or a second line of them, would lie over what is painted.
    // They stand under it.
    final large =
        MediaQuery.textScalerOf(context).scale(1) > 1.05 ||
        MediaQuery.sizeOf(context).width < 320;
    final ink = YearBannerPainter.ink(place, dark: context.isNight);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: RidgeSpace.s,
          runSpacing: RidgeSpace.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              season.name,
              style: context.type.heading.copyWith(color: large ? c.ink : ink),
            ),
            if (current) const RidgeTag('Now', now: true),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          _span(season),
          style: context.type.meta.copyWith(
            color: large ? c.ink2 : ink,
            fontWeight: large ? null : FontWeight.w500,
          ),
        ),
      ],
    );
    return Semantics(
      container: true,
      header: true,
      label: _spoken(season, now),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: YearBannerPainter.height,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: YearBannerPainter(
                  place,
                  dark: context.isNight,
                  veil: over ? c.surface.withValues(alpha: .45) : null,
                ),
                child: large
                    ? null
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: words,
                      ),
              ),
            ),
          ),
          if (large)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: words,
            ),
        ],
      ),
    );
  }
}

/// One date: the day, what it is, and a piece of the poster it has on Home.
class YearDateRow extends StatelessWidget {
  const YearDateRow({
    super.key,
    required this.date,
    required this.now,
    this.wanted = false,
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
    final poster = posterOf(date);
    return Semantics(
      container: true,
      label: [
        date.name,
        if (date.isOneDay)
          dayName(date.first, now)
        else
          rangeWords(date.first, date.last, now),
        if (current) date.isOneDay ? 'today' : 'now',
      ].join(', '),
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: RidgeSpace.xs),
        padding: const EdgeInsets.symmetric(
          horizontal: RidgeSpace.m,
          vertical: 7,
        ),
        decoration: ShapeDecoration(
          color: c.neutralFill.withValues(alpha: wanted ? c.neutralFill.a : 0),
          shape: ridgeShape(RidgeRadius.control),
        ),
        child: Row(
          children: [
            DateLeaf(
              date.first,
              isToday: current && date.isOneDay,
              isOver: over,
              plain: true,
            ),
            const SizedBox(width: RidgeSpace.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: RidgeSpace.s,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        date.name,
                        style: context.type.lead.copyWith(
                          color: over ? c.ink2 : null,
                        ),
                      ),
                      // A single day has its place in the sun already.
                      if (current && !date.isOneDay)
                        const RidgeTag('Now', now: true),
                    ],
                  ),
                  Text(
                    date.isOneDay
                        ? weekday
                        : '${weekday.substring(0, 3)} to '
                              '${campusDays[date.last.weekday - 1].substring(0, 3)} '
                              '${dateName(date.last, date.last)}',
                    style: context.type.meta,
                  ),
                  // Whose results they are is only in UCT's own words.
                  if (date.kind == AcademicKind.results &&
                      date.published.isNotEmpty)
                    Text(date.published, style: context.type.meta),
                ],
              ),
            ),
            if (poster != null && PosterPiece.fits(context))
              PosterPiece(poster, isOver: over),
          ],
        ),
      ),
    );
  }
}

/// The part of the year that is on now. Its picture is the header of the page,
/// so its name stands right under it.
class CurrentChapterTitle extends StatelessWidget {
  const CurrentChapterTitle({
    super.key,
    required this.season,
    required this.now,
    this.action,
  });

  final AcademicDate season;
  final DateTime now;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    // Beside large words there is no room for a button.
    final under = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Padding(
      padding: const EdgeInsets.only(bottom: RidgeSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  container: true,
                  header: true,
                  label: _spoken(season, now),
                  excludeSemantics: true,
                  child: Wrap(
                    spacing: RidgeSpace.s,
                    runSpacing: RidgeSpace.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(season.name, style: context.type.heading),
                      const RidgeTag('Now', now: true),
                    ],
                  ),
                ),
              ),
              if (!under) ?action,
            ],
          ),
          ExcludeSemantics(
            child: Text(_span(season), style: context.type.meta),
          ),
          if (under && action != null)
            Align(alignment: AlignmentDirectional.centerStart, child: action),
        ],
      ),
    );
  }
}
