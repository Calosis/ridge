import 'academic_dates.dart';

/// A quarter or a vacation with the dates that begin in it.
class YearChapter {
  const YearChapter({this.season, required this.dates, this.partly = false});

  /// Null for dates outside all quarters and vacations, or when only some
  /// kinds of dates are shown. Those stand together by their year.
  final AcademicDate? season;
  final List<AcademicDate> dates;

  /// Whether UCT may have more for it than Ridge could read. Without a word
  /// about it, a quarter would look as if it had no exams.
  final bool partly;

  DateTime get first => (season ?? dates.first).first;

  /// The dates of [year] that [includes] lets through, chapter by chapter. What
  /// is over at [now] only with [earlier].
  static List<YearChapter> of(
    AcademicYear year,
    DateTime now, {
    bool Function(AcademicKind kind)? includes,
    bool earlier = false,
  }) {
    final today = DateTime.utc(now.year, now.month, now.day);
    final shown = [
      for (final date in year.dates)
        if ((includes?.call(date.kind) ?? true) &&
            (earlier || !date.last.isBefore(today)))
          date,
    ];
    final chapters = [
      for (final season in shown.where(_isSeason))
        YearChapter(
          season: season,
          dates: [],
          partly: _isPartly(year, season, today),
        ),
    ];
    for (final date in shown.where((date) => !_isSeason(date))) {
      final within = chapters
          .where((chapter) => chapter.season?.includes(date.first) ?? false)
          .firstOrNull;
      final loose = chapters
          .where(
            (chapter) =>
                chapter.season == null && chapter.first.year == date.first.year,
          )
          .firstOrNull;
      if (within ?? loose case final chapter?) {
        chapter.dates.add(date);
      } else {
        chapters.add(YearChapter(dates: [date]));
      }
    }
    return chapters..sort((a, b) => a.first.compareTo(b.first));
  }

  /// Whether a quarter or a vacation from [now] on may have more dates than
  /// Ridge could read, so that "no exams" would be a guess.
  static bool hasGaps(AcademicYear year, DateTime now) {
    final today = DateTime.utc(now.year, now.month, now.day);
    return year.dates.any(
      (date) => _isSeason(date) && _isPartly(year, date, today),
    );
  }

  static bool _isSeason(AcademicDate date) =>
      date.kind == AcademicKind.quarter || date.kind == AcademicKind.vacation;

  /// Whether a month of [season] that is still ahead is missing from UCT's
  /// day-by-day calendar.
  static bool _isPartly(
    AcademicYear year,
    AcademicDate season,
    DateTime today,
  ) {
    if (!year.hasDays || season.last.isBefore(today)) return false;
    final from = season.first.isAfter(today) ? season.first : today;
    for (
      var month = DateTime.utc(from.year, from.month);
      !month.isAfter(season.last);
      month = DateTime.utc(month.year, month.month + 1)
    ) {
      if (!year.covers(month)) return true;
    }
    return false;
  }
}
