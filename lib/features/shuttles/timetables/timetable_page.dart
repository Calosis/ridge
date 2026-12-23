import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../app/campus_store.dart';
import '../../../core/campus_clock.dart';
import '../../../data/live/official_pages.dart';
import '../../../data/shuttles/shuttle_departures.dart';
import '../../../data/shuttles/shuttle_editions.dart';
import '../../../data/shuttles/shuttle_journeys.dart' show shuttleStopId;
import '../../../data/shuttles/shuttle_stops.dart' show shuttlePlaceName;
import '../../../data/shuttles/shuttle_timetable.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/common.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_date_picker.dart';
import '../../../ui/ridge_select.dart';
import '../jammie_advice.dart';
import '../jammie_maps_page.dart';
import '../jammie_notes.dart';
import '../next_jammie.dart';
import '../shuttle_components.dart';
import '../shuttle_live.dart';
import 'full_table_page.dart';
import 'timetable_choice.dart';
import 'timetable_departures.dart';

/// One route. The painted header holds the next bus from the student's stop;
/// under it are the line that bus runs and every time that day.
class TimetablePage extends StatefulWidget {
  const TimetablePage({
    super.key,
    required this.route,
    required this.store,
    this.trip,
    this.stopId,
    this.at,
  });

  final ShuttleRoute route;
  final CampusStore store;

  /// The departure the student tapped to get here.
  final JammieTrip? trip;

  /// Where to board, when it is not the student's own stop.
  final String? stopId;

  /// The departure to show first, when there is no [trip] to go by.
  final DateTime? at;

  @override
  State<TimetablePage> createState() => _TimetablePageState();
}

enum _Day { today, tomorrow, other }

class _TimetablePageState extends State<TimetablePage> with ShuttleLive {
  late String? boarding =
      widget.trip?.stopId ??
      widget.stopId ??
      jammieStopOn(widget.store, widget.route);

  /// Null follows today, including past midnight.
  DateTime? selectedDay;
  String? tableGid;
  bool? holidayOverride;

  /// The trip being looked at. Null follows the next one.
  late DateTime? picked = widget.trip?.at ?? widget.at;

  /// Which way the bus is headed, when this stop has buses both ways. Null
  /// follows the picked trip, or the next one.
  JammieDirection? heading;
  bool _opened = false;

