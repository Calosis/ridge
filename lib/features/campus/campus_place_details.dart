import 'package:flutter/services.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus/uct_content.dart';
import '../../data/live/live.dart';
import '../../data/shuttles/shuttle_journeys.dart';
import '../../data/shuttles/shuttle_places.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../campus_info/uct_files_page.dart';
import '../practical/parking_area_notes.dart';
import '../practical/parking_page.dart';
import '../services/content_status.dart' show contentAge;
import '../shuttles/departure_board.dart';
import '../shuttles/journeys/shuttle_journey_page.dart';
import '../shuttles/next_jammie.dart';
import '../shuttles/shuttle_components.dart';
import '../shuttles/shuttles_page.dart' show openRoute;
import 'campus_explorer.dart';
import 'campus_kind.dart';
import 'campus_place_browser.dart';
import 'campus_place_line.dart';
import 'campus_sheet.dart';

/// The heights a subject asks of the sheet.
typedef SubjectHeights = ({double title, double header, double body});

const _sides = EdgeInsets.symmetric(horizontal: RidgeSpace.gutter);

/// One place or stop in the campus sheet. The top answers "where is it and how
/// do I get there"; pulling the sheet up shows the rest.
class _Subject extends StatefulWidget {
  const _Subject({
    required this.mark,
    required this.name,
    required this.meta,
    required this.onWalk,
    required this.onJammie,
    required this.onClose,
    required this.onOpen,
    required this.onMeasured,
    required this.bottomPadding,
    required this.body,
    this.note,
    this.line,
    this.save,
  });

  final Widget mark;
  final String name;
  final String meta;

  /// Something to know before setting out, such as a missing map pin.
  final String? note;

  /// Opening hours, or who may park here. See [PlaceLine].
  final Widget? line;
  final Widget? save;
  final VoidCallback onWalk;
  final VoidCallback onJammie;
  final VoidCallback onClose;
  final VoidCallback? onOpen;
  final ValueChanged<SubjectHeights> onMeasured;
  final double bottomPadding;
  final List<Widget> body;

  @override
  State<_Subject> createState() => _SubjectState();
}

class _SubjectState extends State<_Subject> {
  double title = 0;
  double header = 0;
  double body = 0;

  /// Over the map, with little height for the size of the text. The line then
  /// waits below, so that the place itself stays in view.
  bool get _low =>
      widget.onOpen != null &&
      context.window.size.height / _scale(context) < 480;

  void report() =>
      widget.onMeasured((title: title, header: header, body: body));

