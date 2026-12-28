import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../../../data/amathuba/assignment_deadline.dart';
import '../../../data/portal/student_models.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../assignments/activity_parts.dart';
import '../course_labels.dart';
import '../learning_blank.dart';
import '../learning_course_components.dart';
import '../learning_web_button.dart';
import '../reading/folded_prose.dart';
import '../reading/lecturer_html.dart';
import 'discussion_conversation.dart';
import 'discussion_feed.dart';
import 'discussion_feed_page.dart';
import 'discussion_thread.dart';
import 'thread_row.dart';
import 'topics_seen.dart';

/// A topic: its threads, with the open one beside them where there is room.
/// With [thread], only the conversation inside that one.
class AmathubaDiscussionPostsPage extends StatefulWidget {
  const AmathubaDiscussionPostsPage({
    super.key,
    required this.orgUnitId,
    required this.forum,
    required this.topic,
    this.thread,
    this.client,
    this.courseSeed,
  });

  final OrgUnit orgUnitId;
  final AmathubaDiscussion forum;
  final AmathubaDiscussion topic;
  final AmathubaDiscussionPost? thread;
  final AmathubaClient? client;

  /// Chooses the header's pigment and ridge. Plain paper without it.
  final String? courseSeed;

  @override
  State<AmathubaDiscussionPostsPage> createState() => _DiscussionPostsState();
}

class _DiscussionPostsState extends State<AmathubaDiscussionPostsPage> {
  late final DiscussionFeed feed;

  /// Threads opened from here, with whatever was typed in them.
  final conversations = <String, DiscussionFeed>{};

  /// Up to when the student had seen this topic before they opened it now.
  /// The marks stay as long as the page does.
  DateTime? since;
  bool compared = false;

  Iterable<DiscussionFeed> get all => [feed, ...conversations.values];

  DiscussionFeed _feed(AmathubaDiscussionPost? thread) => DiscussionFeed(
    orgUnitId: widget.orgUnitId,
    forum: widget.forum,
    topic: widget.topic,
    client: widget.client ?? AmathubaClient.instance,
    thread: thread,
  );

  @override
  void initState() {
    super.initState();
    feed = _feed(widget.thread);
    unawaited(feed.load(reset: true, preferCached: true));
    feed.addListener(_changed);
    unawaited(_compare());
  }

  Future<void> _compare() async {
    final seen = TopicsSeen.instance;
    await seen.load();
    if (!mounted) return;
    if (widget.thread case final thread?) {
      await seen.open(thread);
      return;
    }
    setState(() {
      since = seen.since(widget.orgUnitId, widget.topic);
      compared = true;
    });
    _look();
  }

  /// The newest threads are on the page now.
  void _look() {
    if (!compared || feed.busy || feed.thread != null || feed.items.isEmpty) {
      return;
    }
    final newest = feed.items.values
        .map((post) => post.date)
        .nonNulls
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    unawaited(TopicsSeen.instance.look(widget.orgUnitId, widget.topic, newest));
  }

  bool _isNew(AmathubaDiscussionPost post) =>
      TopicsSeen.instance.isNew(post, since);

  void _changed() {
    if (!mounted) return;
    _look();
    assert(
      SchedulerBinding.instance.schedulerPhase !=
          SchedulerPhase.persistentCallbacks,
    );
    setState(() {});
  }

  @override
  void dispose() {
    for (final feed in all) {
      feed.dispose();
    }
    super.dispose();
  }

  void _open(BuildContext context, AmathubaDiscussionPost post) {
    final conversation = conversations.putIfAbsent(
      post.id,
      () => _feed(post)..addListener(_changed),
    );
    unawaited(conversation.load(reset: true));
    if (_isNew(post)) unawaited(TopicsSeen.instance.open(post));
    unawaited(
      RidgeListDetail.open(
        context,
        DiscussionConversation(
          feed: conversation,
          courseSeed: widget.courseSeed,
        ),
        id: post.id,
      ),
    );
  }