  ShuttleRoute get route =>
      widget.store.routes.where((r) => r.id == widget.route.id).firstOrNull ??
      widget.route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_opened) return;

    _opened = true;
    if (picked case final at?
        when shuttleDay(at) != shuttleDay(ClockScope.now(context))) {
      selectedDay = shuttleDay(at);
    }
  }

  @override
  Future<void> updateTimetables({bool force = false}) async {
    final before = route;
    Future<void> check(ShuttleRoute current) async {
      if (force ||
          current.checkedAt == null ||
          DateTime.now().difference(current.checkedAt!) >=
              const Duration(minutes: 5)) {
        await widget.store.refreshRoute(
          current,
          discoverTabs:
              force || widget.store.shouldDiscoverShuttleTabs(current),
          asked: force,
        );
      }
    }

    await Future.wait([
      check(before),
      () async {
        await widget.store.content.refresh(force: force);
        await widget.store.refreshShuttleCatalogue();
      }(),
    ]);
    if (!mounted) return;
    if (route.sourceUrl != before.sourceUrl) await check(route);
  }

  Future<void> pickDate(DateTime now) async {
    final date = await showScheduleDatePicker(
      context: context,
      initialDate: selectedDay ?? shuttleDay(now),
      today: now,
      confirmLabel: 'Set date',
      firstDate: shuttleDay(now),
      lastDate: shuttleDay(now).add(const Duration(days: 60)),
    );
    if (date != null && mounted) useDay(shuttleDay(date), now);
  }

  void useDay(DateTime day, DateTime now) => setState(() {
    selectedDay = day == shuttleDay(now) ? null : day;
    tableGid = null;
    holidayOverride = null;
    picked = null;
  });

  void useHeading(int index, List<JammieDirection> directions) => setState(() {
    heading = directions[index];
    picked = null;
  });

  void selectStop(String stop, {DateTime? at}) {
    setState(() {
      boarding = stop;
      picked = at;
      heading = null;
    });
    unawaited(setJammieStop(widget.store, stop));
  }

  void openPdf(ShuttleRoute pdf) => unawaited(
    openLink(
      context,
      pdf.sourceUrl,
      title: '${jammieRouteNames([pdf])}: ${pdf.name}',
    ),
  );

  Future<void> copyTrip(JammieTrip trip, DateTime now) async {
    final early = jammieEarly(widget.store, now);
    final dates = jammieSheetDates(trip.route, trip.at);
    await Clipboard.setData(
      ClipboardData(
        text:
            'Jammie · Route ${route.number} ${route.name}\n'
            '${shortDate(trip.at)} · ${trip.time}\n'
            'Board at ${shuttleStopName(trip.stopId)}\n'
            '${trip.departure.pattern}\n'
            '${early == null ? '' : '${jammieBeBy(trip.at, early)}\n'}'
            '${dates == null || dates.contains(trip.at) ? '' : 'From UCT’s timetable for ${jammieDateRange(dates)}\n'}'
            'This is UCT’s timetable time. Buses can run late.\n'
            '${trip.route.sourceUrl}',
      ),
    );
    if (mounted) {
      showRidgeToast(context, 'Trip copied', icon: PhosphorIconsRegular.copy);
    }
  }

  @override
  Widget build(BuildContext context) => JammieAdviceScope(
    store: widget.store,
    child: ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) => _page(context, ClockScope.now(context)),
    ),
  );

  Widget _page(BuildContext context, DateTime now) {
    final route = this.route;
    final paint = jammiePaint(context, route.number);
    final thisDay = shuttleDay(now);
    final day = selectedDay ?? thisDay;
    final today = day == thisDay;
    final tomorrow = thisDay.add(const Duration(days: 1));
    final holiday =
        holidayOverride ??
        jammieHoliday(day, JammieAdviceScope.holidays(context));
    // The timetable that counts on this day, which can be another one tomorrow.
    final dated = route.on(day);
    final stops = jammieStopsOn(route);
    final stop = stops.contains(boarding)
        ? boarding!
        : jammieStopsOn(dated).firstOrNull ?? stops.firstOrNull ?? '';
    final stopName = shuttleStopName(stop);
    final override = dated.tabs.any((table) => table.gid == tableGid)
        ? tableGid
        : null;
    final tables = [
      for (final table in dated.tabs)
        if (override != null
            ? table.gid == override
            : timetableRunsOn(table.label, day, holiday: holiday))
          table,
    ];
    final period = jammieSheetDates(route, day);
    final outside = !jammieRunsInPeriod(route, day);
    final unread = dated.isPdf && dated.tabs.isEmpty;

    bool toCome(JammieTrip trip) =>
        !today || !trip.at.isBefore(shuttleMinute(now));
    final all = jammieTrips(
      route,
      stop,
      day,
      holiday: holiday,
      tableGid: override,
    );
    final directions = jammieDirections(all);
    final soonest =
        all.where((trip) => trip.at == picked).firstOrNull ??
        all.where(toCome).firstOrNull;
    var toward = directions.indexWhere(
      (way) => heading != null && way.destination == heading!.destination,
    );
    if (toward < 0) {
      toward = directions
          .indexWhere((way) => way.trips.contains(soonest))
          .clamp(0, 1 << 20);
    }
    final trips = directions.elementAtOrNull(toward)?.trips ?? const [];
    final next = outside ? null : trips.where(toCome).firstOrNull;
    final selected =
        trips.where((trip) => trip.at == picked && toCome(trip)).firstOrNull ??
        next;
    final dayLabel =
        '${campusDays[day.weekday - 1]} ${day.day} ${campusMonths[day.month - 1]}';

    return RidgePage(
      title: route.name,
      subtitle:
          'Route ${route.number.replaceAll(' ', '')} · '
          '${refreshing ? 'Checking for changes' : shuttleFreshness(dated.checkedAt, now)}',
      paint: paint,
      seed: route.number,
      maxWidth: RidgeSpace.maxWide,
      header: outside || selected == null
          ? null
          : routeAnswer(
              context,
              trip: selected,
              now: now,
              paint: paint,
              when: holiday
                  ? '$dayLabel, public holiday times'
                  : today
                  ? null
                  : dayLabel,
            ),
      actions: [
        JammieAction(
          icon: PhosphorIconsRegular.arrowsClockwise,
          label: 'Refresh timetable',
          paint: paint,
          onTap: () => refresh(force: true),
        ),
        JammieAction(
          icon: widget.store.isFavorite(route.favoriteId)
              ? PhosphorIconsFill.bookmarkSimple
              : PhosphorIconsRegular.bookmarkSimple,
          label: widget.store.isFavorite(route.favoriteId)
              ? 'Remove from saved'
              : 'Save',
          paint: paint,
          onTap: () {
            HapticFeedback.selectionClick();
            unawaited(widget.store.toggleFavorite(route.favoriteId));
          },
        ),
      ],
      onRefresh: () => refresh(force: true),
      refreshing: refreshing && refreshAsked,
      refreshLabel: 'Refreshing Jammie',
      children: [
        Padding(
          padding: const EdgeInsets.only(
            top: RidgeSpace.s,
            bottom: RidgeSpace.m,
          ),
          child: RidgeChipBar<_Day>(
            leading: [
              if (stops.isNotEmpty)
                RidgeSelect<String>(
                  label: 'Boarding at',
                  sheetTitle: 'Your stop on this route',
                  icon: PhosphorIconsFill.mapPin,
                  compact: true,
                  value: stop,
                  options: [
                    for (final id in stops)
                      RidgeOption(id, shuttleStopName(id)),
                  ],
                  onChanged: selectStop,
                ),
            ],
            value: today
                ? _Day.today
                : day == tomorrow
                ? _Day.tomorrow
                : _Day.other,
            values: {
              _Day.today: 'Today',
              _Day.tomorrow: 'Tomorrow',
              _Day.other: today || day == tomorrow
                  ? 'Pick a date'
                  : '${campusDays[day.weekday - 1].substring(0, 3)} ${day.day} '
                        '${campusMonths[day.month - 1].substring(0, 3)}',
            },
            onChanged: (value) => switch (value) {
              _Day.today => useDay(thisDay, now),
              _Day.tomorrow => useDay(tomorrow, now),
              _Day.other => pickDate(now),
            },
          ),
        ),
        if (directions.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.m),
            child: _Directions(
              labels: _ways(directions),
              value: toward,
              onChanged: (index) => useHeading(index, directions),
            ),
          ),
        if (outside)
          Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.m),
            child: unread
                ? RidgeNote(
                    'Ridge can’t show the times for '
                    '${jammieDateRange(dated.dates!)} here.',
                    title: 'The times are in UCT’s PDF',
                    tone: RidgeTone.caution,
                    action: 'Open the PDF',
                    onAction: () => openPdf(dated),
                  )
                : RidgeNote(
                    'They’re for ${jammieDateRange(period!)}. Check with UCT '
                    'before you travel.',
                    title: 'These times are for other dates',
                    tone: RidgeTone.caution,
                    action: 'See UCT’s service updates',
                    onAction: () =>
                        openLink(context, OfficialPage.shuttleRoutes.address),
                  ),
          )
        else if (selected == null)
          _NoDepartures(
            stop: stopName,
            day: today ? 'today' : 'on $dayLabel',
            tables: dated.tabs.map((table) => table.label).join(', '),
            state: tables.isEmpty
                ? holiday && dated.tabs.isNotEmpty
                      ? _Nothing.unsaid
                      : _Nothing.service
                : all.isEmpty
                ? _Nothing.stop
                : _Nothing.left,
            onTomorrow: today ? () => useDay(tomorrow, now) : null,
          ),
        RidgeColumns(
          flow: true,
          maxColumns: 2,
          minWidth: jammieColumn,
          gap: RidgeSpace.xl,
          runGap: 0,
          children: [
            if (selected != null)
              _TripLine(
                trip: selected,
                paint: paint,
                onStop: selectStop,
                onCopy: () => copyTrip(selected, now),
              ),
            if (trips.isNotEmpty)
              _column([
                RidgeSection(
                  'From $stopName',
                  first: selected != null && jammieSideBySide(context),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: RidgeSpace.m),
                  child: Text(
                    [
                      dayLabel,
                      if (holiday) 'public holiday',
                      if (tables.isNotEmpty)
                        '${tables.map((table) => table.label).join(', ')} timetable',
                    ].join(' · '),
                    style: context.type.meta,
                  ),
                ),
                HourPoster(
                  key: ValueKey((stop, day, toward, override)),
                  trips: trips,
                  paint: paint,
                  now: today ? now : null,
                  next: next,
                  selected: selected,
                  onSelect: (trip) => setState(() => picked = trip.at),
                ),
              ]),
            _column([
              const RidgeSection('The timetable'),
              const SizedBox(height: 6),
              RidgeGroup(
                inset: RidgeSpace.l,
                children: [
                  for (final table in tables.isEmpty ? dated.tabs : tables)
                    RidgeRow(
                      title: 'Full timetable',
                      subtitle: table.label,
                      onTap: () => RidgeListDetail.open(
                        context,
                        FullTablePage(
                          table: table,
                          route: dated,
                          stopId: stop,
                          day: tables.isEmpty ? null : day,
                        ),
                      ),
                    ),
                  if (dated.tabs.isNotEmpty)
                    RidgeRow(
                      title: 'Timetable for this day',
                      subtitle: override != null
                          ? 'You chose ${tables.single.label}. Check that '
                                'it’s right for this day.'
                          : holiday
                          ? 'Automatic, public holiday'
                          : 'Automatic',
                      onTap: () => showTimetableChoice(
                        context,
                        day: dayLabel,
                        tables: dated.tabs,
                        selected: override,
                        holiday: holiday,
                        onHoliday: (value) => setState(() {
                          holidayOverride = value;
                          tableGid = null;
                          picked = null;
                        }),
                        onTable: (gid) => setState(() {
                          tableGid = gid;
                          picked = null;
                        }),
                      ),
                    ),
                  if (jammieMapFor(JammieAdviceScope.maps(context), route)
                      case final map?)
                    RidgeRow(
                      title: 'Route map',
                      onTap: () => openLink(
                        context,
                        '${map.link}',
                        title: 'Map of ${map.title}',
                      ),
                    )
                  else
                    RidgeRow(
                      title: 'Route maps',
                      onTap: () => JammieMapsPage.open(context, widget.store),
                    ),
                  if (dated.isPdf)
                    RidgeRow(
                      title: 'UCT’s PDF',
                      subtitle: unread
                          ? 'For ${jammieDateRange(dated.dates!)}'
                          : 'These times are from it, for '
                                '${jammieDateRange(dated.dates!)}',
                      onTap: () => openPdf(dated),
                    )
                  else
                    RidgeRow(
                      title: 'UCT’s timetable',
                      external: true,
                      onTap: () => openLink(context, dated.sourceUrl),
                    ),
                ],
              ),
            ]),
            if (_notes(dated, tables) case final notes when notes.isNotEmpty)
              _column([
                const RidgeSection('UCT’s notes'),
                JammieNoteCard(notes),
              ]),
            JammieNotes(store: widget.store, route: route.name),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: RidgeSpace.xl),
          child: Text(
            'These are UCT’s timetable times. Buses can run late.',
            style: context.type.meta,
          ),
        ),
      ],
    );
  }

  Widget _column(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  );

  List<String> _ways(List<JammieDirection> directions) => [
    for (final way in directions)
      way.destination == null ? 'End not listed' : 'To ${way.destination}',
  ];

  List<String> _notes(ShuttleRoute route, List<Timetable> tables) => {
    if (route.notice.isNotEmpty) route.notice,
    for (final note in tables.expand((table) => table.notes))
      if (!_heading.hasMatch(note)) note,
  }.toList();

  /// A line that only heads the next part of UCT's sheet. The directions on
  /// this page already say it.
  static final _heading = RegExp(
    r'^(outbound|inbound|outward|return)( (trips?|journeys?|service))?$',
    caseSensitive: false,
  );
}

