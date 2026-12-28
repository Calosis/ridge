import 'package:flutter/foundation.dart';

import '../campus_info/academic_dates.dart';
import '../campus_info/campus_sources.dart';
import '../live/live.dart';
import 'exam_release.dart';

/// One of UCT's exam seasons: when the timetable comes out and when exams are
/// written, each as far as UCT has said so.
@immutable
class ExamSeason {
  const ExamSeason({
    required this.cycle,
    required this.year,
    this.first,
    this.last,
    this.stage,
    this.finalOn,
    this.usually,
  });

  final ExamCycle cycle;
  final int year;

  /// The first and the last day of exams.
  final DateTime? first;
  final DateTime? last;

  /// What is out, by UCT's own notice.
  final ExamStage? stage;

  /// The day UCT announced for the final timetable.
  final DateTime? finalOn;

  /// The week UCT's exam rules name for the final timetable. An estimate that
  /// counts only as long as UCT has announced no day.
  final MonthWeek? usually;

  /// The first and the last day on which the final timetable is due: the one
  /// that UCT announced, or else the week that its rules name.
  ({DateTime first, DateTime last})? get due => switch ((finalOn, usually)) {
    (final day?, _) => (first: day, last: day),
    (_, final week?) => (first: week.firstIn(year), last: week.lastIn(year)),
    _ => null,
  };

  /// Stays the same for one season, to remember what was said about it.
  String get key => cycle == ExamCycle.supplementary
      ? '${cycle.name}-$year-${first?.month}'
      : '${cycle.name}-$year';

  /// Whether the timetable that counts is out.
  bool get isOut =>
      stage == ExamStage.finalVersion || stage == ExamStage.published;

  /// Whether any page has said anything about it.
  bool get isKnown =>
      first != null || usually != null || stage != null || finalOn != null;

  /// Whether exams have begun by [day].
  bool hasBegunBy(DateTime day) =>
      first != null && !_dateOf(day).isBefore(first!);

  bool includes(DateTime day) {
    final date = _dateOf(day);
    return first != null &&
        !date.isBefore(first!) &&
        !date.isAfter(last ?? first!);
  }

  /// Whether Ridge should look for the student's own timetable more often on
  /// [day]: from shortly before it is due until the exams are over.
  bool expectedOn(DateTime day) {
    final date = _dateOf(day), from = watchFrom(day);
    return from != null && !date.isBefore(from) && !date.isAfter(end);
  }

  /// The first day on which that is worth it. Null when nobody has said when
  /// the timetable comes out, and [today] when it is out already.
  DateTime? watchFrom(DateTime today) {
    if (stage != null) return _dateOf(today);

    // UCT has been a week earlier than its rules.
    return due?.first.subtract(Duration(days: finalOn != null ? 2 : 10));
  }

  /// When this season is behind everybody. Without a published period, the end
  /// of the month that UCT's exam rules name it after.
  DateTime get end =>
      last ??
      first ??
      switch (cycle) {
        ExamCycle.midYear => DateTime.utc(year, 6, 30),
        ExamCycle.yearEnd => DateTime.utc(year, 11, 30),
        // Never made without a period.
        ExamCycle.supplementary => DateTime.utc(year, 12, 31),
      };
}

/// The exam seasons ahead, from UCT's academic calendar, the notice on its exam
/// site and its exam rules together.
@immutable
class ExamOutlook {
  const ExamOutlook({this.semesters = const [], this.extra, this.quote = ''});

  /// [today] is a campus date. Everything else may still be on its way.
  factory ExamOutlook.on(
    DateTime today, {
    AcademicYear? calendar,
    ExamNotice? notice,
    ExamWeeks? weeks,
  }) {
    final date = _dateOf(today);

    ExamSeason semester(ExamCycle cycle, int year) {
      final said = notice?.cycle == cycle && notice?.year == year
          ? notice
          : null;
      final published = calendar?.dates
          .where(
            (entry) =>
                entry.kind == AcademicKind.exams &&
                entry.first.year == year &&
                semesterOf(entry.first) == cycle,
          )
          .firstOrNull;
      return ExamSeason(
        cycle: cycle,
        year: year,
        // The Exams Office decides, and says it last.
        first: said?.first ?? published?.first,
        last: said?.last ?? published?.last,
        stage: said?.stage,
        finalOn: said?.finalOn,
        usually: weeks?.finals[cycle],
      );
    }

    return ExamOutlook(
      semesters: [
        for (final year in [date.year, date.year + 1])
          for (final cycle in const [ExamCycle.midYear, ExamCycle.yearEnd])
            if (semester(cycle, year) case final season
                when !season.end.isBefore(date) && season.isKnown)
              season,
      ].take(2).toList(),
      extra: _extra(date, calendar, notice),
      quote: notice?.quote ?? '',
    );
  }

