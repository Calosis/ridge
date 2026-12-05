import 'package:material_ui/material_ui.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import 'campus_explorer.dart';

enum PlaceCollection { all, saved, recent, nearby }

String placeDistance(CampusStore store, LatLng origin, CampusPosition place) {
  final meters = Geolocator.distanceBetween(
    origin.latitude,
    origin.longitude,
    place.latitude!,
    place.longitude!,
  );
  if (store.miles) return '${(meters / 1609.344).toStringAsFixed(2)} mi away';

  return meters < 1000
      ? '${meters.round()} m away'
      : '${(meters / 1000).toStringAsFixed(1)} km away';
}

/// A keyboard-aware directory, separate from the map's compact controls.
class CampusPlaceBrowser extends StatefulWidget {
  const CampusPlaceBrowser({
    super.key,
    required this.store,
    required this.onSelect,
    required this.onLocate,
    required this.location,
    this.campus,
    this.category,
    this.collection = PlaceCollection.all,
    this.autofocus = false,
    this.only,
    this.allCampuses = false,
    this.initialQuery = '',
  });

  final CampusStore store;
  final ValueChanged<CampusPosition> onSelect;
  final Future<LatLng?> Function() onLocate;
  final LatLng? location;
  final String? campus;
  final String? category;
  final PlaceCollection collection;
  final bool autofocus;
  final bool allCampuses;
  final Set<String>? only;
  final String initialQuery;

  @override
  State<CampusPlaceBrowser> createState() => _CampusPlaceBrowserState();
}

