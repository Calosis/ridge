import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/campus_info/usual_hours.dart';
import '../../data/live/live.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';
import '../campus/campus_kind.dart';
import '../campus/live_campus_page.dart';
import 'opening_hours.dart';

/// Where the computer labs are, who may use them, and their usual hours.
class ComputerLabsPage extends StatelessWidget {
  const ComputerLabsPage({super.key, required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) => RidgeListDetail(
    list: _LabGroups(store: store),
    placeholder: const RidgeEmpty(
      icon: PhosphorIconsDuotone.desktopTower,
      title: 'Choose a group of labs',
      message: 'See the rooms, the computers and the usual hours.',
    ),
  );
}

class _LabGroups extends StatelessWidget {
  const _LabGroups({required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) {
    final feed = store.live.feed(labsSource);
    final selected = RidgeListDetail.selected(context);
    return LiveBuilder(
      feed: feed,
      builder: (context, state) => RidgePage(
        title: 'Computer labs',
        onRefresh: () => refreshLive(context, [feed]),
        children: [
          if (state is LiveWaiting) const RidgeLoadingCards(count: 2),
          if (state.valueOrNull case final groups?)
            RidgeGroup(
              inset: RidgeSpace.l,
              children: [
                for (final group in groups)
                  RidgeRow(
                    title: group.name,
                    titleLines: 4,
                    subtitle: labBuildings(group),
                    subtitleLines: 3,
                    selected: selected == group.page,
                    onTap: () => RidgeListDetail.open(
                      context,
                      ComputerLabPage(store: store, group: group),
                      id: group.page,
                    ),
                  ),
              ],
            ),
          LiveMissingNote(feed, what: 'Computer labs'),
          if (store.content.maps.any(
            (map) => map.categoryOf(CampusKind.lab) != null,
          )) ...[
            const SizedBox(height: RidgeSpace.m),
            RidgeGroup(
              children: [
                RidgeRow(
                  icon: PhosphorIconsDuotone.mapTrifold,
                  color: context.rc.erica,
                  title: 'Computer labs on the map',
                  onTap: () => ridgePush<void>(
                    context,
                    LiveCampusPage(store: store, initialKind: CampusKind.lab),
                  ),
                ),
              ],
            ),
          ],
          LiveSourceLine(feed),
        ],
      ),
    );
  }
}

/// The buildings a group of labs is in, without its floors and rooms.
String labBuildings(LabGroup group) {
  final inside = RegExp(
    r'\b(?:room|floor|level|basement)\b',
    caseSensitive: false,
  );
  return {
    for (final room in group.rooms)
      if (room.place.isNotEmpty)
        ...switch ([
          for (final part in room.place.split(','))
            if (part.trim().isNotEmpty && !inside.hasMatch(part)) part.trim(),
        ]) {
          [] => [room.place],
          final buildings => buildings,
        },
  }.join(', ');
}

/// One group of labs, from its own page at ICTS.
class ComputerLabPage extends StatelessWidget {
  const ComputerLabPage({super.key, required this.store, required this.group});

  final CampusStore store;
  final LabGroup group;

