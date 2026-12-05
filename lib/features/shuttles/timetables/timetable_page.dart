import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../app/campus_store.dart';
import '../../../core/campus_clock.dart';
import '../../../data/shuttles/shuttle_departures.dart';
import '../../../data/shuttles/shuttle_timetable.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/common.dart';
import '../../../ui/ridge_date_picker.dart';
import '../../../ui/ridge_refresh.dart';
import '../../../ui/ridge_select.dart';
import '../shuttle_components.dart';
import '../shuttle_live.dart';
import 'full_table_page.dart';
import 'timetable_departures.dart';

class TimetablePage extends StatefulWidget {
  const TimetablePage({super.key, required this.route, required this.store});

  final ShuttleRoute route;
  final CampusStore store;

  @override
  State<TimetablePage> createState() => _TimetablePageState();
}

class _TimetablePageState extends State<TimetablePage> with ShuttleLive {
  late String? boarding = widget.store.boardingStop(widget.route.id);
  DateTime? selectedDay;
  String? tableGid;
  bool? holidayOverride;
  bool wholeDay = false;

  ShuttleRoute get route =>
      widget.store.routes.where((r) => r.id == widget.route.id).firstOrNull ??
      widget.route;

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
    if (date != null && mounted) {
      setState(() {
        selectedDay = shuttleDay(date);
        tableGid = null;
        holidayOverride = null;
      });
    }
  }

  void selectStop(String stop) {
    setState(() => boarding = stop);
    unawaited(widget.store.setBoardingStop(route.id, stop));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final now = ClockScope.now(context);
      final day = selectedDay ?? shuttleDay(now);
      final today = shuttleDay(day) == shuttleDay(now);
      final holiday = holidayOverride ?? isShuttleHoliday(day);
      final stops = shuttleBoardingStops(route);
      final stop = stops.contains(boarding) ? boarding! : stops.first;
      final override = route.tabs.any((t) => t.gid == tableGid)
          ? tableGid
          : null;
      final tables = route.tabs
          .where(
            (t) => override != null
                ? t.gid == override
                : timetableRunsOn(t.label, day, holiday: holiday),
          )
          .toList();
      final departures = shuttleDepartures(
        route: route,
        stop: stop,
        day: day,
        holiday: holiday,
        tableGid: override,
      );
      final upcoming = departures
          .where((d) => !today || !d.at.isBefore(shuttleMinute(now)))
          .toList();
      final period = ShuttleServicePeriod.parse(route.notice);
      final outsidePeriod = period != null && !period.contains(day);
      final next = outsidePeriod || upcoming.isEmpty ? null : upcoming.first;
      final visible = wholeDay ? departures : upcoming;
      return Scaffold(
        appBar: AppBar(
          title: Text(route.name),
          actions: [FavoriteButton(store: widget.store, id: route.favoriteId)],
        ),
        body: RidgeRefresh(
          onRefresh: () => refresh(force: true),
          refreshing: refreshing,
          refreshLabel: 'Refreshing Jammie',
          child: _ShuttleBody(
            children: [
              ShuttleRouteHeading(
                number: route.number,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Departure board',
                      style: RidgeType.display(29, color: context.rc.ink),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'UCT Shuttle · Cape Town time',
                      style: TextStyle(color: context.rc.ink2, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _SyncStatus(
                refreshing: refreshing,
                label: shuttleFreshness(route.checkedAt, now),
                error: refreshError,
                onRefresh: () => refresh(force: true),
              ),
              const SizedBox(height: 20),
              RidgeSelect<String>(
                label: 'Boarding at',
                sheetTitle: 'Boarding stop',
                icon: Icons.place_outlined,
                value: stop,
                options: [
                  for (final s in stops) RidgeOption(s, shuttleStopName(s)),
                ],
                onChanged: selectStop,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.calendar_today_outlined, size: 16),
                    label: Text(
                      today
                          ? 'Today · ${campusDays[day.weekday - 1]}'
                          : '${campusDays[day.weekday - 1]} · ${shortDate(day)}',
                    ),
                    onPressed: () => pickDate(now),
                  ),
                  if (!today)
                    ActionChip(
                      label: const Text('Back to today'),
                      onPressed: () => setState(() {
                        selectedDay = null;
                        tableGid = null;
                        holidayOverride = null;
                      }),
                    ),
                  FilterChip(
                    label: const Text('Public holiday'),
                    selected: holiday,
                    onSelected: (value) => setState(() {
                      holidayOverride = value;
                      tableGid = null;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (outsidePeriod)
                ShuttleBoardNote(
                  icon: Icons.event_busy_outlined,
                  text:
                      'Outside the published service period (${shortDate(period.start)} – ${shortDate(period.end)}). Confirm with UCT before travelling, even if this sheet was just updated.',
                  warning: true,
                ),
              if (override != null)
                const ShuttleBoardNote(
                  icon: Icons.tune_rounded,
                  text: 'You’re viewing a manually selected timetable. Check that it applies to your travel date.',
                ),
              if (next != null)
                NextShuttleDeparture(
                  departure: next,
                  now: now,
                  today: today,
                  route: route,
                  onCopy: () async {
                    await Clipboard.setData(
                      ClipboardData(
                        text:
                            'UCT Shuttle · Route ${route.number} ${route.name}\n${shortDate(day)} · ${next.time} SAST\nBoard at ${shuttleStopName(stop)}\n${next.pattern}\nScheduled departure · arrive 10 minutes early\n${route.sourceUrl}',
                      ),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Trip copied. Ready to paste into a message.',
                          ),
                        ),
                      );
                    }
                  },
                )
              else
                ShuttleCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        outsidePeriod
                            ? Icons.event_busy_outlined
                            : Icons.nights_stay_outlined,
                        color: context.rc.ink2,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        outsidePeriod
                            ? 'Check the current service dates'
                            : tables.isEmpty
                            ? 'No published service for this day'
                            : departures.isEmpty
                            ? 'No departures from this stop'
                            : 'That’s the last departure for today',
                        style: RidgeType.display(24, color: context.rc.ink),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        outsidePeriod
                            ? 'The saved times are below for reference.'
                            : tables.isEmpty
                            ? 'Try another date or check UCT’s service updates.'
                            : departures.isEmpty
                            ? 'Choose another boarding stop or check the full timetable.'
                            : 'Plan another day, or view all of today’s times below.',
                        style: TextStyle(color: context.rc.ink2, height: 1.5),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
              Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Departures',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  TextButton(
                    onPressed: () => setState(() => wholeDay = !wholeDay),
                    child: Text(wholeDay ? 'Upcoming only' : 'Show whole day'),
                  ),
                ],
              ),
              Text(
                '${shuttleStopName(stop)} · ${shortDate(day)} · SAST',
                style: TextStyle(fontSize: 12.5, color: context.rc.ink2),
              ),
              const SizedBox(height: 12),
              if (visible.isNotEmpty)
                ShuttleCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final entry in visible.indexed) ...[
                        if (entry.$1 > 0)
                          Divider(
                            height: 1,
                            indent: 16,
                            endIndent: 16,
                            color: context.rc.line,
                          ),
                        ShuttleDepartureRow(
                          departure: entry.$2,
                          past:
                              today && entry.$2.at.isBefore(shuttleMinute(now)),
                          highlighted:
                              !outsidePeriod && identical(entry.$2, next),
                          onTap: () => showPattern(entry.$2, stop),
                        ),
                      ],
                    ],
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    'No ${wholeDay ? '' : 'upcoming '}departures to show.',
                    style: TextStyle(color: context.rc.ink2),
                  ),
                ),
              const SizedBox(height: 22),
              ShuttleTravelNote(),
              const SizedBox(height: 18),
              ShuttleCard(
                padding: EdgeInsets.zero,
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  leading: const Icon(Icons.info_outline_rounded, size: 20),
                  title: const Text(
                    'Service notes & timetable',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (route.notice.isNotEmpty)
                      Text(
                        route.notice,
                        style: TextStyle(
                          color: context.rc.ink2,
                          fontSize: 12.5,
                          height: 1.6,
                        ),
                      ),
                    ...tables
                        .expand((t) => t.notes)
                        .toSet()
                        .map(
                          (n) => Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              n,
                              style: TextStyle(
                                color: context.rc.ink2,
                                fontSize: 12.5,
                                height: 1.6,
                              ),
                            ),
                          ),
                        ),
                    const SizedBox(height: 16),
                    RidgeSelect<String>(
                      label: 'Timetable selection',
                      icon: Icons.table_chart_outlined,
                      value: override ?? '',
                      options: [
                        const RidgeOption('', 'Automatic for travel date'),
                        for (final tab in route.tabs)
                          RidgeOption(tab.gid, tab.label),
                      ],
                      onChanged: (value) =>
                          setState(() => tableGid = value == '' ? null : value),
                    ),
                    const SizedBox(height: 8),
                    ...((tables.isEmpty ? route.tabs : tables).map(
                      (t) => TextButton.icon(
                        icon: const Icon(Icons.table_chart_outlined, size: 17),
                        label: Text('Full table · ${t.label}'),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => FullTablePage(table: t),
                          ),
                        ),
                      ),
                    )),
                    Text(
                      'Recurring South African public holidays are selected automatically. Use the holiday control for one-off changes. Overnight times appear on the calendar day printed in the source; check the notes for service-day exceptions.',
                      style: TextStyle(
                        color: context.rc.ink2,
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () => openLink(context, route.sourceUrl),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: const Text('View UCT’s published source'),
              ),
              TextButton(
                onPressed: () => openLink(context, shuttleWebsite),
                child: const Text('Route maps & service updates'),
              ),
              const SizedBox(height: 4),
              Text(
                'Published timetable · auto-refreshes every 5 minutes\nScheduled departures, not live vehicle arrivals.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: context.rc.ink2,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  void showPattern(ShuttleDeparture departure, String stop) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .75,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${departure.time} · route stops',
                    style: RidgeType.display(28, color: context.rc.ink),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Published stop order for this departure. Tap a stop to change your boarding point.',
                    style: TextStyle(color: context.rc.ink2, height: 1.5),
                  ),
                  const SizedBox(height: 16),
                  ...departure.section.stopColumns.map((c) {
                    final s = departure.section.stopLabel(c);
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        s == stop
                            ? Icons.trip_origin_rounded
                            : Icons.circle_outlined,
                        color: s == stop ? context.rc.fynbos : context.rc.ink3,
                        size: 20,
                      ),
                      title: Text(shuttleStopName(s)),
                      trailing: s == stop
                          ? const Text('Board here')
                          : const Icon(Icons.chevron_right_rounded),
                      onTap: () {
                        selectStop(s);
                        Navigator.pop(context);
                      },
                    );
                  }),
                  const SizedBox(height: 12),
                  Text(
                    departure.table.label,
                    style: TextStyle(color: context.rc.ink2, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _SyncStatus extends StatelessWidget {
  const _SyncStatus({
    required this.refreshing,
    required this.label,
    required this.onRefresh,
    this.error,
  });

  final bool refreshing;
  final String label;
  final String? error;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Icon(
            error != null ? Icons.cloud_off_outlined : Icons.sync_rounded,
            size: 16,
            color: error != null ? context.rc.amber : context.rc.fynbos,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              refreshing ? 'Checking UCT’s timetables…' : label,
              style: TextStyle(fontSize: 12.5, color: context.rc.ink2),
            ),
          ),
          IconButton(
            onPressed: refreshing ? null : onRefresh,
            tooltip: 'Refresh timetable',
            icon: const Icon(Icons.refresh_rounded, size: 20),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            error!,
            style: TextStyle(
              color: context.rc.ink2,
              fontSize: 12.5,
              height: 1.5,
            ),
          ),
        ),
    ],
  );
}

class _ShuttleBody extends StatelessWidget {
  const _ShuttleBody({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
    children: [
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ],
  );
}
