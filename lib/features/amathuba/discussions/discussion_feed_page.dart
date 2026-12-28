import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/course_tools_api.dart';
import '../../../core/campus_clock.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/subjects/course_scene.dart';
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
import 'post_arrival.dart';

/// Brings in what is at [index] of the list and begins with [post]. Without an
/// index it is the post itself, which the page can then find again.
typedef PlacePost = Widget Function(
  AmathubaDiscussionPost post,
  int? index,
  Widget child,
);

/// How a post comes onto the page: with everything else that was loaded, by
/// itself while the page is open, or because the student has just sent it.
enum _Entrance { loaded, late, sent }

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
    void Function(AmathubaDiscussionPost post) show,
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

  /// How each of them does. Decided once, so that a post keeps its state.
  final entrances = <String, ({_Entrance how, int order})>{};

  /// What a later answer has just brought, in the order of the page.
  List<String> late = const [];
  late Set<String>? known = feed.items.isEmpty ? null : _posts;

  /// Where each post is, once it has been built.
  final places = <String, GlobalKey>{};
  late String? shown = feed.lastSent;

  /// The post that is being answered, and how far down the page it ends.
  ({String id, double end})? answered;

  /// How much of the page can be seen.
  double? room;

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

  Set<String> get _posts => {...feed.items.keys, ...feed.sent.keys};

  /// Tells what was here before from what has just come.
  void _compare() {
    final now = _posts;
    final before = known;
    if (before == null) {
      if (!feed.busy && feed.error == null) known = now;
      return;
    }
    if (before.containsAll(now)) return;
    known = {...before, ...now};
    final arrived = late = [
      for (final post in feed.posts)
        if (!before.contains(post.id)) post.id,
    ];
    // What is built after this frame is further down, and simply there.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (identical(late, arrived)) late = const [];
    });
  }

  void _changed() {
    _compare();
    _target();
    setState(() {});
    if (feed.lastSent == shown) return;
    shown = feed.lastSent;
    final sent = feed.lastSent;
    if (sent == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _show(sent));
  }

  /// The keyboard comes up and the composer grows. The end of what is being
  /// answered stays above them.
  bool _roomChanged(ScrollMetricsNotification notification) {
    if (!scroll.hasClients) return false;
    final now = scroll.position.viewportDimension, before = room;
    room = now;
    final end = answered?.end;
    if (end == null || before == null || now >= before) return false;
    final at = math.min(end - now, scroll.position.maxScrollExtent);
    if (scroll.offset < at) scroll.jumpTo(at);
    return false;
  }

  void _target() {
    final target = feed.target?.id;
    if (target == answered?.id) return;
    final post = target == null
        ? null
        : places[target]?.currentContext?.findRenderObject();
    answered = target == null || post == null
        ? null
        : (
            id: target,
            end:
                RenderAbstractViewport.of(post)
                    .getOffsetToReveal(post, 1)
                    .offset +
                scroll.position.viewportDimension,
          );
  }

  /// A post that unfolded at the end of the page needs more of it.
  void _keepInSight(String id) {
    final place = places[id]?.currentContext;
    if (place == null || !place.mounted) return;
    Scrollable.ensureVisible(
      place,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      duration: RidgeMotion.standard,
      curve: RidgeMotion.curve,
    );
  }

  Future<void> _show(String id) async {
    if (!mounted || !scroll.hasClients) return;
    BuildContext? find() => places[id]?.currentContext;
    // A lazy list has not built the post if it is far from here.
    if (find() == null) {
      final end = feed.thread == null ? 0.0 : scroll.position.maxScrollExtent;
      final step = scroll.position.viewportDimension;
      // A reply to somebody stands further up, below what it answers.
      for (var at = end; at >= 0; at -= step) {
        scroll.jumpTo(at);
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || !scroll.hasClients) return;
        if (find() != null) break;
      }
    }
    final place = find();
    if (place == null || !place.mounted) return;
    await Scrollable.ensureVisible(
      place,
      alignment: id == feed.lastSent ? .45 : .2,
      duration: place.reduceMotion ? Duration.zero : RidgeMotion.emphasized,
      curve: RidgeMotion.curve,
    );
  }

  ({_Entrance how, int order}) _entrance(String id, int index) {
    if (id == feed.lastSent) return (how: _Entrance.sent, order: 0);
    final order = late.indexOf(id);
    return order < 0
        ? (how: _Entrance.loaded, order: index)
        // A whole page of older posts has nothing below it to move.
        : late.length > 8
        ? (how: _Entrance.loaded, order: order)
        : (how: _Entrance.late, order: order);
  }

  Widget _place(AmathubaDiscussionPost post, int? index, Widget child) {
    final entrance = entrances.putIfAbsent(
      post.id,
      () => _entrance(post.id, index ?? 0),
    );
    return KeyedSubtree(
      key: index == null
          ? places.putIfAbsent(post.id, GlobalKey.new)
          : ValueKey(post.id),
      child: switch (entrance.how) {
        _Entrance.sent => JustPosted(
          id: post.id,
          seen: seen,
          onArrived: () => _keepInSight(post.id),
          child: child,
        ),
        _Entrance.late => LatePost(id: post.id, seen: seen, child: child),
        _Entrance.loaded when index != null => FirstSight(
          id: post.id,
          seen: seen,
          order: entrance.order,
          child: child,
        ),
        _Entrance.loaded => child,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final root = feed.root;
    final inThread = root != null;
    final closed = postingClosed(feed.forum, feed.topic, DateTime.now(), now);
    final seed = widget.courseSeed;
    final paint = seed == null ? null : context.rc.coursePaint(seed);
    final gutters = ridgeGutters(context);
    Widget padded(String name, double top, Widget child) => SliverPadding(
      key: ValueKey(name),
      padding: gutters.copyWith(top: top),
      sliver: SliverToBoxAdapter(child: RidgeEntrance(child: child)),
    );

    Widget door({bool bare = false}) => LearningWebButton.row(
      orgUnitId: feed.orgUnitId,
      tool: 'Discussions',
      bare: bare,
    );

    return NotificationListener<ScrollMetricsNotification>(
      onNotification: _roomChanged,
      child: RidgePage(
        title: root?.subject ?? feed.topic.name,
        longTitle: true,
        subtitle: inThread ? null : feed.forum.name,
        paint: paint,
        seed: seed,
        // Low, because what was asked is what leads.
        scene: seed == null || MediaQuery.sizeOf(context).height < 480
            ? null
            : RidgeHeaderScene(
                height: (MediaQuery.sizeOf(context).width * .19).clamp(68, 112),
                builder: (context, clear) => CourseScene(seed, words: clear),
              ),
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
        refreshLabel: inThread
            ? 'Checking for replies'
            : 'Checking for threads',
        bottomBar: closed != null
            ? RidgeActionBar(
                child: Row(
                  children: [
                    RidgeGlyph(
                      PhosphorIconsDuotone.lockKey,
                      color: context.rc.fynbos,
                    ),
                    const SizedBox(width: RidgeSpace.m),
                    Expanded(child: Text(closed, style: context.type.label)),
                  ],
                ),
              )
            : ComposerSpace(
                height: ComposerSpace.of(context),
                child: DiscussionComposer(feed: feed),
              ),
        slivers: [
          ...widget.slivers(
            context,
            now,
            closed == null,
            _place,
            (post) => _show(post.id),
          ),
          if (feed.error case final error? when feed.items.isEmpty)
            padded(
              'failed',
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
              'more',
              RidgeSpace.l,
              RidgeButton(
                label: inThread ? 'Load more posts' : 'Load older threads',
                variant: RidgeButtonStyle.tonal,
                expand: true,
                loading: feed.busy,
                onPressed: _load,
              ),
            ),
          if (feed.items.isNotEmpty) padded('door', 0, door()),
        ],
      ),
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
