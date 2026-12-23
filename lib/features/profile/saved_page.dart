import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus/building_source.dart';
import '../../data/campus/uct_content.dart';
import '../../data/live/live.dart';
import '../../data/shuttles/shuttle_departures.dart';
import '../../data/shuttles/shuttle_timetable.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../campus/campus_explorer.dart';
import '../campus/live_campus_page.dart';
import '../campus/places_page.dart';
import '../hub/hub_services.dart';
import '../services/service_pages.dart';
import '../shuttles/next_jammie.dart';
import '../shuttles/shuttles_page.dart';
import '../student/student_login_page.dart';

/// One saved thing, whatever kind it is.
class _SavedItem {
  const _SavedItem({
    required this.id,
    required this.title,
    required this.onOpen,
    this.detail,
    this.leading,
    this.icon,
    this.color,
    this.time,
  });

  final String id;
  final String title;
  final String? detail;
  final void Function(BuildContext context) onOpen;
  final Widget? leading;
  final IconData? icon;
  final Color? color;

  /// The next published departure of a saved route.
  final String? time;
}

/// Large text needs the width that a time or a glyph would take beside it.
bool _largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) > 21;

/// The ids of everything that can be opened from Saved right now.
Set<String> _catalogue(CampusStore store) => {
  ...store.routes.map((route) => route.favoriteId),
  ...store.buildings.map((building) => building.id),
  ...store.content.positions.keys.map((id) => 'position:$id'),
  ...store.content.features.map((feature) => 'service:${feature.id}'),
};

class SavedPage extends StatefulWidget {
  const SavedPage({super.key, required this.store});

  final CampusStore store;

  /// The first saved things by name: "Claremont, Menzies Building and 3 more".
  static String? summary(CampusStore store) {
    final names = [
      for (final route in store.routes)
        if (store.isFavorite(route.favoriteId)) route.name,
      for (final building in store.buildings)
        if (store.isFavorite(building.id)) building.name,
      for (final place in store.content.positions.values)
        if (store.isFavorite('position:${place.id}')) place.name,
      for (final feature in store.content.features)
        if (store.isFavorite('service:${feature.id}')) feature.title,
    ];
    return switch (names) {
      // Saved, but the lists they are in have not loaded.
      [] when store.favorites.isNotEmpty =>
        store.favorites.length == 1
            ? 'One saved thing'
            : '${store.favorites.length} saved things',
      [] => null,
      [final one] => one,
      [final one, final two] => '$one and $two',
      [final one, final two, ...final rest] =>
        '$one, $two and ${rest.length} more',
    };
  }

  @override
  State<SavedPage> createState() => _SavedPageState();
}

class _SavedPageState extends State<SavedPage> {
  /// Removed on screen while the preference is still being written.
  final removing = <String>{};

  /// Put back with Undo, so they grow into place instead of popping in.
  final restored = <String>{};

  CampusStore get store => widget.store;

  void remove(_SavedItem item) {
    setState(() {
      removing.add(item.id);
      restored.remove(item.id);
    });
    store.toggleFavorite(item.id).whenComplete(() {
      if (mounted) setState(() => removing.remove(item.id));
    });
    showRidgeToast(
      context,
      '${item.title} removed',
      action: 'Undo',
      onAction: () {
        if (store.isFavorite(item.id)) return;
        if (mounted) setState(() => restored.add(item.id));
        store.toggleFavorite(item.id);
      },
    );
  }

  bool _shown(String id) => store.isFavorite(id) && !removing.contains(id);

  late final buildings = store.live.feed(buildingDirectory);

  @override
  void initState() {
    super.initState();
    buildings.open();
  }

  /// Saved ids that no loaded list has: those that UCT no longer lists, those
  /// whose list is not here, and those whose list UCT only gives to an account.
  ({int gone, int unknown, int account}) _missing() {
    final loaded = {
      'route': store.routes.isNotEmpty,
      'building': store.buildings.isNotEmpty,
      'position': store.content.positions.isNotEmpty,
      'service': store.content.features.isNotEmpty,
    };
    var gone = 0, unknown = 0, account = 0;
    for (final id
        in store.favorites.difference(_catalogue(store)).difference(removing)) {
      final kind = id.split(':').first;
      switch (loaded[kind]) {
        case true:
          gone++;
        // UCT's page of buildings is public, unlike the rest.
        case false when store.content.needsAccount && kind != 'building':
          account++;
        case false:
          unknown++;
        case null:
      }
    }
    return (gone: gone, unknown: unknown, account: account);
  }