  @override
  Widget build(BuildContext context) => CampusSheetLayout(
    opensAt: SheetRest.full,
    header: CampusSheetHeader(
      key: const ValueKey('campus-place-peek'),
      onMeasured: (title, header) {
        this.title = title;
        this.header = header;
        report();
      },
      title: Padding(padding: _sides, child: _title()),
      child: Padding(
        padding: _sides.copyWith(
          top: widget.line == null || _low ? RidgeSpace.l : RidgeSpace.s,
          bottom: RidgeSpace.m,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.note case final note?) ...[
              Text(note, style: context.type.meta),
              const SizedBox(height: RidgeSpace.m),
            ],
            if (!_low) ?widget.line,
            _actions(),
          ],
        ),
      ),
    ),
    slivers: [
      SliverToBoxAdapter(
        child: MeasuredBox(
          onMeasured: (height) {
            body = height;
            report();
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.line case final line? when _low)
                Padding(padding: _sides, child: line),
              ...widget.body,
            ],
          ),
        ),
      ),
      SliverToBoxAdapter(child: SizedBox(height: widget.bottomPadding)),
    ],
  );

  /// The name is the answer, so it is never cut. Where it has little width it
  /// gets lines of its own, under the mark and the buttons.
  Widget _title() => LayoutBuilder(
    builder: (context, box) {
      final roomy = box.maxWidth / _scale(context) >= 335;
      final name = Text(widget.name, style: context.type.heading);
      final meta = Text(widget.meta, style: context.type.meta);
      final buttons = [
        const SizedBox(width: RidgeSpace.xs),
        ?widget.save,
        RidgeRoundButton(
          icon: PhosphorIconsBold.x,
          label: 'Close',
          size: 36,
          color: context.rc.ink2,
          background: context.rc.neutralFill,
          onTap: widget.onClose,
        ),
      ];
      if (roomy) {
        return Row(
          children: [
            Expanded(
              child: RidgePress(
                onTap: widget.onOpen,
                depth: .99,
                child: Row(
                  children: [
                    widget.mark,
                    const SizedBox(width: RidgeSpace.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [name, const SizedBox(height: 2), meta],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ...buttons,
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              widget.mark,
              const SizedBox(width: RidgeSpace.m),
              Expanded(child: meta),
              ...buttons,
            ],
          ),
          const SizedBox(height: RidgeSpace.xs),
          RidgePress(onTap: widget.onOpen, depth: .99, child: name),
        ],
      );
    },
  );

  Widget _actions() => LayoutBuilder(
    builder: (context, box) {
      final half = (box.maxWidth - RidgeSpace.s) / 2 / _scale(context);
      final together = half >= 118;
      final icons = !together || half >= 170;
      return RidgeColumns(
        minWidth: 0,
        maxColumns: together ? 2 : 1,
        gap: RidgeSpace.s,
        children: [
          RidgeButton(
            label: 'Walk there',
            icon: icons ? PhosphorIconsRegular.personSimpleWalk : null,
            onPressed: widget.onWalk,
          ),
          RidgeButton(
            label: 'Jammie there',
            icon: icons ? PhosphorIconsRegular.bus : null,
            variant: RidgeButtonStyle.tonal,
            onPressed: widget.onJammie,
          ),
        ],
      );
    },
  );

  static double _scale(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(16) / 16;
}

class CampusPlaceSheet extends StatelessWidget {
  const CampusPlaceSheet({
    super.key,
    required this.store,
    required this.place,
    required this.location,
    required this.availability,
    required this.onWalk,
    required this.onClose,
    required this.onOpen,
    required this.onMeasured,
    required this.bottomPadding,
  });

  final CampusStore store;
  final CampusPosition place;
  final LatLng? location;
  final Map<String, dynamic>? availability;
  final VoidCallback onWalk;
  final VoidCallback onClose;
  final VoidCallback? onOpen;
  final ValueChanged<SubjectHeights> onMeasured;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final directory = CampusExplorer(store.content);
    final kind = directory.kindOf(place);
    final campus = shortCampusName(directory.campusName(place));
    final extra = context.type.body.copyWith(color: context.rc.ink2);
    return _Subject(
      mark: KindMark(kind, size: 42),
      name: place.name,
      meta: location != null && place.mapped
          ? '$campus · ${placeDistance(store, location!, place)} in a straight line'
          : '${kind.label} · $campus',
      note: place.mapped
          ? null
          : 'This place isn’t on the map, so directions search for its name.',
      line: switch (kind) {
        CampusKind.parking => PlaceLine(
          icon: PhosphorIconsRegular.identificationCard,
          text: 'Which parking disc you need',
          detail: 'UCT’s rules for students, staff and visitors',
          onTap: () => ridgePush<void>(context, ParkingGuidePage(store: store)),
        ),
        CampusKind.building || CampusKind.other
            when place.name.toLowerCase().contains('library') =>
          LibraryHoursLine(store: store, place: place.name),
        _ => null,
      },
      save: FavoriteButton(store: store, id: 'position:${place.id}'),
      onWalk: onWalk,
      onJammie: () => ridgePush<void>(
        context,
        ShuttleJourneyPage(
          store: store,
          initialDestination: JourneyPlace(
            id: 'campus:${place.id}',
            name: place.name,
            detail: directory.campusName(place),
            point: place.mapped
                ? ShuttlePoint(place.latitude!, place.longitude!)
                : null,
          ),
        ),
      ),
      onClose: onClose,
      onOpen: onOpen,
      onMeasured: onMeasured,
      bottomPadding: bottomPadding,
      body: [
        if (kind == CampusKind.parking)
          Padding(
            padding: _sides,
            child: ParkingAreaNotes(store: store, place: place.name),
          ),
        if (availability case final row?)
          Padding(
            padding: _sides.copyWith(top: RidgeSpace.s, bottom: RidgeSpace.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('When Ridge last checked', style: context.type.lead),
                const SizedBox(height: RidgeSpace.xs),
                HtmlWidget(
                  (row['note'] ??
                          row['description'] ??
                          'UCT gives no details about this lab.')
                      .toString(),
                  textStyle: extra,
                ),
              ],
            ),
          ),
        if (place.image.startsWith('https:'))
          Padding(
            padding: _sides.copyWith(top: RidgeSpace.xs, bottom: RidgeSpace.m),
            child: ClipRSuperellipse(
              borderRadius: BorderRadius.circular(RidgeRadius.control),
              child: Image.network(
                place.image,
                height: 180,
                fit: BoxFit.cover,
                cacheHeight: (180 * MediaQuery.devicePixelRatioOf(context))
                    .round(),
                errorBuilder: (_, _, _) => const SizedBox(),
              ),
            ),
          ),
        if (place.note.isNotEmpty)
          Padding(
            padding: _sides.copyWith(top: RidgeSpace.xs, bottom: RidgeSpace.m),
            child: _PlaceNote(place.note),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            children: [
              RidgeRow(
                title: 'Copy the name and a map link',
                leading: _icon(context, PhosphorIconsRegular.copy),
                trailing: const SizedBox(),
                onTap: () => _copy(context, directory),
              ),
              RidgeRow(
                title: 'Official campus maps',
                leading: _icon(context, PhosphorIconsRegular.mapTrifold),
                onTap: () => openCampusMaps(context, store),
              ),
            ],
          ),
        ),
        Padding(
          padding: _sides.copyWith(top: RidgeSpace.s),
          child: Text(
            'From UCT. ${contentAge(store.content)}.',
            style: context.type.meta,
          ),
        ),
      ],
    );
  }

  Widget _icon(BuildContext context, IconData icon) =>
      SizedBox(width: 42, child: Icon(icon, size: 21, color: context.rc.ink2));

  Future<void> _copy(BuildContext context, CampusExplorer directory) async {
    final link = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': place.mapped
          ? '${place.latitude},${place.longitude}'
          : '${place.name}, University of Cape Town',
    });
    await Clipboard.setData(
      ClipboardData(
        text: '${place.name}\n${directory.campusName(place)}\n$link',
      ),
    );
    if (context.mounted) {
      showRidgeToast(
        context,
        'Name and map link copied',
        icon: PhosphorIconsFill.checkCircle,
      );
    }
  }
}

