import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/shuttles/place_search.dart';
import '../../../app/campus_store.dart';
import '../../../data/shuttles/shuttle_departures.dart' show shuttleStopName;
import '../../../data/shuttles/shuttle_journeys.dart';
import '../../../data/shuttles/shuttle_places.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/common.dart';
import '../../../ui/ridge_components.dart';
import '../next_jammie.dart';
import '../shuttle_components.dart';

/// Asks for one end of a journey: a stop, a campus place, the student's
/// location or, once they ask for it, somewhere else in Cape Town.
///
/// [reach] is offered before anything is typed.
Future<JourneyPlace?> showJourneyPlacePicker(
  BuildContext context, {
  required CampusStore store,
  required List<JourneyStop> stops,
  required ShuttlePlaceSearch search,
  required bool starting,
  List<JammieReach> reach = const [],
}) => showRidgeSheet<JourneyPlace>(
  context,
  title: starting ? 'Where from?' : 'Where to?',
  scrollable: false,
  builder: (_) => JourneyPlacePicker(
    store: store,
    stops: stops,
    search: search,
    starting: starting,
    reach: reach,
  ),
);

class JourneyPlacePicker extends StatefulWidget {
  const JourneyPlacePicker({
    super.key,
    required this.store,
    required this.stops,
    required this.search,
    required this.starting,
    this.reach = const [],
  });

  final CampusStore store;
  final List<JourneyStop> stops;
  final ShuttlePlaceSearch search;
  final bool starting;
  final List<JammieReach> reach;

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
          () => error = e is FormatException
              ? e.message
              : 'Can’t search Cape Town right now. You can still choose a stop '
                    'or a place on campus.',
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
            detail: 'Used on this phone to find stops near you',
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

  /// Whether anything can be near a stop. If not, only stops are on offer.
  late final bool located = widget.stops.any((stop) => stop.point != null);

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final term = query.trim();
    final reach = term.isEmpty ? widget.reach : const <JammieReach>[];
    final local = localJourneyPlaces(
      stops: widget.stops,
      content: widget.store.content,
      query: query,
    ).where((place) => located || place.stopId != null).take(30).toList();
    final typing = term.isNotEmpty;
    // While typing, the best matches come straight under the field.
    final first = typing ? local.take(3) : const <JourneyPlace>[];
    final rows = <Widget>[
      if (located && widget.starting && !typing)
        _PlaceRow(
          leading: _glyph(PhosphorIconsRegular.gps),
          title: locating ? 'Finding location…' : 'Use my location',
          detail: 'Used on this phone to find stops near you',
          onTap: locating ? null : locate,
        ),
      if (error != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: RidgeSpace.s),
          child: RidgeNote(error!),
        ),
      if (online.isNotEmpty) ...[
        const _PickerHeading('Cape Town places'),
        ...online.map(_place),
        JammieLink(
          '© OpenStreetMap contributors · search by Photon',
          onTap: () =>
              openLink(context, 'https://www.openstreetmap.org/copyright'),
        ),
      ],
      if (reach.isNotEmpty) ...[
        _PickerHeading(
          'Direct from ${shuttleStopName(reach.first.trip.stopId)}',
        ),
        for (final stop in reach)
          _PlaceRow(
            leading: ShuttleRouteBadge(stop.trip.numbers, size: 30),
            title: stop.name,
            detail: jammieReachTimes(stop),
            onTap: () => Navigator.pop(
              context,
              journeyStopPlace(stop.stopId, widget.stops),
            ),
          ),
      ],
      if (local.isNotEmpty && (!typing || online.isNotEmpty))
        _PickerHeading(
          located ? 'Jammie stops and campus places' : 'Jammie stops',
        ),
      ...first.map(_place),
      if (located && term.length >= 3)
        _PlaceRow(
          leading: _glyph(PhosphorIconsRegular.globeHemisphereWest),
          title: busy ? 'Searching Cape Town…' : 'Search Cape Town online',
          detail: 'For “$term”',
          onTap: busy ? null : search,
        ),
      if (!busy && submitted.isNotEmpty && online.isEmpty && error == null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: RidgeSpace.m),
          child: Text(
            'Nothing found. Try a street or a suburb.',
            style: context.type.body,
          ),
        ),
      ...local.skip(first.length).map(_place),
      if (local.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: RidgeSpace.m),
          child: Text(
            located
                ? 'Nothing on campus by that name. Search Cape Town online '
                      'instead.'
                : 'No Jammie stop by that name.',
            style: context.type.body,
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(top: RidgeSpace.l),
        child: Text(
          located
              ? 'Campus search works without internet. An online search '
                    'sends the name you typed to a service called Photon. It '
                    'never sends your UCT account or your location.'
              : 'You can only search for Jammie stops here.',
          style: context.type.meta,
        ),
      ),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            RidgeSpace.gutter,
            0,
            RidgeSpace.gutter,
            RidgeSpace.s,
          ),
          child: RidgeSearchField(
            hint: located ? 'Building, stop or address' : 'Name of a stop',
            controller: text,
            // The keyboard would hide the stops on offer.
            autofocus: widget.reach.isEmpty,
            color: context.isNight ? c.surface : c.sunk,
            onSubmitted: (_) {
              if (located && !busy && query.trim().length >= 3) {
                unawaited(search());
              }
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
        Flexible(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              RidgeSpace.gutter,
              0,
              RidgeSpace.gutter,
              RidgeSpace.xl + MediaQuery.paddingOf(context).bottom,
            ),
            children: rows,
          ),
        ),
      ],
    );
  }

  Widget _glyph(IconData icon) =>
      SizedBox(width: 33, child: Icon(icon, size: 22, color: context.rc.ink2));

  Widget _place(JourneyPlace place) => _PlaceRow(
    leading: _glyph(
      place.stopId == null
          ? PhosphorIconsRegular.mapPin
          : PhosphorIconsRegular.bus,
    ),
    title: place.name,
    detail: place.detail,
    onTap: () => Navigator.pop(context, place),
  );
}

/// A boarding stop as one end of a journey.
JourneyPlace journeyStopPlace(String id, List<JourneyStop> stops) {
  final stop = stops.where((stop) => stop.id == id).firstOrNull;
  return JourneyPlace(
    id: 'stop:$id',
    name: stop?.name ?? shuttleStopName(id),
    detail: 'Jammie stop',
    stopId: id,
    point: stop?.point,
  );
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow({
    required this.leading,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final Widget leading;
  final String title;
  final String detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: RidgePress(
      onTap: onTap,
      depth: .985,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.type.lead),
                    Text(
                      detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.type.meta,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PickerHeading extends StatelessWidget {
  const _PickerHeading(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: RidgeSpace.l, bottom: 2),
    child: Semantics(
      header: true,
      child: Text(label, style: context.type.heading),
    ),
  );
}
