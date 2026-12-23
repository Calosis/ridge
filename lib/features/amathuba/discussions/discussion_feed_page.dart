import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/course_tools_api.dart';
import '../../../core/campus_clock.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_skeleton.dart';
import '../assignments/activity_parts.dart';
import '../learning_blank.dart';
import '../learning_content.dart';
import '../learning_web_button.dart';
import 'discussion_byline.dart';
import 'discussion_composer.dart';
import 'discussion_feed.dart';
import 'discussion_reply.dart';
import 'discussion_thread.dart';

/// Puts one post in the list, with its entrance.
typedef PlacePost = Widget Function(
  AmathubaDiscussionPost post,
  int index,
  Widget child,
);

/// The page around a [DiscussionFeed]: its header, what could not be loaded,
/// older posts, and the composer or the reason there is none.
class DiscussionFeedPage extends StatefulWidget {
  const DiscussionFeedPage({
    super.key,
    required this.feed,
    required this.slivers,
    this.courseSeed,
  });

  final DiscussionFeed feed;
  final String? courseSeed;
  final List<Widget> Function(
    BuildContext context,
    DateTime now,
    bool canPost,
    PlacePost place,
  )
  slivers;

  @override
  State<DiscussionFeedPage> createState() => _DiscussionFeedPageState();
}

class _DiscussionFeedPageState extends State<DiscussionFeedPage> {
  DiscussionFeed get feed => widget.feed;

  final scroll = ScrollController();

  /// Posts that have made their entrance already.
  final seen = <String>{};
  final sentKey = GlobalKey();
  late String? shown = feed.lastSent;

  @override
  void initState() {
    super.initState();
    feed.addListener(_changed);
  }

  @override
  void dispose() {
    feed.removeListener(_changed);
    scroll.dispose();
    super.dispose();
  }

  /// The student asked, and the posts that are here stay whatever comes of it.
  Future<void> _load({bool reset = false}) async {
    await feed.load(reset: reset);
    if (!mounted || feed.items.isEmpty) return;
    if (feed.error case final error?) {
      showLearningTrouble(
        context,
        error,
        onRetry: () {
          if (mounted) _load(reset: reset || !feed.hasMore);
        },
      );
    }
  }

  void _changed() {
    setState(() {});
    if (feed.lastSent == shown) return;
    shown = feed.lastSent;
    WidgetsBinding.instance.addPostFrameCallback((_) => _showSent());
  }

  Future<void> _showSent() async {
    if (!mounted || !scroll.hasClients) return;
    // A lazy list has not built the new post if it is far from here.
    if (sentKey.currentContext == null) {
      scroll.jumpTo(feed.thread == null ? 0 : scroll.position.maxScrollExtent);
      await WidgetsBinding.instance.endOfFrame;
    }
    final place = sentKey.currentContext;
    if (place == null || !place.mounted) return;
    await Scrollable.ensureVisible(
      place,
      alignment: .6,
      duration: place.reduceMotion ? Duration.zero : RidgeMotion.emphasized,
      curve: RidgeMotion.curve,
    );
  }

  Widget _place(AmathubaDiscussionPost post, int index, Widget child) =>
      post.id == feed.lastSent
      ? KeyedSubtree(
          key: sentKey,
          child: JustPosted(id: post.id, seen: seen, child: child),
        )
      : FirstSight(
          key: ValueKey(post.id),
          id: post.id,
          seen: seen,
          order: index,
          child: child,
        );

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final root = feed.root;
    final inThread = root != null;
    final closed = postingClosed(feed.forum, feed.topic, DateTime.now(), now);
    final seed = widget.courseSeed;
    final paint = seed == null ? null : context.rc.coursePaint(seed);
    final gutters = ridgeGutters(context);
    Widget padded(double top, Widget child) => SliverPadding(
      padding: gutters.copyWith(top: top),
      sliver: SliverToBoxAdapter(child: child),
    );

    Widget door({bool bare = false}) => LearningWebButton.row(
      orgUnitId: feed.orgUnitId,
      tool: 'Discussions',
      bare: bare,
    );

    return RidgePage(
      title: root?.subject ?? feed.topic.name,
      longTitle: true,
      subtitle: inThread ? null : feed.forum.name,
      paint: paint,
      seed: seed,
      header: root == null
          ? null
          : DiscussionByline(
              post: root,
              client: feed.client,
              detail: '${postAge(root.date, now)} · ${feed.topic.name}',
              onPaint: paint != null,
            ),
      controller: scroll,
      onRefresh: () => _load(reset: true),
      refreshLabel: inThread ? 'Checking for replies' : 'Checking for threads',
      bottomBar: closed != null
          ? RidgeActionBar(
              child: ActivityFact(
                closed,
                icon: PhosphorIconsFill.lockSimple,
                style: context.type.body.copyWith(color: context.rc.ink2),
              ),
            )
          : ComposerSpace(
              height: ComposerSpace.of(context),
              child: DiscussionComposer(feed: feed),
            ),
      slivers: [
        ...widget.slivers(context, now, closed == null, _place),
        if (feed.error case final error? when feed.items.isEmpty)
          padded(
            RidgeSpace.l,
            LearningBlank.failed(
              learningError(error),
              title: inThread
                  ? 'Couldn’t load the replies'
                  : 'Couldn’t load the threads',
              onRetry: () => unawaited(_load(reset: true)),
              doors: [door(bare: true)],
            ),
          ),
        if (feed.hasMore && feed.items.isNotEmpty)
          padded(
            RidgeSpace.l,
            RidgeButton(
              label: inThread ? 'Load more posts' : 'Load older threads',
              variant: RidgeButtonStyle.tonal,
              expand: true,
              loading: feed.busy,
              onPressed: _load,
            ),
          ),
        if (feed.items.isNotEmpty) padded(0, door()),
      ],
    );
  }
}

class PostsLoading extends StatelessWidget {
  const PostsLoading({super.key});

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: Column(
      children: [
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 30),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SkeletonBlock(width: 42, height: 42, radius: 21),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 5),
                      const SkeletonBlock(width: 118, height: 13),
                      const SizedBox(height: 8),
                      const SkeletonBlock(width: 74, height: 11),
                      const SizedBox(height: 17),
                      const SkeletonBlock(height: 13),
                      const SizedBox(height: 9),
                      FractionallySizedBox(
                        widthFactor: i.isEven ? .7 : .45,
                        child: const SkeletonBlock(height: 13),
                      ),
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
