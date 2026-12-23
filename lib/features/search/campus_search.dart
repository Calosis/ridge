import '../../app/campus_store.dart';
import '../../data/campus/building.dart';
import '../../data/campus/uct_content.dart';
import '../../data/personal/personal_calendar.dart';
import '../../data/portal/student_models.dart';
import '../../data/shuttles/shuttle_departures.dart';
import '../../data/shuttles/shuttle_timetable.dart';
import '../campus/campus_explorer.dart';

final _separator = RegExp(r'[^a-z0-9]+');

String _normalize(String value) =>
    value.toLowerCase().replaceAll(_separator, ' ').trim();

/// How well [title] answers [query], lower is better. Null when it does not.
///
/// Every word of the query has to be found, in the title or in [more] (a
/// campus, a stop, another name for the same thing). Spaces and punctuation do
/// not matter, so "csc 2002s" finds CSC2002S.
int? searchRank(String query, String title, {String more = ''}) {
  final wanted = _normalize(query);
  if (wanted.isEmpty) return null;

  final name = _normalize(title);
  final joined = wanted.replaceAll(' ', '');
  if (name == wanted || name.replaceAll(' ', '') == joined) return 0;
  if (name.startsWith(wanted)) return 1;
  final words = name.split(' ');
  final terms = wanted.split(' ');
  if (terms.every((term) => words.any((word) => word.startsWith(term)))) {
    return 2;
  }
  if (joined.length > 2 && name.replaceAll(' ', '').contains(joined)) return 3;

  final others = '$name ${_normalize(more)}'.split(' ');
  if (terms.every((term) => others.any((word) => word.startsWith(term)))) {
    return 4;
  }
  return null;
}

/// The parts of [text] that [query] matched, in order and without overlaps.
List<({int start, int end})> searchMatches(String query, String text) {
  final terms = _normalize(query).split(' ').where((term) => term.isNotEmpty);
  final lower = text.toLowerCase();
  final marks = List.filled(text.length, false);
  // Lower case can change the length of a few scripts. Leave those plain.
  if (lower.length != text.length) return const [];

  for (final term in terms) {
    for (
      var at = lower.indexOf(term);
      at >= 0;
      at = lower.indexOf(term, at + term.length)
    ) {
      // One or two letters only count at the start of a word.
      if (term.length < 3 &&
          at > 0 &&
          !_separator.hasMatch(lower.substring(at - 1, at))) {
        continue;
      }
      marks.fillRange(at, at + term.length, true);
    }
  }
  final matches = <({int start, int end})>[];
  for (var i = 0; i < marks.length; i++) {
    if (!marks[i]) continue;
    final start = i;
    while (i < marks.length && marks[i]) {
      i++;
    }
    matches.add((start: start, end: i));
  }
  return matches;
}

/// A place from the UCT map, or a building from the campus directory.
sealed class PlaceHit {
  const PlaceHit(this.name, this.campus);

  final String name;
  final String campus;
}

class MappedPlace extends PlaceHit {
  const MappedPlace(super.name, super.campus, this.position);

  final CampusPosition position;
}

class ListedBuilding extends PlaceHit {
  const ListedBuilding(super.name, super.campus, this.building);

  final Building building;
}

/// A course in the synced timetable, once, with its next class.
class CourseHit {
  const CourseHit(this.code, this.title, this.next);

  final String code;
  final String title;

  /// Null when nothing more is on the timetable that has been synced.
  final StudentEvent? next;
}

class RouteHit {
  const RouteHit(this.route, this.stop);

  final ShuttleRoute route;

  /// The stop that matched, when the route's own name did not.
  final String? stop;
}

/// The best answers first, each with its [searchRank].
List<(int, PlaceHit)> searchPlaces(CampusStore store, String query) {
  final explorer = CampusExplorer(store.content);
  final ranked = <(int, PlaceHit)>[];
  final names = <String>{};
  void consider(PlaceHit place, String more) {
    final rank = searchRank(query, place.name, more: more);
    if (rank != null && names.add(_normalize(place.name))) {
      ranked.add((rank, place));
    }
  }

  // The map knows where a place is, so it wins over the same name in the list.
  for (final place in store.content.positions.values) {
    final campus = explorer.campusName(place);
    consider(MappedPlace(place.name, campus, place), campus);
  }
  for (final building in store.buildings) {
    consider(
      ListedBuilding(building.name, building.campus, building),
      '${building.campus} ${building.grid}',
    );
  }
  return _sorted(ranked, (place) => place.name);
}

