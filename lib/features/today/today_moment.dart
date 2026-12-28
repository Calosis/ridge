import '../../data/campus_info/academic_dates.dart';
import 'today_plan.dart';

/// What kind of time it is for a student. It decides what stands first on
/// Today, and nothing else.
enum TodayMoment {
  /// In a class, or on the way to one.
  classes,

  /// Time to spend on campus between two classes.
  gap,

  /// Nothing more today: tomorrow matters now.
  evening,
  weekend,

  /// A weekday in term without anything on it.
  free,

  /// Exams, and the study days before them.
  exams,
  vacation,
  holiday;

  factory TodayMoment.of(TodayPlan plan, AcademicYear? year) {
    final now = plan.now;
    final season = year?.seasonOn(now)?.kind;
    if (plan.examDay != null ||
        plan.closeExam != null ||
        season == AcademicKind.exams ||
        season == AcademicKind.supplementary ||
        season == AcademicKind.consolidation) {
      return exams;
    }
    if (plan.ahead.firstOrNull case final next?) {
      final wait = next.start.difference(now);
      return plan.done > 0 && wait > const Duration(minutes: 40)
          ? gap
          : classes;
    }
    if (year?.holidayOn(now) != null) return holiday;
    if (season == AcademicKind.vacation) return vacation;
    if (plan.done > 0 || now.hour >= 18 && now.weekday != DateTime.saturday) {
      return evening;
    }
    return now.weekday >= DateTime.saturday ? weekend : free;
  }
}

/// The parts of the page, from what concerns the student now to what is news.
/// They always come in this order.
enum TodayGroup {
  me(''),
  campus('On campus'),
  ahead('Coming up'),

  /// Has a heading of its own.
  news('');

  const TodayGroup(this.heading);

  final String heading;
}

/// Everything besides the day itself that can stand on Today.
///
/// [id] is what the phone remembers, so it never changes.
enum TodayTile {
  due('due', 'Due soon', TodayGroup.me),
  start('start', 'Start of the year', TodayGroup.me),
  week('week', 'Your week ahead', TodayGroup.me),
  mail('mail', 'Unread mail', TodayGroup.me),
  study('study', 'Study time', TodayGroup.me),
  guide('guide', 'Good to know', TodayGroup.me),
  weather('weather', 'Weather', TodayGroup.campus),
  libraries('libraries', 'Libraries and gym', TodayGroup.campus),
  jammie('jammie', 'Next Jammie', TodayGroup.campus),
  dates('event', 'Coming up', TodayGroup.ahead),
  notices('notices', 'Notices', TodayGroup.news);

  const TodayTile(this.id, this.name, this.group);

  final String id;

  /// In the list where a student arranges Today.
  final String name;
  final TodayGroup group;

  static TodayTile? byId(String id) =>
      values.where((tile) => tile.id == id).firstOrNull;
}

/// What stands first in its group at each kind of time. What is not named
/// comes after it, in the order of [TodayTile].
const _first = <TodayMoment, List<TodayTile>>{
  .classes: [.jammie, .weather],
  .gap: [.libraries, .weather],
  .evening: [.week, .jammie, .weather],
  .weekend: [.week],
  .exams: [.study, .libraries, .jammie, .guide],
  .holiday: [.libraries, .weather],
};

/// The order Ridge suggests for [moment]. In its group, whatever is [pressing]
/// comes first.
List<TodayTile> suggestedOrder(
  TodayMoment moment, {
  Set<TodayTile> pressing = const {},
}) {
  final usual = {...?_first[moment], ...TodayTile.values};
  return [
    for (final group in TodayGroup.values)
      for (final first in [true, false])
        ...usual.where(
          (tile) => tile.group == group && pressing.contains(tile) == first,
        ),
  ];
}

/// Keeps a page still while somebody is looking at it.
///
/// What is on the page stays where it is. What leaves, leaves. What arrives
/// later goes to the end of its group. A page that has just been opened
/// ([before] is null) takes [wanted] as it is.
List<TodayTile> settledOrder(List<TodayTile>? before, List<TodayTile> wanted) {
  if (before == null) return wanted;

  final order = [...before.where(wanted.contains)];
  for (final tile in wanted) {
    if (order.contains(tile)) continue;
    var at = order.lastIndexWhere((other) => other.group == tile.group) + 1;
    if (at == 0) {
      at = order.indexWhere((other) => other.group.index > tile.group.index);
      if (at < 0) at = order.length;
    }
    order.insert(at, tile);
  }
  return order;
}

/// One stretch of the page. [heading] is empty where it needs none.
typedef TodaySection = ({
  TodayGroup group,
  String heading,
  List<TodayTile> tiles,
});

/// Cuts an order into its groups. The headings only help while every group is
/// in one piece, so a student who mixed them gets a page without.
List<TodaySection> todaySections(Iterable<TodayTile> order) {
  final runs = <(TodayGroup, List<TodayTile>)>[];
  for (final tile in order) {
    if (runs.lastOrNull?.$1 != tile.group) runs.add((tile.group, []));
    runs.last.$2.add(tile);
  }
  final whole = runs.map((run) => run.$1).toSet().length == runs.length;
  return [
    for (final (group, tiles) in runs)
      (group: group, heading: whole ? group.heading : '', tiles: tiles),
  ];
}

/// Two small tiles that follow each other share a row. Every other tile has
/// one of its own.
List<List<TodayTile>> tileRows(
  Iterable<TodayTile> tiles, {
  required bool Function(TodayTile tile) isSmall,
}) {
  final rows = <List<TodayTile>>[];
  for (final tile in tiles) {
    final before = rows.lastOrNull;
    before != null &&
            before.length == 1 &&
            isSmall(before.single) &&
            isSmall(tile)
        ? before.add(tile)
        : rows.add([tile]);
  }
  return rows;
}