/// The next bus, as the body of the painted header: when, how long, and from
/// where to where. It folds away with the title.
PreferredSizeWidget routeAnswer(
  BuildContext context, {
  required JammieTrip trip,
  required DateTime now,
  required RidgePaint paint,
  String? when,
}) {
  final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
  final width =
      MediaQuery.sizeOf(context).width -
      ridgeGutters(context, max: RidgeSpace.maxWide).horizontal;
  final from = shuttleStopName(trip.stopId);
  final way = trip.destination == null
      ? 'From $from. UCT gives no times after it'
      : 'From $from to ${trip.destination}';
  final detail = [
    ?when,
    jammieBeThere(trip.at, now, early: JammieAdviceScope.early(context)),
  ].join(' · ');
  final lead = context.type.lead.copyWith(color: paint.onSolid);
  final meta = context.type.meta.copyWith(color: paint.onSolid2);
  double measure(String text, TextStyle style, double width) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: 3,
    )..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  // With little height the words go beside the time instead of under it.
  final beside = context.window.short && width >= 560;
  final size = beside ? 44.0 : 62.0;
  // The countdown stays by the time instead of drifting to the far edge.
  final figureWidth = beside
      ? 250.0
      : width > 420
      ? math.min(width, scaler.scale(290))
      : width;
  final wordsWidth = beside ? width - figureWidth - RidgeSpace.xl : width;
  final figureHeight = scaler.scale(size) * 1.05;
  final wordsHeight =
      measure(way, lead, wordsWidth) + 2 + measure(detail, meta, wordsWidth);
  final figure = SizedBox(
    width: figureWidth,
    height: figureHeight,
    child: DepartureFigure(trip: trip, now: now, paint: paint, size: size),
  );
  final words = Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(way, maxLines: 3, style: lead),
      const SizedBox(height: 2),
      Text(detail, maxLines: 3, style: meta),
    ],
  );
  return PreferredSize(
    preferredSize: Size.fromHeight(
      beside
          ? (8 + math.max(figureHeight, wordsHeight) + 8).ceilToDouble()
          : (16 + figureHeight + 8 + wordsHeight + 14).ceilToDouble(),
    ),
    child: MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: beside
          ? Row(
              children: [
                figure,
                const SizedBox(width: RidgeSpace.xl),
                Expanded(child: words),
              ],
            )
          : Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [figure, const SizedBox(height: 8), words],
              ),
            ),
    ),
  );
}

