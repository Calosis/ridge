import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../data/live/live.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_skeleton.dart';
import '../campus_info/uct_text.dart';

/// How to join, or how to start a society: one part of a UCT page, in UCT's
/// words. Read only; every form stays with UCT.
class ClubGuidePage<T extends Object> extends StatelessWidget {
  const ClubGuidePage({
    super.key,
    required this.store,
    required this.title,
    required this.hue,
    required this.feed,
    required this.sections,
    this.before,
  });

  final CampusStore store;
  final String title;
  final RidgeHue hue;
  final LiveFeed<T> feed;
  final List<LiveSection> Function(T page) sections;

  /// What has to be known first, such as that sign-up is closed.
  final Widget? before;

  @override
  Widget build(BuildContext context) {
    final paint = context.rc.paint(hue);
    return LiveBuilder(
      feed: feed,
      builder: (context, state) {
        final page = state.valueOrNull;
        return RidgePage(
          title: title,
          paint: paint,
          onRefresh: () => refreshLive(context, [feed]),
          children: [
            const SizedBox(height: RidgeSpace.s),
            ?before,
            if (page != null) ...[
              UctText(
                sections(page),
                title: 'In UCT’s words',
                store: store,
                paint: paint,
              ),
            ] else if (state is LiveWaiting)
              const RidgeLoadingCards(count: 2),
            LiveMissingNote(feed, what: title),
            LiveSourceLine(feed),
          ],
        );
      },
    );
  }
}
