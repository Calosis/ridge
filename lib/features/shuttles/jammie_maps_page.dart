import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/live/live.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';
import 'jammie_advice.dart';
import 'jammie_notes.dart';

/// UCT's own maps of the Jammie routes. Each opens in Ridge.
class JammieMapsPage extends StatelessWidget {
  const JammieMapsPage({super.key, required this.store});

  final CampusStore store;

  static Future<void> open(BuildContext context, CampusStore store) =>
      ridgePush<void>(context, JammieMapsPage(store: store));

  @override
  Widget build(BuildContext context) {
    final feed = store.live.feed(jammieAdvice);
    return RidgePage(
      title: 'Route maps',
      onRefresh: () => refreshLive(context, [feed]),
      children: [
        LiveBuilder(
          feed: feed,
          builder: (context, state) {
            final maps = state.valueOrNull?.maps ?? const <JammieMap>[];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state is LiveWaiting<JammieAdvice>)
                  const RidgeSkeleton(
                    child: SkeletonBlock(width: double.infinity, height: 372),
                  )
                else if (maps.isNotEmpty)
                  RidgeGroup(
                    children: [
                      for (final map in maps)
                        RidgeRow(
                          icon: map.numbers.isEmpty
                              ? PhosphorIconsDuotone.mapTrifold
                              : PhosphorIconsDuotone.path,
                          title: map.title,
                          titleLines: 3,
                          onTap: () => openLink(
                            context,
                            '${map.link}',
                            title: 'Map of ${mapName(map)}',
                          ),
                        ),
                    ],
                  )
                else if (state.valueOrNull != null)
                  const RidgeEmpty(
                    compact: true,
                    icon: PhosphorIconsDuotone.mapTrifold,
                    title: 'No maps right now',
                    message: 'UCT’s shuttle page has no route maps today.',
                  ),
                LiveSourceLine(feed),
                LiveMissingNote(feed, what: 'Route maps'),
              ],
            );
          },
        ),
      ],
    );
  }

  /// [map] as in the middle of a sentence: "all routes", "Route 1: Claremont".
  static String mapName(JammieMap map) =>
      map.numbers.isEmpty ? 'all routes' : map.title;
}
