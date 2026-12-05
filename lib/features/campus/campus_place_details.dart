import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:latlong2/latlong.dart';

import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../data/shuttles/shuttle_journeys.dart';
import '../../data/shuttles/shuttle_places.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../shuttles/journeys/shuttle_journey_page.dart';
import 'campus_explorer.dart';
import 'campus_map_toolbar.dart' show campusCategoryIcon;
import 'campus_place_browser.dart';

void showCampusPlaceDetails(
  BuildContext context, {
  required CampusStore store,
  required CampusPosition place,
  required Future<void> Function() onDirections,
  LatLng? location,
  Map<String, dynamic>? availability,
}) {
  final directory = CampusExplorer(store.content);
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(place.name, style: RidgeType.display(28))),
                FavoriteButton(store: store, id: 'position:${place.id}'),
                IconButton(
                  tooltip: 'Close place details',
                  onPressed: () => Navigator.pop(sheet),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              directory.campusName(place),
              style: TextStyle(color: context.rc.ink2),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final cat in directory.categoriesOf(place))
                  Chip(
                    avatar: Icon(campusCategoryIcon(cat.name), size: 16),
                    label: Text(cat.name),
                  ),
              ],
            ),
            if (location != null && place.mapped) ...[
              const SizedBox(height: 8),
              Text(
                '${placeDistance(store, location, place)} · straight-line distance',
                style: TextStyle(color: context.rc.ink2, fontSize: 12),
              ),
            ],
            const SizedBox(height: 16),
            RidgeButton(
              label: 'Get there by Jammie',
              icon: Icons.directions_bus_outlined,
              onPressed: () {
                Navigator.pop(sheet);
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ShuttleJourneyPage(
                      store: store,
                      initialDestination: JourneyPlace(
                        id: 'campus:${place.id}',
                        name: place.name,
                        detail: directory.campusName(place),
                        positionId: place.id,
                        point: place.mapped
                            ? ShuttlePoint(place.latitude!, place.longitude!)
                            : null,
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            RidgeButton(
              label: 'Walking directions',
              icon: Icons.directions_walk,
              onPressed: onDirections,
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              child: Text(
                'Opens your maps app for a walking route.',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.rc.ink2, fontSize: 12),
              ),
            ),
            if (!place.mapped)
              const RidgeNote(
                'This place has no published map pin. Directions will search by name.',
              ),
            if (place.image.startsWith('https:')) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.network(
                  place.image,
                  height: 180,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox(),
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (place.note.isNotEmpty)
              HtmlWidget(
                place.note,
                textStyle: TextStyle(color: context.rc.ink2),
                onTapUrl: (url) async {
                  await openLink(context, url);
                  return true;
                },
              ),
            if (availability case final row?) ...[
              const SizedBox(height: 16),
              const Text(
                'Latest returned availability',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              HtmlWidget(
                (row['note'] ??
                        row['description'] ??
                        'No availability details provided.')
                    .toString(),
              ),
            ],
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () async {
                final link = Uri.https('www.google.com', '/maps/search/', {
                  'api': '1',
                  'query': place.mapped
                      ? '${place.latitude},${place.longitude}'
                      : '${place.name}, University of Cape Town',
                });
                await Clipboard.setData(
                  ClipboardData(
                    text:
                        '${place.name}\n${directory.campusName(place)}\n$link',
                  ),
                );
                if (sheet.mounted) {
                  ScaffoldMessenger.of(sheet).showSnackBar(
                    const SnackBar(content: Text('Place and map link copied.')),
                  );
                }
              },
              icon: const Icon(Icons.copy_outlined, size: 18),
              label: const Text('Copy place & map link'),
            ),
            TextButton.icon(
              onPressed: () => openLink(context, mapsWebsite),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Official campus maps'),
            ),
            Text(
              'Published campus information; opening hours and access may change.',
              style: TextStyle(fontSize: 12, color: context.rc.ink2),
            ),
          ],
        ),
      ),
    ),
  );
}
