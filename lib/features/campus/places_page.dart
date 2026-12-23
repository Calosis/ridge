import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/campus/building.dart';
import '../../data/campus/building_source.dart';
import '../../data/live/live.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';
import '../../theme/ridge_theme.dart';
import '../campus_info/uct_files_page.dart';
import 'campus_explorer.dart';
import 'live_campus_page.dart';

/// UCT's published list of buildings, departments and offices, read from its
/// website. It needs no account, so it still answers when the map places have
/// not loaded.
class PlacesPage extends StatefulWidget {
  const PlacesPage({super.key, required this.store});

  final CampusStore store;

  @override
  State<PlacesPage> createState() => _PlacesPageState();
}

class _PlacesPageState extends State<PlacesPage> {
  final search = TextEditingController();
  String query = '';
  String? campus;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  late final feed = widget.store.live.feed(buildingDirectory);

  @override
  Widget build(BuildContext context) => LiveBuilder(feed: feed, builder: _page);

  Widget _page(BuildContext context, LiveState<List<Building>> state) {
    final all = state.valueOrNull;
    final campuses = {...?all?.map((b) => b.campus)}.toList()..sort();
    // The list may have been read again since the filter was chosen.
    final campus = campuses.contains(this.campus) ? this.campus : null;
    final buildings =
        (all ?? const <Building>[])
            .where(
              (b) => b.matches(query) && (campus == null || b.campus == campus),
            )
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
    final gutters = ridgeGutters(context, max: RidgeSpace.maxWide);
    return RidgePage(
      maxWidth: RidgeSpace.maxWide,
      title: 'Buildings and offices',
      subtitle: all == null
          ? 'Find any building on UCT’s campus map'
          : '${buildings.length == 1 ? '1 place' : '${buildings.length} places'}'
                ' on UCT’s campus map',
      actions: [
        RidgeRoundButton(
          icon: PhosphorIconsRegular.mapTrifold,
          label: 'Official campus maps',
          onTap: () => openCampusMaps(context, widget.store),
        ),
      ],
      slivers: [
        if (state is LiveWaiting)
          SliverPadding(
            padding: gutters.copyWith(top: RidgeSpace.s),
            sliver: const SliverToBoxAdapter(child: _Waiting()),
          )
        else if (all == null)
          SliverPadding(
            padding: gutters,
            sliver: SliverToBoxAdapter(
              child: LiveMissingNote(feed, what: 'Buildings'),
            ),
          )
        else
          ..._list(context, gutters, campuses, campus, buildings),
      ],
    );
  }

  List<Widget> _list(
    BuildContext context,
    EdgeInsets gutters,
    List<String> campuses,
    String? campus,
    List<Building> buildings,
  ) {
    final width = context.window.size.width - gutters.horizontal;
    final columns = math.max(
      1,
      width ~/ (300 * MediaQuery.textScalerOf(context).scale(16) / 16),
    );
    // What a search found is one short list.
    final letters = query.trim().isEmpty
        ? _byLetter(buildings)
        : [(letter: '', places: buildings)];
    return [
      SliverPadding(
        padding: gutters.copyWith(top: RidgeSpace.s, bottom: RidgeSpace.m),
        sliver: SliverList.list(
          children: [
            RidgeSearchField(
              hint: 'Building, office or map square',
              controller: search,
              onChanged: (value) => setState(() => query = value),
            ),
            const SizedBox(height: RidgeSpace.m),
            RidgeChipBar<String?>(
              value: campus,
              values: {
                null: 'All campuses',
                for (final name in campuses) name: name,
              },
              onChanged: (value) => setState(() => this.campus = value),
            ),
          ],
        ),
      ),
      if (buildings.isEmpty)
        const SliverToBoxAdapter(
          child: RidgeEmpty(
            title: 'No match',
            message: 'Try a shorter name or another campus.',
          ),
        )
      else
        SliverPadding(
          padding: gutters,
          sliver: SliverList.separated(
            itemCount: letters.length,
            separatorBuilder: (_, _) => const SizedBox(height: RidgeSpace.m),
            itemBuilder: (context, index) {
              final (:letter, :places) = letters[index];
              return _IndexCard(
                letter: query.trim().isEmpty ? letter : null,
                buildings: places,
                columns: columns,
                store: widget.store,
              );
            },
          ),
        ),
      SliverPadding(
        padding: gutters.copyWith(top: RidgeSpace.m),
        sliver: SliverToBoxAdapter(child: LiveSourceLine(feed)),
      ),
    ];
  }
}

/// The names of [sorted] under the letter that they begin with.
List<({String letter, List<Building> places})> _byLetter(
  List<Building> sorted,
) {
  final letters = <({String letter, List<Building> places})>[];
  for (final building in sorted) {
    final first = building.name.substring(0, 1).toUpperCase();
    final letter = RegExp('[A-Z]').hasMatch(first) ? first : '#';
    if (letters.lastOrNull?.letter == letter) {
      letters.last.places.add(building);
    } else {
      letters.add((letter: letter, places: [building]));
    }
  }
  return letters;
}

