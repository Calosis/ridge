import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../core/course_names.dart';
import '../../core/home_widgets/coursework_feed.dart';
import '../../data/campus/campus_weather.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/campus_info/academic_dates.dart';
import '../../data/campus_info/library_hours.dart';
import '../../data/live/live.dart';
import '../../data/portal/student_models.dart';
import '../../data/schedule/campus_briefing.dart';
import '../../data/shuttles/shuttle_departures.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../mail/mail_glance.dart';
import '../personal/personal_sheets.dart';
import '../shuttles/jammie_notes.dart';
import '../shuttles/next_jammie.dart';
import 'pins/today_pins.dart';
import 'tiles/tile_frame.dart';
import 'today_alert.dart';
import 'today_arrange.dart';
import 'today_arrangement.dart';
import 'today_day.dart';
import 'today_facts.dart';
import 'today_libraries.dart';
import 'today_moment.dart';
import 'today_plan.dart';
import 'today_tiles.dart';
import 'today_visitor.dart';

/// Everything under the mountain: the day, the pins and the tiles.
class TodayBody extends StatefulWidget {
  const TodayBody({
    super.key,
    required this.store,
    required this.briefing,
    required this.onNavigate,
    required this.onSignIn,
    required this.onShuttle,
    required this.onRetry,
    this.onEvent,
    this.onWeek,
    this.weather,
    this.restoring = false,
  });

  final CampusStore store;
  final CampusBriefing briefing;
  final ValueChanged<int> onNavigate;
  final VoidCallback onSignIn;
  final VoidCallback onShuttle;
  final VoidCallback onRetry;
  final ValueChanged<StudentEvent>? onEvent;
  final VoidCallback? onWeek;
  final CampusWeatherController? weather;
  final bool restoring;

  @override
  State<TodayBody> createState() => TodayBodyState();
}

class TodayBodyState extends State<TodayBody> {
  /// Saved copies and quick answers arrive in this time after opening. Until
  /// then a tile may still find its place.
  static const _arriving = Duration(seconds: 4);

  /// The narrowest column of tiles, and what is free between two of them.
  static const _column = 290.0, _gutter = RidgeSpace.xl;

  late Listenable _changes;
  late final AppLifecycleListener _app;
  late DateTime _opened;
  bool _touched = false;
  bool _visible = false;

  /// The tiles as they stand, so that they stay there.
  List<TodayTile>? _standing;
  List<LiveFeed> _shown = const [];

  CampusStore get store => widget.store;
  LiveData get live => store.live;
  TodayArrangement get _arrangement => TodayArrangement.of(store);

  @override
  void initState() {
    super.initState();
    _opened = DateTime.now();
    _listen();
    _app = AppLifecycleListener(onResume: _enter, onHide: _leave);
    // From here on it notices when somebody else signs in, and removes what UCT
    // had sent for the student before.
    final _ = store.card;
  }

  void _listen() => _changes = Listenable.merge([
    widget.briefing,
    ?widget.weather,
    store,
    store.studentPortal,
    store.content,
    store.examSync,
    store.examWatch.start,
    store.personal,
    store.notices,
    store.study.focus,
    CourseNames.instance,
    CourseworkFeed.instance,
    MailGlance.of(store.studentPortal),
    _arrangement,
    TodayShelf.of(store),
    store.startList,
    live.libraryHours,
    live.events,
    live.terms,
    live.academicDays,
    live.feed(gymSource),
    live.feed(publicHolidays),
    live.feed(jammieAdvice),
  ]);

  @override
  void didUpdateWidget(TodayBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != store ||
        oldWidget.briefing != widget.briefing ||
        oldWidget.weather != widget.weather) {
      _listen();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The shell stops the tickers of a tab that is not in front.
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    visible ? _enter() : _leave();
  }

