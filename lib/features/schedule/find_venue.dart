import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../ui/ridge_navigation.dart';
import '../campus/campus_explorer.dart';
import '../campus/live_campus_page.dart';

/// Shows [venue] on the campus map. A venue that matches no published place
/// opens the place search with its name filled in, rather than a wrong pin.
Future<void> findVenue(BuildContext context, CampusStore store, String venue) {
  final place = CampusExplorer(store.content).matchVenue(venue);
  return ridgePush<void>(
    context,
    LiveCampusPage(
      store: store,
      initialPosition: place?.id,
      initialSearch: place == null ? venue : null,
    ),
  );
}
