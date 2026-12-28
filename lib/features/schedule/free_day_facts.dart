import '../../data/campus_info/academic_dates.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/campus_info/year_way.dart';
import '../../data/portal/student_models.dart';

/// What a day without anything on it can say: why that is, until when, and
/// what comes next. Only what is certain.
class FreeDayFacts {
  const FreeDayFacts({
    required this.title,
    this.line = '',
    this.count,
    this.event,
    this.date,
    this.special,
  });

  /// [special] is the holiday or the part of the year without lectures that
  /// [day] is in, [event] the next thing in the student's own calendar.
  /// [visitor] means that UCT was not asked, so nothing can be said for it, and
  /// [sure] that Ridge knows that nothing is on, and not only that it found
  /// nothing.
  factory FreeDayFacts.of(
    DateTime day,
    DateTime now, {
    AcademicYear? year,
    AcademicDate? special,
    StudentEvent? event,
    required bool visitor,
    required bool sure,
  }) {
    // Time off is the reason. "Exams" as a title would look like one is
    // missing.
    final off =
        special?.kind == AcademicKind.holiday ||
        special?.kind == AcademicKind.vacation;
    final title = off
        ? special!.name
        : visitor
        ? 'Nothing planned'
        : sure
        ? 'A free day'
        : 'Nothing scheduled';
    final count = year == null ? null : _count(year, day, now);
    return FreeDayFacts(
      title: title,
      line: switch (special) {
        AcademicDate(isOneDay: false) =>
          '${off ? 'Until' : '${special.name} until'} '
              '${dateName(special.last, now)}',
        AcademicDate(kind: AcademicKind.holiday) =>
          title == _holiday ? '' : _holiday,
        AcademicDate() => special.name,
        null when event != null => '',
        null when visitor => 'You can add classes, shifts or training.',
        null => 'UCT lists no classes, tests or events.',
      },
      count: count,
      event: event,
      date: event != null
          ? null
          : year?.after(day).where((date) => date != count?.date).firstOrNull,
      special: special,
    );
  }

  static const _holiday = 'Public holiday';

  /// "Vacation", "A free day".
  final String title;

  /// "Until 7 February". Empty when the title says it all.
  final String line;

  /// How long until lectures go on, while there are none.
  final FreeDayCount? count;

  /// The next thing in the student's own calendar, in the coming week.
  final StudentEvent? event;

  /// Without an [event], what UCT's calendar has next. Never the date that
  /// [count] leads to.
  final AcademicDate? date;

  /// Where this day stands among the academic dates, when it is a special one.
  final AcademicDate? special;

  static FreeDayCount? _count(AcademicYear year, DateTime day, DateTime now) {
    const between = {
      AcademicKind.vacation,
      AcademicKind.registration,
      AcademicKind.supplementary,
    };
    if (!between.contains(year.seasonOn(day)?.kind)) return null;

    final way = YearWay.of(year, day);
    if (way == null) return null;

    final days = way.days(day);
    final words = wayWords(way.until);
    return (
      days: days,
      // Counted from the day on show, which is only today on today.
      words:
          '${days == 1 ? 'day' : 'days'} '
          '${daysFrom(now, day) == 0 ? words : words.replaceFirst('until', 'before')}',
      date: way.until,
    );
  }
}

/// "41", "days until lectures start", and the date itself.
typedef FreeDayCount = ({int days, String words, AcademicDate date});
