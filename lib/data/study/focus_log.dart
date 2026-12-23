import '../portal/student_models.dart' show uctTime;

/// The study time of one course in one week.
typedef FocusTotal = ({String course, String title, int minutes, int sessions});

/// Minutes of study per course and week, and nothing finer: no times of day,
/// no goals and no streaks.
class FocusLog {
  const FocusLog([this._weeks = const {}]);

  factory FocusLog.fromJson(Object? json) => FocusLog({
    if (json is Map)
      for (final MapEntry(:key, :value) in json.entries)
        if (DateTime.tryParse('$key') != null && value is List)
          '$key': [
            for (final item in value)
              if (item is Map && item['minutes'] is num)
                (
                  course: item['course'] as String? ?? '',
                  title: item['title'] as String? ?? '',
                  minutes: (item['minutes'] as num).toInt(),
                  sessions: (item['sessions'] as num?)?.toInt() ?? 1,
                ),
          ],
  });

  /// Keyed by the campus date of the week's Monday, such as "2026-08-03".
  final Map<String, List<FocusTotal>> _weeks;

  /// About a semester.
  static const _kept = 20;

  bool get isEmpty => _weeks.isEmpty;

  /// The Monday of the campus week that [instant] is in, as a calendar date.
  static DateTime weekOf(DateTime instant) {
    final day = uctTime(instant);
    return DateTime.utc(day.year, day.month, day.day - (day.weekday - 1));
  }

  static String _key(DateTime monday) =>
      monday.toIso8601String().substring(0, 10);

  /// Mondays with study time, latest first.
  List<DateTime> get weeks => [
    for (final key in _weeks.keys.toList()..sort((a, b) => b.compareTo(a)))
      DateTime.parse('${key}T00:00:00Z'),
  ];

  /// The courses of one week, most time first.
  List<FocusTotal> week(DateTime monday) =>
      [...?_weeks[_key(monday)]]
        ..sort((a, b) => b.minutes.compareTo(a.minutes));

  int minutes(DateTime monday) =>
      week(monday).fold(0, (sum, total) => sum + total.minutes);

  /// Counts a session in the week it started, also when it ran past midnight
  /// on Sunday. Less than a minute is not worth remembering.
  FocusLog add({
    required DateTime startedAt,
    required String course,
    required String title,
    required Duration studied,
  }) {
    if (studied < const Duration(minutes: 1)) return this;
    final minutes = (studied.inSeconds / 60).round();
    final key = _key(weekOf(startedAt));
    final week = [...?_weeks[key]];
    final at = week.indexWhere(
      (total) =>
          total.course == course && (course.isNotEmpty || total.title == title),
    );
    if (at < 0) {
      week.add((course: course, title: title, minutes: minutes, sessions: 1));
    } else {
      week[at] = (
        course: course,
        title: title.isEmpty ? week[at].title : title,
        minutes: week[at].minutes + minutes,
        sessions: week[at].sessions + 1,
      );
    }
    final all = {..._weeks, key: week};
    final keys = all.keys.toList()..sort((a, b) => b.compareTo(a));
    return FocusLog({for (final key in keys.take(_kept)) key: all[key]!});
  }

  Map<String, dynamic> toJson() => {
    for (final MapEntry(:key, :value) in _weeks.entries)
      key: [
        for (final total in value)
          {
            'course': total.course,
            if (total.title.isNotEmpty) 'title': total.title,
            'minutes': total.minutes,
            'sessions': total.sessions,
          },
      ],
  };
}
