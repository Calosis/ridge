import 'academic_dates.dart';
import 'campus_words.dart';

/// The days between here and the next big date of the academic year.
class YearWay {
  const YearWay({required this.until, this.first, this.stops = const []});

  static YearWay? of(AcademicYear year, DateTime now) {
    final season = year.seasonOn(now);
    final after = year.after(now).toList();
    const big = {
      AcademicKind.quarter,
      AcademicKind.vacation,
      AcademicKind.registration,
      AcademicKind.exams,
      AcademicKind.supplementary,
    };
    final until = season?.kind == AcademicKind.vacation
        // What a vacation is counted towards, whatever else is in between.
        ? after
                  .where((date) => date.kind == AcademicKind.quarter)
                  .firstOrNull ??
              after.firstOrNull
        : after.where((date) => big.contains(date.kind)).firstOrNull ??
              after.firstOrNull;
    if (until == null) return null;

    final stops = <AcademicDate>[];
    for (final date in after) {
      if (!date.first.isBefore(until.first)) break;
      if (date.kind != AcademicKind.holiday) stops.add(date);
    }
    return YearWay(until: until, first: season?.first, stops: stops);
  }

  /// The first day of the quarter during a vacation, otherwise the next part
  /// of the year.
  final AcademicDate until;

  /// When the part of the year that leads there began.
  final DateTime? first;

  /// What is on the way, such as registration. Public holidays have their own
  /// place on the page.
  final List<AcademicDate> stops;

  int days(DateTime now) => daysFrom(now, until.first);

  /// How much of the way is behind [time], from 0 to 1. Null when nobody knows
  /// where it began.
  double? gone(DateTime time) => switch (first) {
    null => null,
    final first => switch (until.first.difference(first).inMinutes) {
      <= 0 => 1,
      final way => (time.difference(first).inMinutes / way).clamp(0, 1),
    },
  };
}

/// "until lectures start": what [date] means to somebody who is waiting.
String wayWords(AcademicDate date) => switch (date.kind) {
  AcademicKind.quarter => 'until lectures start',
  AcademicKind.vacation => 'until the vacation',
  AcademicKind.registration => 'until registration',
  AcademicKind.lecturesEnd => 'until lectures end',
  AcademicKind.consolidation => 'until the study days',
  AcademicKind.exams => 'until exams start',
  AcademicKind.supplementary => 'until supplementary exams',
  AcademicKind.results => 'until results',
  AcademicKind.graduation => 'until graduation',
  AcademicKind.shortTerm || AcademicKind.holiday => 'until ${date.name}',
};