/// One letter of the index, like in the margin of a printed map.
class _IndexCard extends StatelessWidget {
  const _IndexCard({
    required this.letter,
    required this.buildings,
    required this.columns,
    required this.store,
  });

  final String? letter;
  final List<Building> buildings;
  final int columns;
  final CampusStore store;

  @override
  Widget build(BuildContext context) {
    final line = Divider(
      height: 1,
      indent: columns == 1 ? 16 + BuildingTile.square : RidgeSpace.l,
      endIndent: RidgeSpace.l,
      color: context.rc.line.withValues(alpha: .7),
    );
    return RidgeCard(
      padding: const EdgeInsets.symmetric(vertical: RidgeSpace.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (letter case final letter?)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                RidgeSpace.l,
                RidgeSpace.s,
                RidgeSpace.l,
                0,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  letter,
                  style: context.type.label.copyWith(color: context.rc.ink3),
                ),
              ),
            ),
          for (var i = 0; i < buildings.length; i += columns) ...[
            if (i > 0) line,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var j = i; j < i + columns; j++)
                  Expanded(
                    child: j < buildings.length
                        ? BuildingTile(building: buildings[j], store: store)
                        : const SizedBox(),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// The list as it will be: a map square and a name to a row.
class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: Column(
      children: [
        const SkeletonBlock(height: 52, radius: RidgeRadius.control),
        const SizedBox(height: RidgeSpace.xl),
        for (var i = 0; i < 9; i++)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: RidgeSpace.l,
              vertical: 14,
            ),
            child: Row(
              children: [
                const SkeletonBlock(width: 28, height: 20),
                const SizedBox(width: 24),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FractionallySizedBox(
                        widthFactor: const [.62, .84, .5, .72][i % 4],
                        child: const SkeletonBlock(height: 15),
                      ),
                      const SizedBox(height: RidgeSpace.s),
                      const SkeletonBlock(width: 92),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// One published building, set like the index of a printed map: the square to
/// look in, then the name.
class BuildingTile extends StatelessWidget {
  const BuildingTile({super.key, required this.building, required this.store});

  /// Room for the map square, with the gap after it.
  static const square = 52.0;

  final Building building;
  final CampusStore store;

  @override
  Widget build(BuildContext context) => RidgeRow(
    title: building.name,
    titleLines: 4,
    subtitle: building.campus,
    leading: SizedBox(
      width: square - 12,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          building.grid,
          semanticsLabel: 'Map square ${building.grid}',
          style: RidgeType.figure(19, color: context.rc.link),
        ),
      ),
    ),
    trailing: FavoriteButton(store: store, id: building.id),
    onTap: () => showBuilding(context, store, building),
  );
}

/// What Ridge knows about a published building, and the way to it. Opens the
/// campus map when the building is one of the mapped places.
Future<void> showBuilding(
  BuildContext context,
  CampusStore store,
  Building building,
) {
  final place = CampusExplorer(store.content).matchVenue(building.name);
  final googleMaps = Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': '${building.name}, University of Cape Town, South Africa',
  }).toString();
  return showRidgeSheet<void>(
    context,
    title: building.name,
    subtitle: building.campus,
    actions: [FavoriteButton(store: store, id: building.id)],
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: 'Look for ',
            children: [
              TextSpan(
                text: building.grid,
                style: sheet.type.body.copyWith(fontWeight: FontWeight.w600),
              ),
              const TextSpan(text: ' on the grid of the official campus map.'),
            ],
          ),
          style: sheet.type.body.copyWith(color: sheet.rc.ink2),
        ),
        const SizedBox(height: RidgeSpace.l),
        RidgeButton(
          label: place == null ? 'Search in Google Maps' : 'Show on the map',
          icon: place == null
              ? PhosphorIconsRegular.arrowUpRight
              : PhosphorIconsRegular.mapPin,
          onPressed: place == null
              ? () => openLink(sheet, googleMaps)
              : () {
                  Navigator.pop(sheet);
                  ridgePush<void>(
                    context,
                    LiveCampusPage(store: store, initialPosition: place.id),
                  );
                },
        ),
        const SizedBox(height: RidgeSpace.s),
        Row(
          spacing: RidgeSpace.s,
          children: [
            Expanded(
              child: RidgeButton(
                label: 'Official maps',
                variant: RidgeButtonStyle.tonal,
                onPressed: () {
                  Navigator.pop(sheet);
                  openCampusMaps(context, store);
                },
              ),
            ),
            if (place != null)
              Expanded(
                child: RidgeButton(
                  label: 'Google Maps',
                  variant: RidgeButtonStyle.tonal,
                  onPressed: () => openLink(sheet, googleMaps),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}