List<(int, CourseHit)> searchCourses(
  List<StudentEvent> events,
  String query,
  DateTime now,
) {
  final courses = <String, List<StudentEvent>>{};
  for (final event in events) {
    if (event.courseCode.isEmpty) continue;
    (courses[event.courseCode] ??= []).add(event);
  }
  final ranked = <(int, CourseHit)>[];
  for (final MapEntry(key: code, value: classes) in courses.entries) {
    final title = classes.first.title;
    final byCode = searchRank(query, code);
    final byTitle = searchRank(
      query,
      title,
      more: '$code ${classes.map((event) => event.teacher).toSet().join(' ')}',
    );
    final rank = switch ((byCode, byTitle)) {
      (null, null) => null,
      (final a?, final b?) => a < b ? a : b,
      (final a, final b) => a ?? b,
    };
    if (rank == null) continue;

    final upcoming =
        classes
            .where(
              (event) =>
                  event.start != null && !uctTime(event.start!).isBefore(now),
            )
            .toList()
          ..sort((a, b) => a.start!.compareTo(b.start!));
    ranked.add((rank, CourseHit(code, title, upcoming.firstOrNull)));
  }
  return _sorted(ranked, (course) => course.code);
}

List<(int, RouteHit)> searchRoutes(List<ShuttleRoute> routes, String query) {
  final ranked = <(int, RouteHit)>[];
  for (final route in routes) {
    final byName = searchRank(
      query,
      route.name,
      more: '${route.number} jammie shuttle bus route',
    );
    if (byName != null) {
      ranked.add((byName, RouteHit(route, null)));
      continue;
    }
    final stops = shuttleBoardingStops(route).map(shuttleStopName).toSet();
    for (final stop in stops) {
      if (searchRank(query, stop) == null) continue;
      ranked.add((3, RouteHit(route, stop)));
      break;
    }
  }
  return _sorted(ranked, (route) => '');
}

/// Best rank first, then by [name]. Equal names keep the order they came in.
List<(int, T)> _sorted<T>(List<(int, T)> ranked, String Function(T) name) {
  final indexed = ranked.indexed.toList()
    ..sort((a, b) {
      final rank = a.$2.$1.compareTo(b.$2.$1);
      if (rank != 0) return rank;
      final names = name(a.$2.$2).compareTo(name(b.$2.$2));
      return names != 0 ? names : a.$1.compareTo(b.$1);
    });
  return [for (final (_, hit) in indexed) hit];
}

/// Something the student added to Ridge.
sealed class OwnHit {
  const OwnHit();

  /// What opens it.
  String get id;
  String get title;

  /// Over or ticked off. Still found, after everything that is not.
  bool get past;
}

/// An entry on the day it is next on, or was last on.
class OwnEntry extends OwnHit {
  const OwnEntry(this.occurrence, {required this.past});

  final PersonalOccurrence occurrence;

  @override
  final bool past;

  @override
  String get id => occurrence.id;

  @override
  String get title => occurrence.title;
}

class OwnTask extends OwnHit {
  const OwnTask(this.task);

  final PersonalTask task;

  @override
  bool get past => task.isDone;

  @override
  String get id => task.id;

  @override
  String get title => task.title;
}

/// The student's own entries and tasks, by title, course code or place. [now]
/// is SAST wall time.
List<(int, OwnHit)> searchOwn(
  PersonalCalendar personal,
  String query,
  DateTime now,
) => _sorted([
  for (final entry in personal.entries)
    if (searchRank(
          query,
          entry.title,
          more: '${entry.courseCode} ${entry.place}',
        )
        case final rank?)
      if (_onOrBefore(entry, now) case final hit?)
        (hit.past ? rank + _pastRank : rank, hit),
  for (final task in personal.tasks)
    if (searchRank(query, task.title, more: task.courseCode) case final rank?)
      (task.isDone ? rank + _pastRank : rank, OwnTask(task)),
], (hit) => hit.title);

/// More than any [searchRank].
const _pastRank = 10;

/// Null for a repeat of which every day was deleted.
OwnEntry? _onOrBefore(PersonalEntry entry, DateTime now) {
  const day = Duration(days: 1);
  var next = entry.nextOn(campusDay(now));
  if (next != null && !next.campusEnd.isAfter(now)) {
    next = entry.repeat == null ? null : entry.nextOn(next.day.add(day));
  }
  if (next != null) return OwnEntry(next, past: false);

  final last = entry.repeat?.until ?? entry.day;
  for (var at = last; !at.isBefore(entry.day); at = at.subtract(day)) {
    if (entry.startsOn(at)) {
      return OwnEntry(PersonalOccurrence(entry, at), past: true);
    }
  }
  return null;
}