class _CampusPlaceBrowserState extends State<CampusPlaceBrowser> {
  late final search = TextEditingController(text: widget.initialQuery);
  late PlaceCollection collection = widget.collection;
  late String? campus = widget.allCampuses ? null : widget.campus;
  late LatLng? location = widget.location;
  late String query = widget.initialQuery;
  bool locating = false;
  String? error;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> locate() async {
    setState(() {
      locating = true;
      error = null;
    });
    final value = await widget.onLocate();
    if (!mounted) return;

    setState(() {
      locating = false;
      location = value;
      if (value == null) {
        error = 'Location unavailable. You can still search or browse places.';
      }
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: FractionallySizedBox(
      heightFactor: .92,
      child: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([widget.store, widget.store.content]),
          builder: (context, _) {
            final c = context.rc,
                directory = CampusExplorer(widget.store.content);
            final categoryName = widget.store.content.maps
                .expand((m) => m.categories)
                .where((c) => c.id == widget.category)
                .firstOrNull
                ?.name;
            final recent =
                widget.store.preferences.getStringList('campusRecentPlaces') ??
                [];
            final saved = widget.store.favorites
                .where((id) => id.startsWith('position:'))
                .map((id) => id.substring(9))
                .toSet();
            var places = directory
                .search(
                  query: query,
                  campus: campus,
                  category: widget.category,
                  only: widget.only,
                )
                .where(
                  (p) => switch (collection) {
                    PlaceCollection.all => true,
                    PlaceCollection.saved => saved.contains(p.id),
                    PlaceCollection.recent => recent.contains(p.id),
                    PlaceCollection.nearby => p.mapped && location != null,
                  },
                )
                .toList();
            if (collection == PlaceCollection.recent) {
              places.sort(
                (a, b) => recent.indexOf(a.id).compareTo(recent.indexOf(b.id)),
              );
            } else if (collection == PlaceCollection.nearby &&
                location != null) {
              double distance(CampusPosition p) => Geolocator.distanceBetween(
                location!.latitude,
                location!.longitude,
                p.latitude!,
                p.longitude!,
              );
              places.sort((a, b) => distance(a).compareTo(distance(b)));
            }
            return CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Find your place',
                                style: RidgeType.display(26),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Close place search',
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: TextField(
                          controller: search,
                          autofocus: widget.autofocus,
                          textInputAction: TextInputAction.search,
                          onChanged: (value) => setState(() => query = value),
                          onSubmitted: (_) => FocusScope.of(context).unfocus(),
                          decoration: InputDecoration(
                            hintText: 'Name, building, lab or department',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: query.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear search',
                                    onPressed: () {
                                      search.clear();
                                      setState(() => query = '');
                                    },
                                    icon: const Icon(Icons.close),
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: c.sunk,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: Row(
                              children: [
                                for (final item in PlaceCollection.values)
                                  Expanded(
                                    child: Semantics(
                                      selected: collection == item,
                                      button: true,
                                      child: Material(
                                        color: collection == item
                                            ? c.surface
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(11),
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(
                                            11,
                                          ),
                                          onTap: () =>
                                              setState(() => collection = item),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 12,
                                              horizontal: 2,
                                            ),
                                            child: Text(
                                              switch (item) {
                                                PlaceCollection.all => 'All',
                                                PlaceCollection.saved =>
                                                  'Saved',
                                                PlaceCollection.recent =>
                                                  'Recent',
                                                PlaceCollection.nearby =>
                                                  'Nearby',
                                              },
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: collection == item
                                                    ? FontWeight.w600
                                                    : FontWeight.w400,
                                                color: collection == item
                                                    ? c.ink
                                                    : c.ink2,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                collection == PlaceCollection.nearby &&
                                        location != null
                                    ? '${places.length} places · nearest first'
                                    : '${places.length} ${categoryName?.toLowerCase() ?? (places.length == 1 ? 'place' : 'places')}',
                                style: TextStyle(fontSize: 12, color: c.ink2),
                              ),
                            ),
                            if (widget.campus != null)
                              TextButton.icon(
                                onPressed: () => setState(
                                  () => campus = campus == null
                                      ? widget.campus
                                      : null,
                                ),
                                icon: const Icon(Icons.public, size: 16),
                                label: Text(
                                  campus == null
                                      ? 'All campuses'
                                      : 'This campus',
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (collection == PlaceCollection.nearby)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Text(
                            'Distances are straight-line, not walking routes.',
                            style: TextStyle(fontSize: 12, color: c.ink2),
                          ),
                        ),
                      const Divider(height: 16),
                    ],
                  ),
                ),
                if (collection == PlaceCollection.nearby && location == null)
                  SliverToBoxAdapter(
                    child: _empty(
                      context,
                      Icons.my_location,
                      'What’s close by?',
                      error ?? 'Use your location to sort campus places by distance.',
                      action: FilledButton.icon(
                        onPressed: locating ? null : locate,
                        icon: const Icon(Icons.my_location),
                        label: Text(
                          locating ? 'Finding you…' : 'Use my location',
                        ),
                      ),
                    ),
                  )
                else if (places.isEmpty)
                  SliverToBoxAdapter(
                    child: _empty(
                      context,
                      Icons.search_off,
                      switch (collection) {
                        PlaceCollection.saved => 'Your places, one tap away',
                        PlaceCollection.recent => 'Start exploring',
                        _ => 'No places found',
                      },
                      switch (collection) {
                        PlaceCollection.saved => 'Tap the bookmark on any place to keep it here. Try All campuses to see more.',
                        PlaceCollection.recent => 'Places you open will appear here for a quick return.',
                        _ => 'Try a shorter name, another category or All campuses.',
                      },
                      action: query.isNotEmpty
                          ? TextButton(
                              onPressed: () {
                                search.clear();
                                setState(() => query = '');
                              },
                              child: const Text('Clear search'),
                            )
                          : null,
                    ),
                  )
                else
                  SliverList.separated(
                    itemCount: places.length,
                    separatorBuilder: (_, _) =>
                        const Divider(indent: 68, height: 1),
                    itemBuilder: (context, index) {
                      final place = places[index];
                      return ListTile(
                        contentPadding: const EdgeInsets.fromLTRB(20, 4, 12, 4),
                        leading: RidgeGlyph(
                          Icons.place_outlined,
                          color: c.atlantic,
                        ),
                        title: Text(
                          place.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          [
                            directory
                                .campusName(place)
                                .replaceFirst('UCT ', ''),
                            if (!place.mapped) 'Map pin unavailable',
                            if (location != null && place.mapped)
                              placeDistance(widget.store, location!, place),
                          ].join(' · '),
                          style: TextStyle(fontSize: 12, color: c.ink2),
                        ),
                        trailing: FavoriteButton(
                          store: widget.store,
                          id: 'position:${place.id}',
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          widget.onSelect(place);
                        },
                      );
                    },
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 16)),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _empty(
    BuildContext context,
    IconData icon,
    String title,
    String message, {
    Widget? action,
  }) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        RidgeGlyph(icon, color: context.rc.atlantic, size: 48),
        const SizedBox(height: 16),
        Text(title, textAlign: TextAlign.center, style: RidgeType.display(22)),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(color: context.rc.ink2),
        ),
        if (action != null) ...[const SizedBox(height: 16), action],
      ],
    ),
  );
}