  /// Only leaving the topic loses a draft. Between its threads they are kept.
  Future<void> _leave() async {
    final drafts = all.where((feed) => feed.drafted).length;
    if (drafts == 0 || all.any((feed) => feed.sending)) return;
    final leave = await showRidgeConfirm(
      context,
      title: drafts > 1 ? 'Discard $drafts drafts?' : 'Discard your draft?',
      message: 'You haven’t posted what you wrote in ${widget.topic.name} yet.',
      confirm: 'Discard',
      cancel: 'Keep writing',
      danger: true,
    );
    if (!leave || !mounted) return;
    for (final feed in all) {
      feed.discard();
    }
    final navigator = Navigator.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => navigator.maybePop());
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !all.any((feed) => feed.drafted || feed.sending),
    onPopInvokedWithResult: (popped, _) {
      if (!popped) unawaited(_leave());
    },
    child: widget.thread != null
        ? DiscussionConversation(feed: feed, courseSeed: widget.courseSeed)
        : RidgeListDetail(
            placeholder: const Scaffold(
              body: Center(
                child: RidgeEmpty(
                  title: 'No thread open',
                  message: 'Choose a thread to read it here.',
                ),
              ),
            ),
            list: Builder(
              builder: (context) => DiscussionFeedPage(
                feed: feed,
                courseSeed: widget.courseSeed,
                slivers: (context, now, canPost, place, _) =>
                    _threads(context, now, canPost, place),
              ),
            ),
          ),
  );

  List<Widget> _threads(
    BuildContext context,
    DateTime now,
    bool canPost,
    PlacePost place,
  ) {
    final topic = widget.topic;
    final posts = feed.posts;
    final query = feed.query;
    final visible = [
      for (final post in posts)
        if (query.trim().isEmpty ||
            learningMatches(query, [
              post.subject,
              post.author,
              discussionPreview(post.message),
            ]))
          post,
    ];
    final searchable =
        query.isNotEmpty ||
        (posts.isNotEmpty && (posts.length > 5 || feed.hasMore));
    final (answer, detail) = _answer(posts, now);
    final gutters = ridgeGutters(context);
    final selected = RidgeListDetail.selected(context);
    Widget padded(double top, Widget child) => SliverPadding(
      padding: gutters.copyWith(top: top),
      sliver: SliverToBoxAdapter(child: child),
    );
    final waiting = posts.isEmpty && feed.busy;
    final parts = visible.isEmpty
        ? const <({bool quiet, List<AmathubaDiscussionPost> threads})>[]
        : _parts(visible, now);
    return [
      padded(
        RidgeSpace.l,
        _TopicIntro(client: feed.client, topic: topic, now: now),
      ),
      padded(
        0,
        // The threads below come in while the placeholder goes.
        RidgeArrival(
          stamp: waiting ? null : (answer, detail, feed.error == null),
          resize: false,
          child: waiting
              ? const Padding(
                  padding: EdgeInsets.only(top: RidgeSpace.m),
                  child: PostsLoading(),
                )
              : posts.isNotEmpty
              ? SearchableAnswer(
                  answer,
                  detail: detail,
                  searchHint: 'Search these threads',
                  query: query,
                  onSearch: searchable
                      ? (value) => feed.update(() => feed.query = value)
                      : null,
                )
              : feed.error == null
              ? LearningBlank(
                  place: canPost ? LearningPlace.talk : LearningPlace.closed,
                  title: 'No threads yet',
                  message: topic.mustPost
                      ? 'Threads may stay hidden until you post one yourself.'
                      : canPost
                      ? 'Start the first one below.'
                      : 'Nothing has been posted here yet.',
                  doors: [
                    LearningWebButton.row(
                      orgUnitId: feed.orgUnitId,
                      tool: 'Discussions',
                      bare: true,
                    ),
                  ],
                )
              : const SizedBox(width: double.infinity),
        ),
      ),
      if (posts.isNotEmpty && visible.isEmpty && !feed.busy)
        padded(
          0,
          RidgeEntrance(
            child: LearningBlank(
              place: LearningPlace.search,
              title: 'No matching threads',
              message: feed.hasMore
                  ? 'Load older threads or change your search.'
                  : 'Try a different subject, name or keyword.',
            ),
          ),
        ),
      for (final part in parts) ...[
        if (part.quiet)
          SliverArrival(
            key: const ValueKey('earlier'),
            sliver: padded(0, const RidgeSection('Earlier')),
          ),
        SliverPadding(
          key: ValueKey(part.quiet),
          padding: gutters,
          sliver: RidgeSliverGroup(
            inset: ThreadRow.inset,
            itemCount: part.threads.length,
            findChildIndex: (key) {
              final index = part.threads.indexWhere(
                (post) => key == ValueKey(post.id),
              );
              return index < 0 ? null : index;
            },
            itemBuilder: (context, index) {
              final post = part.threads[index];
              final row = ThreadRow(
                post: post,
                client: feed.client,
                now: now,
                isNew: _isNew(post),
                quiet: part.quiet,
                selected: selected == post.id,
                drafted: conversations[post.id]?.drafted ?? false,
                onTap: () => _open(context, post),
              );
              // The page looks for the one that was just sent.
              return place(
                post,
                index,
                post.id == feed.lastSent ? place(post, null, row) : row,
              );
            },
          ),
        ),
      ],
    ];
  }

  /// What is new to the student, or else how much was said this week.
  (String, String?) _answer(List<AmathubaDiscussionPost> posts, DateTime now) {
    final week = posts.where((post) => isThisWeek(post, now)).length;
    final fresh = posts.where(_isNew).length;
    final thisWeek = threadsThisWeek(
      week,
      open: feed.hasMore && week == posts.length,
    );
    return fresh == 0
        ? (thisWeek, null)
        : (newThreads(fresh), 'Since you last looked here · $thisWeek');
  }

  /// This week first, and what is older a step back. Without both there is
  /// nothing to tell apart.
  List<({bool quiet, List<AmathubaDiscussionPost> threads})> _parts(
    List<AmathubaDiscussionPost> threads,
    DateTime now,
  ) {
    bool recent(AmathubaDiscussionPost post) =>
        post.id == feed.lastSent || isThisWeek(post, now);
    if (feed.query.trim().isNotEmpty ||
        threads.every(recent) ||
        !threads.any(recent)) {
      return [(quiet: false, threads: threads)];
    }
    return [
      (quiet: false, threads: threads.where(recent).toList()),
      (
        quiet: true,
        threads: [
          for (final post in threads)
            if (!recent(post)) post,
        ],
      ),
    ];
  }
}

