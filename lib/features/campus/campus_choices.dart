import 'package:flutter/widgets.dart';

import '../../app/campus_store.dart';
import '../../data/campus/building_source.dart';
import '../../ui/ridge_navigation.dart';
import 'campus_explorer.dart';
import 'campus_kind.dart';
import 'live_campus_page.dart';

/// A place to choose by name. Without an [id] the campus directory has no entry
/// for it, and an empty [campus] means that no campus lists it.
typedef CampusChoice = ({
  String name,
  String? id,
  String campus,
  CampusKind kind,
});

/// The places that match [query], best match first: UCT's campus directory,
/// then the published buildings it does not list. The second needs no account,
/// so it answers while the directory has not loaded, but only once the page
/// that shows these has opened its feed, [buildingDirectory].
List<CampusChoice> campusChoices(
  CampusStore store,
  String query, {
  int limit = 30,
}) {
  final directory = CampusExplorer(store.content);
  final wanted = query.trim();
  return [
    for (final place in directory.search(query: wanted))
      (
        name: place.name,
        id: place.id,
        campus: shortCampusName(directory.campusOf(place)?.name ?? ''),
        kind: directory.kindOf(place),
      ),
    for (final building in store.buildings)
      if (building.matches(wanted) &&
          directory.matchVenue(building.name) == null)
        (
          name: building.name,
          id: null,
          campus: building.campus,
          kind: CampusKind.building,
        ),
  ].take(limit).toList();
}

/// Opens the campus map on a place that was kept by [name], and by its [id]
/// where it was chosen from the directory. A place that is no longer listed
/// opens the search with its name filled in, rather than a wrong pin.
Future<void> showPlace(
  BuildContext context,
  CampusStore store, {
  required String name,
  String? id,
}) {
  final content = store.content;
  final known = content.positions.containsKey(id)
      ? id
      : CampusExplorer(content).matchVenue(name)?.id;
  return ridgePush<void>(
    context,
    LiveCampusPage(
      store: store,
      initialPosition: known,
      initialSearch: known == null ? name : null,
    ),
  );
}
