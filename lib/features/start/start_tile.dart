import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/start/start_plan.dart';
import '../../data/start/start_task.dart';
import '../../ui/landscape/start/start_scene.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_navigation.dart';
import '../today/tiles/tile_frame.dart';
import 'start_now.dart';
import 'start_page.dart';
import 'start_words.dart';

/// On Home until lectures have started: what comes next, and how far one is.
class StartTile extends StatelessWidget {
  const StartTile({super.key, required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final feeds = StartNow.feedsOf(store, now);
    return Stack(
      children: [
        // Asks each page again when it has aged. They show nothing.
        for (final feed in feeds)
          LiveBuilder<Object>(
            key: ValueKey(feed.source.id),
            feed: feed,
            builder: (_, _) => const SizedBox.shrink(),
          ),
        ListenableBuilder(
          listenable: Listenable.merge([...feeds, store.startList]),
          builder: (context, _) => _tile(context, StartNow.of(store, now), now),
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, StartNow start, DateTime now) {
    final plan = start.plan, next = plan?.next(now);
    final (picture, title, detail) = switch ((plan, next)) {
      (null, _) => (
        StartTask.register,
        'What to do before lectures',
        'Registration, student card, Wi-Fi and more',
      ),
      (_, null) => (StartTask.lectures, 'Everything is done', ''),
      (final plan?, final StartStep next) => (
        next.task,
        'Next: ${_inSentence(startTitle(next.task))}',
        startSoonWords(next, now, plan.year),
      ),
    };
    return SmallTile(
      name: [
        'Start of the year',
        // It stays in one piece on a narrow phone.
        if (plan != null) startProgress(plan).replaceAll(' ', '\u00A0'),
      ].join(' · '),
      spoken: [title, if (detail.isNotEmpty) detail].join('. '),
      picture: StartPiece(picture),
      onTap: () => ridgePush<void>(context, StartPage(store: store)),
      child: TileWords(title, detail: detail),
    );
  }

  /// "Register" as it stands after "Next:". Names keep their capital.
  static String _inSentence(String title) =>
      title[0].toLowerCase() + title.substring(1);
}