/// Which way the bus is going. Two short names share a segmented control;
/// longer ones, or large text, get a row of chips so that no name shrinks.
class _Directions extends StatelessWidget {
  const _Directions({
    required this.labels,
    required this.value,
    required this.onChanged,
  });

  final List<String> labels;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final values = {for (final (index, name) in labels.indexed) index: name};
    final width =
        MediaQuery.sizeOf(context).width -
        ridgeGutters(context, max: RidgeSpace.maxWide).horizontal;
    bool fits(String name) {
      final painter = TextPainter(
        text: TextSpan(text: name, style: context.type.label),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final needed = painter.width + 28;
      painter.dispose();
      return needed <= math.min(width, 560) / 2;
    }

    if (labels.length > 2 || !labels.every(fits)) {
      return RidgeChipBar<int>(
        value: value,
        values: values,
        onChanged: onChanged,
      );
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: RidgeSegment<int>(
          value: value,
          values: values,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

/// The chosen trip, stop by stop. Touching a stop moves the student there.
class _TripLine extends StatelessWidget {
  const _TripLine({
    required this.trip,
    required this.paint,
    required this.onStop,
    required this.onCopy,
  });

  final JammieTrip trip;
  final RidgePaint paint;
  final void Function(String stop, {DateTime? at}) onStop;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final calls = trip.calls;
    final board = trip.boardIndex;
    final timed = {for (final call in calls) call.stopId};
    final section = trip.departure.section;
    final column = trip.departure.column;
    final row = section.rows.firstWhere(
      (row) => row.length > column && row[column].padLeft(5, '0') == trip.time,
    );
    final untimed = {
      for (final index in section.stopColumns)
        if (index >= row.length || !isDeparture(row[index]))
          shuttleStopId(section.headers[index]),
    }.difference(timed).difference(trip.goesOnTo);
    return RidgeCard(
      padding: const EdgeInsets.fromLTRB(12, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TransitLine(
            key: ValueKey((trip.route.id, trip.stopId)),
            paint: paint,
            stops: [
              for (final (index, call) in calls.indexed)
                LineStop(
                  name: call.name,
                  time: call.time,
                  mark: index == board,
                  end: index == calls.length - 1 && trip.goesOnTo.isEmpty,
                  ahead: index >= board,
                  note: index == board ? 'Your stop' : null,
                  tapLabel: '${call.time}, ${call.name}. Board here instead',
                  onTap: index == board
                      ? null
                      : () => onStop(call.stopId, at: call.at),
                ),
              if (shuttlePlaceName(trip.goesOnTo) case final name?)
                LineStop(
                  name: name,
                  end: true,
                  note: jammieUntimed(trip.goesOnTo, trip.nextRound),
                ),
            ],
          ),
          if (untimed.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
              child: Text(
                'UCT lists no time for '
                '${untimed.map(shuttleStopName).join(', ')} on this trip.',
                style: context.type.meta,
              ),
            ),
          Divider(height: 9, color: context.rc.line.withValues(alpha: .7)),
          RidgeButton(
            label: 'Copy trip',
            icon: PhosphorIconsRegular.copy,
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: onCopy,
          ),
        ],
      ),
    );
  }
}

enum _Nothing { service, unsaid, stop, left }

class _NoDepartures extends StatelessWidget {
  const _NoDepartures({
    required this.stop,
    required this.day,
    required this.tables,
    required this.state,
    required this.onTomorrow,
  });

  final String stop;
  final String day;

  /// The days in the words of the timetable.
  final String tables;
  final _Nothing state;
  final VoidCallback? onTomorrow;

  @override
  Widget build(BuildContext context) => RidgeCard(
    child: RidgeEmpty(
      compact: true,
      title: switch (state) {
        _Nothing.service => 'No times for this day',
        _Nothing.unsaid => 'UCT doesn’t say if it runs',
        _Nothing.stop => 'No times from this stop',
        _Nothing.left => 'Today’s last bus has gone',
      },
      message: switch (state) {
        _Nothing.service =>
          'UCT has no times for this route $day. Pick another date.',
        _Nothing.unsaid =>
          'UCT’s timetable is for $tables. It doesn’t mention public holidays.',
        _Nothing.stop =>
          'UCT has no times from $stop $day. Try another stop or date.',
        _Nothing.left => 'Today’s times are below.',
      },
      action: onTomorrow == null
          ? null
          : RidgeButton(
              label: 'See tomorrow',
              variant: RidgeButtonStyle.tonal,
              small: true,
              onPressed: onTomorrow,
            ),
    ),
  );
}
