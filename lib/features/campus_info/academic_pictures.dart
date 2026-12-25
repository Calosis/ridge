import '../../data/campus_info/academic_dates.dart';
import '../../ui/landscape/posters/poster_painter.dart';
import '../../ui/landscape/year/year_ground.dart';

/// Where [season] is painted: on campus in a quarter and outside in a vacation,
/// in the season that most of it is in.
YearPlace placeOf(AcademicDate season) => (
  season: CapeSeason.on(season.first.add(Duration(days: season.days ~/ 2))),
  away: season.kind == AcademicKind.vacation,
);

/// Where the year is at [now], in the season of this day.
YearPlace placeNow(AcademicYear? year, DateTime now) => (
  season: CapeSeason.on(now),
  away:
      year?.on(now).any((date) => date.kind == AcademicKind.vacation) ?? false,
);

/// What the poster of a public holiday shows. Days of remembrance have the
/// protea, as has every name that isn't known here. Good Friday, and a day off
/// for a holiday that fell on a Sunday, only have the land.
PosterKind holidayPoster(String name) {
  for (final MapEntry(key: words, value: kind) in _holidays.entries) {
    if (words.hasMatch(name)) return kind;
  }
  return PosterKind.holiday;
}

final _holidays = {
  RegExp('christmas|goodwill', caseSensitive: false): PosterKind.festive,
  RegExp('new year', caseSensitive: false): PosterKind.newYear,
  RegExp('freedom', caseSensitive: false): PosterKind.flag,
  RegExp('worker', caseSensitive: false): PosterKind.tools,
  RegExp('family', caseSensitive: false): PosterKind.picnic,
  RegExp('heritage', caseSensitive: false): PosterKind.braai,
  RegExp('good friday', caseSensitive: false): PosterKind.plain,
  _unnamed: PosterKind.plain,
};
final _unnamed = RegExp(r'^public holiday$', caseSensitive: false);

/// The poster of which [date] shows a piece. Null for what is a chapter with a
/// picture of its own.
Poster? posterOf(AcademicDate date) {
  final (kind, variant) = switch (date.kind) {
    AcademicKind.holiday => (
      holidayPoster(date.name),
      _unnamed.hasMatch(date.name) ? 1 : 0,
    ),
    AcademicKind.exams || AcademicKind.supplementary => (PosterKind.exam, 0),
    AcademicKind.registration ||
    AcademicKind.graduation => (PosterKind.term, 0),
    AcademicKind.lecturesEnd => (PosterKind.talk, 0),
    // Read on a screen, studied on paper, taught round a table.
    AcademicKind.results => (PosterKind.course, 0),
    AcademicKind.consolidation => (PosterKind.course, 1),
    AcademicKind.shortTerm => (PosterKind.course, 2),
    AcademicKind.quarter || AcademicKind.vacation => (null, 0),
  };
  return kind == null ? null : Poster(kind, at: date.first, variant: variant);
}