  /// The next supplementary exams. They are for a few students only, so they
  /// wait until they are near.
  static ExamSeason? _extra(
    DateTime today,
    AcademicYear? calendar,
    ExamNotice? notice,
  ) {
    bool near(DateTime first, DateTime last) =>
        !last.isBefore(today) && first.difference(today) <= _extraAhead;

    final said = notice?.cycle == ExamCycle.supplementary ? notice : null;
    if (said case ExamNotice(:final first?, :final last?)
        when near(first, last)) {
      return ExamSeason(
        cycle: ExamCycle.supplementary,
        year: first.year,
        first: first,
        last: last,
        stage: said.stage,
        finalOn: said.finalOn,
      );
    }

    final published = calendar?.dates
        .where(
          (entry) =>
              entry.kind == AcademicKind.supplementary &&
              near(entry.first, entry.last),
        )
        .firstOrNull;
    if (published == null) return null;

    // A notice that names no days is about these, unless it is for a season
    // that it does name and that is over.
    final same = said?.first == null && said?.year == published.first.year;
    return ExamSeason(
      cycle: ExamCycle.supplementary,
      year: published.first.year,
      first: published.first,
      last: published.last,
      stage: same ? said?.stage : null,
      finalOn: same ? said?.finalOn : null,
    );
  }

  static const _extraAhead = Duration(days: 35);

  /// The next two seasons that everybody writes in, soonest first. Fewer while
  /// UCT has not said enough.
  final List<ExamSeason> semesters;

  /// Supplementary and deferred exams, when they are near.
  final ExamSeason? extra;

  /// UCT's sentence about a timetable that Ridge cannot place for certain.
  final String quote;

  bool get isEmpty => semesters.isEmpty && extra == null;

  /// The seasons in the order they are written.
  List<ExamSeason> get seasons =>
      [...semesters, ?extra]
        ..sort((a, b) => (a.first ?? a.end).compareTo(b.first ?? b.end));

  /// The season whose timetable could come out, or be changed, on [day].
  ExamSeason? expectedOn(DateTime day) =>
      seasons.where((season) => season.expectedOn(day)).firstOrNull;

  /// The season an exam on [day] belongs to. Some departments hold theirs a
  /// little outside of UCT's own days.
  ExamSeason? seasonOf(DateTime day) =>
      seasons.where((season) => season.includes(day)).firstOrNull ??
      semesters
          .where(
            (season) =>
                season.year == day.year && season.cycle == semesterOf(day),
          )
          .firstOrNull;
}

/// The semester whose exams can begin on [day].
ExamCycle? semesterOf(DateTime day) => switch (day.month) {
  5 || 6 => ExamCycle.midYear,
  10 || 11 || 12 => ExamCycle.yearEnd,
  _ => null,
};

DateTime _dateOf(DateTime day) => DateTime.utc(day.year, day.month, day.day);

/// The exam seasons, for everything that shows or waits for them.
extension ExamSeasons on LiveData {
  LiveFeed<ExamNotice> get examNotice => feed(examNoticeSource);
  LiveFeed<ExamManual> get examManual => feed(examManualSource);

  /// Changes whenever [examOutlook] may have.
  Listenable get examChanges =>
      Listenable.merge([academicChanges, examNotice, examManual]);

  /// What is known by now. [today] is campus time.
  ExamOutlook examOutlook(DateTime today) => ExamOutlook.on(
    today,
    calendar: academicYear,
    notice: examNotice.value.valueOrNull,
    weeks: examManual.value.valueOrNull?.weeks,
  );

  /// Reads what the Exams page shows, from the phone first. Never throws.
  ///
  /// The exam rules are half a megabyte for one line, so they are only asked
  /// for while UCT has announced nothing, and only when [mayAsk] agrees.
  Future<void> openExamSeasons(
    DateTime today, {
    Future<bool> Function()? mayAsk,
  }) async {
    await Future.wait([
      openAcademicYear(),
      examNotice.open(),
      examManual.restore(),
    ]);
    final next = examOutlook(today).semesters.firstOrNull;
    final said = next != null && (next.isOut || next.finalOn != null);
    if (said || !await (mayAsk?.call() ?? Future.value(true))) return;

    await examManual.open();
  }
}
