import '../../../data/amathuba/amathuba_learning.dart';
import '../../amathuba/course_labels.dart';
import '../../amathuba/known_courses.dart';
import '../../campus/campus_explorer.dart';
import '../../hub/hub_services.dart';
import '../../search/campus_destinations.dart';
import '../../search/campus_search.dart';
import 'pin_face.dart';

typedef PinGroup = ({String title, List<PinFace> choices});

/// What Ridge's own pages belong to. The services have their group in the Hub.
const _pageGroups = {
  'notices': 'Every day',
  'timetable': 'Every day',
  'tasks': 'Every day',
  'saved': 'Every day',
  'focus': 'Study',
  'library-hours': 'Study',
  'computer-labs': 'Study',
  'handbooks': 'Study',
  'whats-on': 'Campus life',
  'events': 'Campus life',
  'campus-maps': 'Campus life',
  'academic-dates': 'Study',
  'wellness-gym': 'Support',
  'how-do-i': 'Support',
  'campus-protection': 'Support',
};

const _rest = 'More UCT services';

/// Everything that can stand on Today, in groups with plain names.
class PinChoices {
  PinChoices(this.faces);

  final PinFaces faces;

  /// Without a query: this year's courses, every page and what the student
  /// saved. A query also finds other courses, routes and places.
  List<PinGroup> groups(String query) {
    final store = faces.store;
    final asked = query.isNotEmpty;
    // One or two letters are the start of a name, not of another word for it.
    final named = query.length < 3;

    List<T> found<T>(
      Iterable<T> all,
      String Function(T) title, {
      String Function(T)? more,
      bool Function(T)? usual,
      int most = 1000,
    }) {
      if (!asked) return [...all.where(usual ?? (_) => true)];
      final ranked = [
        for (final (i, item) in all.indexed)
          if (searchRank(
                query,
                title(item),
                more: named || more == null ? '' : more(item),
              )
              case final rank?)
            (rank, i, item),
      ]..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
      return [for (final (_, _, item) in ranked.take(most)) item];
    }

    final explorer = CampusExplorer(store.content);
    final pages = <String, List<PinFace>>{
      for (final title in [
        'Every day',
        for (final group in HubGroup.values) group.title,
        _rest,
      ])
        title: [],
    };
    for (final page in found(
      campusDestinations(store, now: faces.now),
      (page) => page.title,
      more: (page) => page.words,
    )) {
      pages[_groupOf(page.id)]!.add(faces.ofPage(page));
    }

    return [
      (
        title: 'Your courses',
        choices: [
          for (final course in found(
            KnownCourses.instance.all ?? const <AmathubaCourse>[],
            (course) => '${learningCourseTitle(course)} ${course.code}',
            usual: (course) => course.year == faces.now.year,
          ))
            faces.ofCourse(course),
        ],
      ),
      for (final MapEntry(key: title, value: choices) in pages.entries)
        if (title != _rest) (title: title, choices: choices),
      (
        title: 'Jammie routes',
        choices: [
          for (final route in found(
            store.routes,
            (route) => '${route.number} ${route.name}',
            more: (route) => '${route.stops} jammie shuttle bus route',
            usual: (route) => store.isFavorite(route.favoriteId),
          ))
            faces.ofRoute(route),
        ],
      ),
      (
        title: 'Places',
        choices: [
          for (final building in found(
            store.buildings,
            (building) => building.name,
            more: (building) => building.campus,
            usual: (building) => store.isFavorite(building.id),
            most: 8,
          ))
            faces.ofBuilding(building),
          for (final place in found(
            store.content.positions.values,
            (place) => place.name,
            usual: (place) => store.isFavorite('position:${place.id}'),
            most: 8,
          ))
            faces.ofPosition(
              place.id,
              place.name,
              campus: explorer.campusName(place),
            ),
        ],
      ),
      (title: _rest, choices: pages[_rest]!),
    ].where((group) => group.choices.isNotEmpty).toList();
  }

  static String _groupOf(String id) {
    if (_pageGroups[id] case final group?) return group;
    final service = hubServices.where((s) => s.id == id).firstOrNull;
    return service == null ? _rest : service.group?.title ?? 'Every day';
  }
}