  @override
  Widget build(BuildContext context) {
    final feed = store.live.feed(labSource(group));
    return LiveBuilder(
      feed: feed,
      builder: (context, state) => RidgePage(
        title: group.name,
        onRefresh: () => refreshLive(context, [feed]),
        children: [
          if (state is LiveWaiting) const RidgeLoadingCards(count: 2),
          if (state.valueOrNull case final details?) ...[
            _Labs(details.labs),
            if (details.hours.isNotEmpty) const RidgeSection('Usual hours'),
            for (final (index, (:labs, :hours)) in _together(
              details.hours,
            ).indexed)
              Padding(
                padding: EdgeInsets.only(top: index == 0 ? 0 : RidgeSpace.m),
                child: RidgeCard(
                  padding: const EdgeInsets.fromLTRB(
                    RidgeSpace.l,
                    RidgeSpace.l,
                    RidgeSpace.l,
                    RidgeSpace.xs,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(labs.join(', '), style: context.type.lead),
                      UsualHoursTable(
                        hours,
                        alongside: [
                          for (final entry in details.hours) ...entry.hours,
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
          LiveMissingNote(feed, what: 'More about these labs'),
          LiveSourceLine(feed),
        ],
      ),
    );
  }
}

/// Labs with the same hours stand there once.
List<({List<String> labs, List<UsualHours> hours})> _together(
  List<LabHours> all,
) {
  final together = <({List<String> labs, List<UsualHours> hours})>[];
  for (final entry in all) {
    final same = together
        .where((other) => listEquals(other.hours, entry.hours))
        .firstOrNull;
    same == null
        ? together.add((labs: [...entry.labs], hours: entry.hours))
        : same.labs.addAll(entry.labs);
  }
  return together;
}

/// Labs in the order of the page. What neighbours have in common, such as a
/// room or who may use them, is said once above them.
class _Labs extends StatelessWidget {
  const _Labs(this.labs);

  final List<Lab> labs;

  @override
  Widget build(BuildContext context) {
    final together = <List<Lab>>[];
    for (final lab in labs) {
      final above = together.lastOrNull;
      if (above != null &&
          above.first.who == lab.who &&
          above.first.place == lab.place) {
        above.add(lab);
      } else {
        together.add([lab]);
      }
    }
    final cards = <Widget>[];
    var alone = <Widget>[];
    void close() {
      if (alone.isNotEmpty) {
        cards.add(RidgeGroup(inset: RidgeSpace.l, children: alone));
      }
      alone = [];
    }

    for (final labs in together) {
      if (labs.length == 1) {
        alone.add(_LabLine(labs.single));
        continue;
      }
      close();
      cards.add(
        RidgeGroup(
          inset: RidgeSpace.l,
          children: [
            Padding(
              padding: const EdgeInsets.all(RidgeSpace.l),
              child: _About(who: labs.first.who, place: labs.first.place),
            ),
            for (final lab in labs) _LabLine(lab, about: false),
          ],
        ),
      );
    }
    close();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: RidgeSpace.m,
      children: cards,
    );
  }
}

/// Who may use a lab comes first: many are for one department only.
class _About extends StatelessWidget {
  const _About({required this.who, required this.place});

  final String who;
  final String place;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: RidgeSpace.xs,
    children: [
      for (final (icon, words) in [
        (PhosphorIconsRegular.usersThree, who),
        (PhosphorIconsRegular.mapPin, place),
      ])
        if (words.isNotEmpty)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 16, color: context.rc.ink3),
              ),
              const SizedBox(width: RidgeSpace.s),
              Expanded(child: Text(words, style: context.type.meta)),
            ],
          ),
    ],
  );
}

class _LabLine extends StatelessWidget {
  const _LabLine(this.lab, {this.about = true});

  final Lab lab;

  /// Whether to say who it is for and where it is.
  final bool about;

  @override
  Widget build(BuildContext context) {
    final about = _About(
      who: this.about ? lab.who : '',
      place: this.about && lab.place != lab.name ? lab.place : '',
    );
    // Some labs print "81 (25)".
    final counted = RegExp(r'^\d+( \(\d+\))?$').hasMatch(lab.computers);
    // Beside large text the number would leave no room for the words.
    final beside = MediaQuery.textScalerOf(context).scale(10) <= 13;
    final number = Text(
      lab.computers,
      style: context.type
          .figure(22, tabular: true)
          .copyWith(color: context.rc.erica),
    );
    final unit = Text('computers', style: context.type.micro);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: RidgeSpace.l,
          vertical: RidgeSpace.m,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: RidgeSpace.xs,
                children: [
                  Text(lab.name, style: context.type.lead),
                  about,
                  if (counted && !beside)
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: RidgeSpace.s,
                      children: [number, unit],
                    ),
                ],
              ),
            ),
            if (counted && beside) ...[
              const SizedBox(width: RidgeSpace.l),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [number, unit],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