  static String _return(int count) => count == 1
      ? 'One saved item comes back when you sign in'
      : '$count saved items come back when you sign in';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([store, store.content]),
    builder: (context, _) {
      final now = ClockScope.now(context);
      final sections = {
        'Jammie routes': [
          for (final route in store.routes)
            if (_shown(route.favoriteId)) _route(route, now),
        ],
        'Places': _places(context),
        'UCT services': [
          for (final feature in store.content.features)
            if (_shown('service:${feature.id}')) _service(feature),
        ],
      }..removeWhere((_, items) => items.isEmpty);
      final (:gone, :unknown, :account) = _missing();
      final portal = store.studentPortal;
      return RidgePage(
        title: 'Saved',
        // One short list does not need a tablet's width.
        maxWidth: sections.length > 1
            ? RidgeSpace.maxWide
            : RidgeSpace.maxContent,
        children: [
          if (sections.isEmpty && gone + unknown + account == 0)
            const RidgeEmpty(
              title: 'Nothing saved yet',
              message:
                  'Tap the bookmark on a place, Jammie route or service to '
                  'keep it here.',
            ),
          RidgeColumns(
            flow: true,
            gap: RidgeSpace.xl,
            runGap: RidgeSpace.xl,
            children: [
              for (final MapEntry(key: title, value: items) in sections.entries)
                Column(
                  key: ValueKey(title),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    RidgeSection(title, first: true),
                    RidgeGroup(
                      children: [
                        for (final item in items)
                          _SavedRow(
                            key: ValueKey(item.id),
                            item: item,
                            grow: restored.contains(item.id),
                            onRemove: () => remove(item),
                          ),
                      ],
                    ),
                  ],
                ),
            ],
          ),
          if (account > 0)
            Padding(
              padding: const EdgeInsets.only(top: RidgeSpace.xl),
              child: RidgeSignIn.section(
                title: _return(account),
                scene: DeskScene.services,
                ended: portal.session == StudentSession.ended,
                message: portal.session == StudentSession.ended
                    ? '${_return(account)}.'
                    : null,
                onSignIn: () => StudentLoginPage.open(context, portal),
              ),
            ),
          if (unknown > 0)
            Padding(
              padding: const EdgeInsets.only(top: RidgeSpace.xl),
              child:
                  buildings.value is LiveMissing || store.content.error != null
                  ? RidgeNote(
                      'UCT’s lists didn’t load, so ${unknown == 1 ? 'one saved item isn’t' : '$unknown saved items aren’t'} shown here. Nothing is lost.',
                      action: 'Try again',
                      onAction: () {
                        buildings.refresh();
                        store.content.refresh(force: true);
                      },
                    )
                  : RidgeNote(
                      unknown == 1
                          ? 'One more saved item is still loading.'
                          : '$unknown more saved items are still loading.',
                    ),
            ),
          if (gone > 0)
            Padding(
              padding: const EdgeInsets.only(top: RidgeSpace.xl),
              child: RidgeNote(
                gone == 1
                    ? 'UCT doesn’t list one of your saved items right now. It stays saved.'
                    : 'UCT doesn’t list $gone of your saved items right now. They stay saved.',
              ),
            ),
        ],
      );
    },
  );

  _SavedItem _route(ShuttleRoute route, DateTime now) {
    final stop = jammieStopOn(store, route);
    // Buses on a sheet for other dates did not run today, whatever it lists.
    final otherDates = jammieRunsInPeriod(route, now)
        ? null
        : jammieSheetDates(route, now);
    final trips = stop == null || otherDates != null
        ? const <JammieTrip>[]
        : jammieTrips(
            route,
            stop,
            now,
            holiday: jammieHoliday(now, jammieHolidays(store)),
          );
    final next = trips
        .where((trip) => !trip.at.isBefore(shuttleMinute(now)))
        .firstOrNull;
    final large = _largeText(context);
    return _SavedItem(
      id: route.favoriteId,
      title: route.name,
      detail: otherDates?.contains(shuttleDay(now)) ?? false
          ? 'Today’s times are in UCT’s PDF'
          : otherDates != null
          ? 'These times are for other dates: ${jammieDateRange(otherDates)}'
          : stop == null
          ? route.stops.split(' · ').map(shuttleStopName).join(', ')
          : trips.isEmpty &&
                jammieUnlisted(
                  [route],
                  stop,
                  shuttleDay(now),
                  published: jammieHolidays(store),
                ).isNotEmpty
          ? 'UCT doesn’t say if it runs today'
          : trips.isEmpty
          ? 'No times from ${shuttleStopName(stop)} today'
          : next == null
          ? 'No more from ${shuttleStopName(stop)} today'
          : large
          ? '${next.time} from ${shuttleStopName(stop)}'
          : 'From ${shuttleStopName(stop)}',
      time: large ? null : next?.time,
      // The badge belongs to the Jammie pages; here it takes a glyph's place.
      leading: SizedBox.square(
        dimension: 38,
        child: FittedBox(child: ShuttleRouteBadge(route.number)),
      ),
      onOpen: (context) => openRoute(context, route, store),
    );
  }

  _SavedItem _service(UctFeature feature) {
    // The Hub decides how a service looks, so it looks the same here.
    final service =
        hubServices
            .where(
              (service) => service.feature(store.content)?.id == feature.id,
            )
            .firstOrNull ??
        hubService(store.content, 'service:${feature.id}')!;
    return _SavedItem(
      id: 'service:${feature.id}',
      title: service.title,
      icon: service.icon,
      color: context.rc.paint(service.hue).tone,
      onOpen: (context) => openFeature(context, store, feature),
    );
  }

  List<_SavedItem> _places(BuildContext context) {
    final explorer = CampusExplorer(store.content);
    return [
      for (final building in store.buildings)
        if (_shown(building.id))
          _SavedItem(
            id: building.id,
            title: building.name,
            detail: building.campus,
            icon: PhosphorIconsDuotone.mapPin,
            color: context.rc.kelp,
            onOpen: (context) => showBuilding(context, store, building),
          ),
      for (final place in store.content.positions.values)
        if (_shown('position:${place.id}'))
          _SavedItem(
            id: 'position:${place.id}',
            title: place.name,
            detail: explorer.campusName(place),
            icon: PhosphorIconsDuotone.mapPin,
            color: context.rc.kelp,
            onOpen: (context) => ridgePush(
              context,
              LiveCampusPage(store: store, initialPosition: place.id),
            ),
          ),
    ]..sort((a, b) => a.title.compareTo(b.title));
  }
}

