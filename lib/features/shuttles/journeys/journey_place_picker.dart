import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:geolocator/geolocator.dart';

import '../../../api/shuttles/place_search.dart';
import '../../../app/campus_store.dart';
import '../../../data/shuttles/shuttle_journeys.dart';
import '../../../data/shuttles/shuttle_places.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/campus_landscape.dart';
import '../../../ui/common.dart';

class JourneyPlacePicker extends StatefulWidget {
  const JourneyPlacePicker({
    super.key,
    required this.store,
    required this.stops,
    required this.search,
    required this.starting,
  });

  final CampusStore store;
  final List<JourneyStop> stops;
  final ShuttlePlaceSearch search;
  final bool starting;

  @override
  State<JourneyPlacePicker> createState() => _JourneyPlacePickerState();
}

class _JourneyPlacePickerState extends State<JourneyPlacePicker> {
  final text = TextEditingController();
  String query = '';
  String submitted = '';
  List<JourneyPlace> online = [];
  bool busy = false;
  bool locating = false;
  String? error;
  int revision = 0;

  @override
  void dispose() {
    revision++;
    text.dispose();
    super.dispose();
  }

  Future<void> search() async {
    final current = ++revision;
    final value = query.trim();
    setState(() {
      busy = true;
      error = null;
      submitted = value;
      online = [];
    });
    try {
      final results = await widget.search.search(value);
      if (mounted && current == revision) setState(() => online = results);
    } catch (e) {
      if (mounted && current == revision) {
        setState(
          () => error = e is FormatException ? e.message : 'Place search couldn’t connect. Campus places and stops are still available.',
        );
      }
    } finally {
      if (mounted && current == revision) setState(() => busy = false);
    }
  }

  Future<void> locate() async {
    setState(() {
      locating = true;
      error = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const FormatException(
          'Turn on location services, or choose a place by name.',
        );
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw const FormatException(
          'Location access is unavailable. Choose a place or stop by name.',
        );
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (mounted) {
        Navigator.pop(
          context,
          JourneyPlace(
            id: 'current',
            name: 'Current location',
            detail: 'Used locally to find nearby stops',
            point: ShuttlePoint(position.latitude, position.longitude),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException
              ? e.message
              : 'Couldn’t find your location. Choose a place by name.',
        );
      }
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final local = localJourneyPlaces(
      stops: widget.stops,
      content: widget.store.content,
      query: query,
    ).take(30).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: .92,
        child: SafeArea(
          top: false,
          child: ListView(
            padding: EdgeInsets.zero,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 8, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.starting ? 'Where from?' : 'Where to?',
                        style: RidgeType.display(28, color: context.rc.ink),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close place picker',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  controller: text,
                  autofocus: true,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded),
                    hintText: 'Building, stop, address or place',
                  ),
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) {
                    if (!busy && query.trim().length >= 3) search();
                  },
                  onChanged: (value) => setState(() {
                    revision++;
                    query = value;
                    online = [];
                    submitted = '';
                    error = null;
                    busy = false;
                  }),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (widget.starting)
                      TextButton.icon(
                        onPressed: locating ? null : locate,
                        icon: const Icon(Icons.my_location_rounded, size: 17),
                        label: Text(
                          locating ? 'Finding location…' : 'Use my location',
                        ),
                      ),
                    TextButton.icon(
                      onPressed: busy || query.trim().length < 3
                          ? null
                          : search,
                      icon: const Icon(Icons.travel_explore_rounded, size: 17),
                      label: const Text('Search Cape Town online'),
                    ),
                  ],
                ),
              ),
              if (busy || locating)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: RidgeLoader(width: 90),
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: context.rc.ink2,
                      height: 1.5,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (online.isNotEmpty) ...[
                      const _PickerHeading('Cape Town places'),
                      ...online.map(tile),
                      TextButton(
                        onPressed: () => openLink(
                          context,
                          'https://www.openstreetmap.org/copyright',
                        ),
                        child: const Text(
                          '© OpenStreetMap contributors · search by Photon',
                          style: TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ],
                    if (!busy &&
                        submitted.isNotEmpty &&
                        online.isEmpty &&
                        error == null)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'No online places found. Try a street, suburb or a more specific place name.',
                        ),
                      ),
                    if (local.isNotEmpty) ...[
                      const _PickerHeading('Shuttle stops & campus places'),
                      ...local.map(tile),
                    ] else
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'No campus match. Search Cape Town online for other destinations.',
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        'Campus search works offline. Online search sends the submitted place name to Photon; it doesn’t send your UCT account or device location.',
                        style: TextStyle(
                          color: context.rc.ink2,
                          height: 1.5,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget tile(JourneyPlace place) => ListTile(
    leading: Icon(
      place.stopId == null
          ? Icons.place_outlined
          : Icons.directions_bus_outlined,
      color: context.rc.fynbos,
      size: 22,
    ),
    title: Text(
      place.name,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
    ),
    subtitle: Text(
      place.detail,
      style: TextStyle(color: context.rc.ink2, fontSize: 11.5),
    ),
    trailing: const Icon(Icons.chevron_right_rounded, size: 18),
    onTap: () => Navigator.pop(context, place),
  );
}

class _PickerHeading extends StatelessWidget {
  const _PickerHeading(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: context.rc.ink2,
      ),
    ),
  );
}