/// What UCT writes about a place. The sheet is its surface; only a long text
/// gets a card, and shows its beginning there.
class _PlaceNote extends StatelessWidget {
  const _PlaceNote(this.html);

  static const _long = 360;

  final String html;

  @override
  Widget build(BuildContext context) {
    final words = html.replaceAll(RegExp(r'<[^>]*>|\s+'), ' ').trim();
    final text = HtmlWidget(
      html,
      textStyle: context.type.body.copyWith(color: context.rc.ink2),
      onTapUrl: (url) async {
        await openLink(context, url);
        return true;
      },
    );
    return words.length > _long
        ? RidgeReading(title: 'About this place', child: text)
        : text;
  }
}

/// A Jammie stop: what leaves from here next, and which routes call.
class CampusStopSheet extends StatelessWidget {
  const CampusStopSheet({
    super.key,
    required this.store,
    required this.stop,
    required this.location,
    required this.onWalk,
    required this.onClose,
    required this.onOpen,
    required this.onMeasured,
    required this.bottomPadding,
  });

  final CampusStore store;
  final JourneyStop stop;
  final LatLng? location;
  final VoidCallback onWalk;
  final VoidCallback onClose;
  final VoidCallback? onOpen;
  final ValueChanged<SubjectHeights> onMeasured;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final board = jammieBoard(store.routes, stop.id, now);
    final routes = store.routes
        .where((route) => jammieStopsOn(route).contains(stop.id))
        .toList();
    final next = board.trips.firstOrNull;
    final point = stop.point;
    return _Subject(
      mark: KindMark(CampusKind.stop, size: 42, hollow: stop.landmark),
      name: stop.name,
      meta: [
        if (next != null && board.today)
          'Route ${next.route.number} at ${next.time}'
        else
          'Jammie stop',
        if (location != null && point != null)
          distanceLabel(
            store,
            location!,
            LatLng(point.latitude, point.longitude),
          ),
      ].join(' · '),
      note: stop.landmark
          ? stop.locationNote ??
                'This is a landmark near the stop. Look for the sign before '
                    'you wait.'
          : null,
      onWalk: onWalk,
      onJammie: () => ridgePush<void>(
        context,
        ShuttleJourneyPage(
          store: store,
          initialDestination: JourneyPlace(
            id: 'stop:${stop.id}',
            name: stop.name,
            detail: 'Jammie stop',
            stopId: stop.id,
            point: stop.point,
          ),
        ),
      ),
      onClose: onClose,
      onOpen: onOpen,
      onMeasured: onMeasured,
      bottomPadding: bottomPadding,
      body: [
        if (next != null) ...[
          _heading(
            first: true,
            board.today
                ? 'Next from here'
                : 'Next on ${jammieDayName(board.day, now)}',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              children: [
                for (final trip in board.trips.take(4))
                  DepartureRow(
                    trip: trip,
                    now: now,
                    onTap: () =>
                        openRoute(context, trip.route, store, trip: trip),
                  ),
              ],
            ),
          ),
        ],
        if (routes.isNotEmpty) ...[
          _heading('Routes that stop here', first: next == null),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              children: [
                for (final route in routes)
                  RidgeRow(
                    leading: ShuttleRouteBadge(route.number),
                    title: route.name,
                    onTap: () => openRoute(context, route, store),
                  ),
              ],
            ),
          ),
        ],
        Padding(
          padding: _sides.copyWith(top: RidgeSpace.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  if (!stop.landmark)
                    stop.locationNote ?? 'Look for the sign with your route.',
                  if (next != null)
                    'These are UCT’s timetable times. Buses can run late.',
                ].join(' '),
                style: context.type.meta,
              ),
              RidgeButton(
                label: 'See this stop on UCT’s site',
                variant: RidgeButtonStyle.quiet,
                small: true,
                onPressed: () => openLink(
                  context,
                  stop.sourceUrl ?? OfficialPage.shuttleRoutes.address,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _heading(String text, {bool first = false}) => Padding(
    padding: _sides,
    child: RidgeSection(text, first: first),
  );
}
