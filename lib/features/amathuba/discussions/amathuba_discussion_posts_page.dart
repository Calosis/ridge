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
import 'discussion_byline.dart';
import 'discussion_conversation.dart';
import 'discussion_feed.dart';
import 'discussion_feed_page.dart';
import 'discussion_reply.dart';
import 'discussion_thread.dart';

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
  }

  void _changed() {
    if (!mounted) return;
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
                slivers: (context, now, canPost, place) =>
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
    final gutters = ridgeGutters(context);
    final selected = RidgeListDetail.selected(context);
    Widget padded(double top, Widget child) => SliverPadding(
      padding: gutters.copyWith(top: top),
      sliver: SliverToBoxAdapter(child: child),
    );
    return [
      padded(
        RidgeSpace.l,
        _TopicIntro(client: feed.client, topic: topic, now: now),
      ),
      if (searchable)
        padded(
          0,
          Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.s),
            child: RidgeSearchField(
              hint: 'Search these threads',
              onChanged: (value) => feed.update(() => feed.query = value),
            ),
          ),
        ),
      if (posts.isEmpty && feed.busy)
        padded(RidgeSpace.m, const PostsLoading())
      else if (visible.isEmpty && !feed.busy && feed.error == null)
        padded(
          0,
          posts.isEmpty
              ? LearningBlank(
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
              : LearningBlank(
                  icon: PhosphorIconsRegular.magnifyingGlass,
                  title: 'No matching threads',
                  message: feed.hasMore
                      ? 'Load older threads or change your search.'
                      : 'Try a different subject, name or keyword.',
                ),
        )
      else if (visible.isNotEmpty)
        SliverPadding(
          padding: gutters,
          sliver: RidgeSliverGroup(
            inset: RidgeSpace.l,
            itemCount: visible.length,
            itemBuilder: (context, index) {
              final post = visible[index];
              final row = _ThreadRow(
                post: post,
                feed: feed,
                now: now,
                selected: selected == post.id,
                drafted: conversations[post.id]?.drafted ?? false,
                onTap: () => _open(context, post),
              );
              // The group brings its rows in. Only one that was just sent
              // needs an entrance of its own.
              return post.id == feed.lastSent
                  ? place(post, index, row)
                  : KeyedSubtree(key: ValueKey(post.id), child: row);
            },
          ),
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

/// A thread in its topic: who started it and when, then what it is about.
class _ThreadRow extends StatelessWidget {
  const _ThreadRow({
    required this.post,
    required this.feed,
    required this.now,
    required this.selected,
    required this.drafted,
    required this.onTap,
  });

  final AmathubaDiscussionPost post;
  final DiscussionFeed feed;
  final DateTime now;
  final bool selected;

  /// The student has started a reply in it and not posted it.
  final bool drafted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final preview = post.deleted ? '' : discussionPreview(post.message);
    return SelectableRow(
      selected: selected,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(RidgeSpace.l, 14, RidgeSpace.l, 15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DiscussionByline(
              post: post,
              client: feed.client,
              detail: postAge(post.date, now),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 54, top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!post.deleted)
                    Text(
                      post.subject,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: context.type.lead,
                    ),
                  if (preview.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        preview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.type.meta,
                      ),
                    ),
                  if (post.approval || drafted)
                    Padding(
                      padding: const EdgeInsets.only(top: RidgeSpace.s),
                      child: Wrap(
                        spacing: RidgeSpace.s,
                        runSpacing: RidgeSpace.xs,
                        children: [
                          if (post.approval) const AwaitingApproval(),
                          if (drafted)
                            const RidgeTag(
                              'Your reply isn’t posted yet',
                              icon: PhosphorIconsBold.pencilSimple,
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