/// What the topic is for, and what there is to know before posting in it.
class _TopicIntro extends StatelessWidget {
  const _TopicIntro({
    required this.client,
    required this.topic,
    required this.now,
  });

  final AmathubaClient client;
  final AmathubaDiscussion topic;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final start = topic.start == null ? null : uctTime(topic.start!);
    final end = topic.end == null ? null : uctTime(topic.end!);
    final dates = [
      if (start != null && start.isAfter(now))
        'Opens ${inSentence(plainDeadline(topic.start!, now))}',
      if (end != null)
        '${end.isAfter(now) ? 'Closes' : 'Closed'} ${inSentence(plainDeadline(topic.end!, now))}',
    ];
    final facts = [
      if (topic.approval) 'Posts may need approval before they appear',
      if (topic.mustPost && topic.canPost(DateTime.now()))
        'You may need to post before you can see other threads',
    ];
    final described = !lecturerHtmlIsEmpty(topic.description);
    if (!described && dates.isEmpty && facts.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: RidgeSpace.l),
      child: RidgeCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            for (final date in dates)
              ActivityFact(
                date,
                icon: PhosphorIconsFill.clock,
                style: context.type.label,
              ),
            for (final fact in facts)
              ActivityFact(fact, icon: PhosphorIconsFill.info),
            if (described) FoldedProse(topic.description, client: client),
          ],
        ),
      ),
    );
  }
}