/// Opens on tap. Leaves with a swipe or its bookmark, closing the gap behind it.
class _SavedRow extends StatefulWidget {
  const _SavedRow({
    super.key,
    required this.item,
    required this.grow,
    required this.onRemove,
  });

  final _SavedItem item;
  final bool grow;
  final VoidCallback onRemove;

  @override
  State<_SavedRow> createState() => _SavedRowState();
}

class _SavedRowState extends State<_SavedRow>
    with SingleTickerProviderStateMixin {
  late final size = AnimationController(
    vsync: this,
    duration: RidgeMotion.standard,
    value: widget.grow ? 0 : 1,
  );
  late final curved = CurvedAnimation(parent: size, curve: RidgeMotion.curve);
  bool leaving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (leaving) return;
    if (context.reduceMotion) {
      size.value = 1;
    } else if (size.value == 0) {
      size.forward();
    }
  }

  @override
  void dispose() {
    curved.dispose();
    size.dispose();
    super.dispose();
  }

  Future<void> leave() async {
    if (leaving) return;

    HapticFeedback.selectionClick();
    setState(() => leaving = true);
    if (!context.reduceMotion) await size.reverse();
    if (mounted) widget.onRemove();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final item = widget.item;
    return SizeTransition(
      sizeFactor: curved,
      child: Dismissible(
        key: ValueKey('swipe-${item.id}'),
        direction: DismissDirection.endToStart,
        resizeDuration: RidgeMotion.standard,
        onUpdate: (details) {
          if (details.reached != details.previousReached) {
            HapticFeedback.selectionClick();
          }
        },
        onDismissed: (_) => widget.onRemove(),
        background: ColoredBox(
          color: c.washOf(c.signal),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: RidgeSpace.xl),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              spacing: RidgeSpace.s,
              children: [
                Text(
                  'Remove',
                  style: context.type.label.copyWith(color: c.signal),
                ),
                Icon(
                  PhosphorIconsRegular.bookmarkSimple,
                  size: 19,
                  color: c.signal,
                ),
              ],
            ),
          ),
        ),
        child: ColoredBox(
          color: c.surface,
          child: Row(
            children: [
              Expanded(
                child: RidgeRow(
                  title: item.title,
                  subtitle: item.detail,
                  titleLines: 3,
                  subtitleLines: 4,
                  leading: item.leading,
                  icon: _largeText(context) ? null : item.icon,
                  color: item.color,
                  onTap: () => item.onOpen(context),
                  trailing: item.time == null
                      ? const SizedBox.shrink()
                      : Text(
                          item.time!,
                          style: context.type.figure(21, tabular: true),
                        ),
                ),
              ),
              // On its own, or its name goes to the row that can be swiped.
              MergeSemantics(
                child: Tooltip(
                  message: 'Remove from saved',
                  child: RidgePress(
                    label: 'Remove ${item.title}',
                    depth: .88,
                    onTap: leave,
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(
                        leaving
                            ? PhosphorIconsRegular.bookmarkSimple
                            : PhosphorIconsFill.bookmarkSimple,
                        size: 21,
                        color: leaving ? c.ink3 : c.link,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
          ),
        ),
      ),
    );
  }
}