  /// Somebody is about to look: ask for what has aged, and find the best order.
  void _enter() {
    arrangeAgain();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_visible) return;
      final feeds = <LiveFeed>[
        live.terms,
        live.academicDays,
        // The Jammie runs another timetable on a public holiday.
        live.feed(publicHolidays),
        if (_arrangement.shows(TodayTile.libraries)) live.libraryHours,
        if (_arrangement.shows(TodayTile.dates)) live.events,
        if (_arrangement.shows(TodayTile.libraries)) live.feed(gymSource),
        // Only once Ridge's own times no longer cover today.
        if (_arrangement.shows(TodayTile.jammie) && _jammieIsOver)
          live.feed(jammieAdvice),
      ];
      store.status.restore();
      final before = _shown;
      _shown = feeds;
      for (final feed in feeds) {
        before.contains(feed) ? feed.open() : feed.shown();
      }
      for (final feed in before) {
        if (!feeds.contains(feed)) feed.hidden();
      }
    });
  }

  bool get _jammieIsOver {
    final day = shuttleDay(ClockScope.now(context));
    return store.routes.any((route) => !jammieRunsInPeriod(route, day));
  }

  void _leave() {
    for (final feed in _shown) {
      feed.hidden();
    }
    _shown = const [];
  }

  /// Lets the tiles move once more, after the student asked for news.
  void arrangeAgain() {
    _standing = null;
    _touched = false;
    _opened = DateTime.now();
  }

  List<TodayTile> _order(List<TodayTile> wanted) {
    final still = _touched || DateTime.now().difference(_opened) > _arriving;
    return _standing = settledOrder(still ? _standing : null, wanted);
  }

  @override
  void dispose() {
    _leave();
    _app.dispose();
    super.dispose();
  }

  void _open(TodayItem item) {
    switch (item) {
      case TodayOwn(:final entry):
        openPersonalItem(context, store, entry.id);
      case TodayClass(:final event) when widget.onEvent != null:
        widget.onEvent!(event);
      default:
        widget.onNavigate(1);
    }
  }

  /// A heading and what is under it.
  static Widget _joined(List<Widget> parts) => Column(
    key: parts.first.key,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, part) in parts.indexed) ...[
        if (i > 0) SizedBox(height: i == 1 ? RidgeSpace.xs : TileFrame.between),
        part,
      ],
    ],
  );

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _touched = true,
    child: ListenableBuilder(listenable: _changes, builder: _build),
  );

  /// Whether a library is on the campus chosen for the weather.
  bool _onCampus(LibraryPlace library) {
    final hours = live.libraryHours.value.valueOrNull;
    final campus = widget.weather?.campus;
    return hours != null &&
        campus != null &&
        campusOfLibrary(
              library,
              hours,
              libraryPlacesOn(store.content.positions),
            ) ==
            campus;
  }

  Widget _build(BuildContext context, Widget? _) {
    final session = store.studentPortal.session;
    final visitor = session == StudentSession.visitor;
    final now = ClockScope.now(context);
    final plan = todayPlan(store, widget.briefing, now);
    final facts = TodayFacts.of(live, now, leads: _onCampus);
    final moment = TodayMoment.of(plan, facts.year);
    final tiles = TodayTiles(
      store: store,
      briefing: widget.briefing,
      plan: plan,
      facts: facts,
      weather: widget.weather,
      onShuttle: widget.onShuttle,
      onOpen: _open,
      onWeek: widget.onWeek,
      alert: TodayAlert.leading(store, now, alone: context.window.compact),
    );
    final order = _order([
      for (final tile in _arrangement.all(
        suggestedOrder(moment, pressing: tiles.pressing),
      ))
        if (_arrangement.shows(tile) && tiles.has(tile)) tile,
    ]);

    return Padding(
      padding: ridgeGutters(
        context,
        max: RidgeSpace.maxWide,
      ).copyWith(top: RidgeSpace.l),
      child: LayoutBuilder(
        builder: (context, box) {
          final scaler = MediaQuery.textScalerOf(context);
          final scale = (scaler.scale(16) / 16).clamp(1.0, 1.8);
          final columns = box.maxWidth >= _column * scale * 2 + _gutter ? 2 : 1;
          Widget part(TodayPart part) => TodayDay(
            part: part,
            store: store,
            briefing: widget.briefing,
            plan: plan,
            way: facts.way,
            vacation: facts.year?.seasonOn(now)?.kind == AcademicKind.vacation,
            onOpen: _open,
            onDay: () => widget.onNavigate(1),
            onRetry: widget.onRetry,
            apart: columns == 1,
          );
          final loading = widget.restoring && visitor;
          final lead = loading
              ? const TodayDayLoading()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TodayStatus(store: store),
                    TodayAlert(store: store),
                    TodayStudying(store: store),
                    part(TodayPart.lead),
                  ],
                );
          // Either of them can be empty, and then takes no gap.
          final rest = RidgeColumns(
            flow: true,
            minWidth: _column,
            maxColumns: 1,
            gap: TileFrame.between,
            children: [
              if (!loading) part(TodayPart.rest),
              if (!loading && (visitor || session == StudentSession.ended))
                TodayInvitation(
                  onSignIn: widget.onSignIn,
                  ended: session == StudentSession.ended,
                ),
            ],
          );
          // Not while it is open whose it is: a visitor has other pins.
          final pins = loading
              ? null
              : TodayPins(store: store, onNavigate: widget.onNavigate);
          final sections = todaySections(order);
          final week = facts.quarter;
          final large = scaler.scale(1) > 1.3;
          final board = <Widget>[];
          for (final section in sections) {
            final rows = [
              for (final row in tileRows(
                section.tiles,
                isSmall: TodayTiles.isSmall,
              ))
                _Row(key: ValueKey(row.first), row: row, tiles: tiles),
            ];
            if (section.heading.isEmpty) {
              board.addAll(rows);
              continue;
            }
            final heading = RidgeSection(
              section.heading,
              key: ValueKey(section.group),
              trailing:
                  section.group == TodayGroup.ahead && week != null && !large
                  ? Text(
                      'Week ${week.week} of ${week.of}',
                      style: context.type.meta,
                    )
                  : null,
            );
            // Side by side, a group stays together under its heading.
            columns == 1
                ? board.addAll([
                    _joined([heading, rows.first]),
                    ...rows.skip(1),
                  ])
                : board.add(_joined([heading, ...rows]));
          }
          final page = RidgeColumns(
            flow: true,
            minWidth: _column,
            maxColumns: 2,
            gap: _gutter,
            runGap: TileFrame.between,
            children: ridgeCascade([
              if (columns == 1) ...[
                lead,
                ?pins,
                rest,
              ] else ...[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    lead,
                    const SizedBox(height: TileFrame.between),
                    rest,
                  ],
                ),
                ?pins,
              ],
              ...board,
              if (visitor)
                Padding(
                  // Under the posters it is a group of its own.
                  padding: EdgeInsets.only(
                    top: columns == 1 ? TileFrame.apart - TileFrame.between : 0,
                  ),
                  child: RidgeGroup(
                    children: [
                      TodayFindPlace(
                        store: store,
                        onOpen: () => widget.onNavigate(2),
                      ),
                      TodayServices(onOpen: () => widget.onNavigate(3)),
                    ],
                  ),
                ),
            ]),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              page,
              const SizedBox(height: TileFrame.apart),
              // As wide as one column of tiles.
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: columns == 1
                        ? double.infinity
                        : (box.maxWidth - _gutter) / 2,
                  ),
                  child: TileButton(
                    icon: PhosphorIconsRegular.slidersHorizontal,
                    label: 'Edit Home',
                    onTap: () =>
                        showEditHome(
                          context,
                          store,
                          _arrangement,
                          suggested: suggestedOrder(
                            moment,
                            pressing: tiles.pressing,
                          ),
                          present: TodayTile.values.where(tiles.has).toSet(),
                          pinned: tiles.pinned,
                        ).then((_) {
                          if (mounted) setState(_enter);
                        }),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// One tile, or two small ones as tall as each other.
class _Row extends StatelessWidget {
  const _Row({super.key, required this.row, required this.tiles});

  final List<TodayTile> row;
  final TodayTiles tiles;

  @override
  Widget build(BuildContext context) => switch (row) {
    [final tile] => tiles.build(context, tile),
    _ => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, tile) in row.indexed) ...[
            if (i > 0) const SizedBox(width: TileFrame.between),
            Expanded(
              key: ValueKey(tile),
              child: tiles.build(context, tile, half: true),
            ),
          ],
        ],
      ),
    ),
  };
}
