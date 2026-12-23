import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/campus_info/uct_files.dart';
import '../../data/live/live.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';

Future<void> openCampusMaps(BuildContext context, CampusStore store) =>
    ridgePush<void>(context, UctFilesPage.maps(store: store));

Future<void> openHandbooks(BuildContext context, CampusStore store) =>
    ridgePush<void>(context, UctFilesPage.handbooks(store: store));

/// The files on a page of UCT. Each opens in Ridge, and is fetched only then.
class UctFilesPage extends StatelessWidget {
  const UctFilesPage.maps({super.key, required this.store})
    : source = campusMapsSource,
      title = 'Campus maps',
      missing = 'Campus maps',
      icon = PhosphorIconsDuotone.mapTrifold,
      hue = RidgeHue.kelp;

  const UctFilesPage.handbooks({super.key, required this.store})
    : source = handbooksSource,
      title = 'UCT handbooks',
      missing = 'UCT’s handbooks',
      icon = PhosphorIconsDuotone.bookOpenText,
      hue = RidgeHue.atlantic;

  final CampusStore store;
  final LiveSource<List<UctFileGroup>> source;
  final String title;

  /// What could not be loaded. See [LiveMissingNote.what].
  final String missing;
  final IconData icon;
  final RidgeHue hue;

  @override
  Widget build(BuildContext context) {
    final feed = store.live.feed(source);
    return RidgePage(
      title: title,
      onRefresh: () => refreshLive(context, [feed]),
      children: [
        LiveBuilder(
          feed: feed,
          builder: (context, state) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state is LiveWaiting<List<UctFileGroup>>)
                const RidgeSkeleton(
                  child: SkeletonBlock(width: double.infinity, height: 372),
                ),
              for (final (index, group)
                  in (state.valueOrNull ?? const <UctFileGroup>[]).indexed) ...[
                if (group.heading.isNotEmpty)
                  RidgeSection(group.heading, first: index == 0),
                RidgeGroup(
                  children: [
                    for (final file in group.files)
                      RidgeRow(
                        icon: icon,
                        color: context.rc.paint(hue).tone,
                        title: file.title,
                        titleLines: 3,
                        subtitle: file.detail,
                        onTap: () => openLink(
                          context,
                          '${file.link}',
                          title: file.title,
                        ),
                      ),
                  ],
                ),
              ],
              LiveSourceLine(feed),
              LiveMissingNote(feed, what: missing),
            ],
          ),
        ),
      ],
    );
  }
}
