import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../../../core/campus_clock.dart';
import '../../../data/amathuba/assignment_deadline.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_navigation.dart';
import '../../../ui/ridge_skeleton.dart';
import '../assignments/activity_parts.dart';
import '../course_labels.dart';
import '../learning_blank.dart';
import '../learning_content.dart';
import '../learning_course_components.dart';
import '../learning_web_button.dart';
import '../reading/learning_prose.dart';
import 'amathuba_discussion_posts_page.dart';
import 'discussion_byline.dart';
import 'discussion_thread.dart';

/// Topics are null when only that forum failed to load.
typedef _Forum = ({AmathubaDiscussion forum, List<AmathubaDiscussion>? topics});

/// Every forum with its topics under it, and the newest thread in each.
class AmathubaDiscussionsPane extends StatelessWidget {
  const AmathubaDiscussionsPane({
    super.key,
    required this.orgUnitId,
    this.client,
    this.courseSeed,
    this.padding = coursePagePadding,
  });

  final OrgUnit orgUnitId;
  final AmathubaClient? client;

  /// Chooses the pigment and ridge of the pages opened from here.
  final String? courseSeed;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final api = client ?? AmathubaClient.instance;
    Future<List<_Forum>> load({bool preferCached = false}) async {
      final forums = await api.discussionForums(
        orgUnitId,
        preferCached: preferCached,
      );
      final topics = List<List<AmathubaDiscussion>?>.filled(
        forums.length,
        null,
      );
      await _inTurns(forums.indexed, (entry) async {
        try {
          topics[entry.$1] = await api.discussionTopics(
            orgUnitId,
            entry.$2.id,
            preferCached: preferCached,
          );
        } on Exception catch (error) {
          if (error is AmathubaException && error.signInRequired) rethrow;
          // Keep the forum on the page, where its topics can be retried.
        }
      });
      return [
        for (final (index, forum) in forums.indexed)
          (forum: forum, topics: topics[index]),
      ];
    }

    return LearningLoad<List<_Forum>>(
      title: 'Discussions',
      embedded: true,
      load: load,
      loadInitial: () => load(preferCached: true),
      initialLoading: const _DiscussionsLoading(),
      errorAction: LearningWebButton.row(
        orgUnitId: orgUnitId,
        tool: 'Discussions',
        bare: true,
      ),
      padding: padding,
      content: (forums) => [
        _DiscussionBrowser(
          orgUnitId: orgUnitId,
          forums: forums,
          client: api,
          courseSeed: courseSeed,
        ),
      ],
    );
  }
}

/// Four requests at a time, so a course with many topics stays polite.
Future<void> _inTurns<T>(
  Iterable<T> items,
  Future<void> Function(T item) run,
) async {
  final next = items.iterator;
  await Future.wait(
    List.generate(4, (_) async {
      while (next.moveNext()) {
        await run(next.current);
      }
    }),
  );
}

class _DiscussionBrowser extends StatefulWidget {
  const _DiscussionBrowser({
    required this.orgUnitId,
    required this.forums,
    required this.client,
    required this.courseSeed,
  });

  final OrgUnit orgUnitId;
  final List<_Forum> forums;
  final AmathubaClient client;
  final String? courseSeed;

  @override
  State<_DiscussionBrowser> createState() => _DiscussionBrowserState();
}

class _DiscussionBrowserState extends State<_DiscussionBrowser> {
  /// By topic. Missing while it loads, null when it could not be read.
  final activity = <String, TopicActivity?>{};
  final retried = <String, List<AmathubaDiscussion>>{};
  final retrying = <String>{};
  int revision = 0;
  int? session;
  String query = '';

  String _key(AmathubaDiscussion forum, AmathubaDiscussion topic) =>
      '${forum.id}:${topic.id}';

  List<AmathubaDiscussion>? _topics(_Forum entry) =>
      entry.topics ?? retried[entry.forum.id];

  @override
  void initState() {
    super.initState();
    unawaited(_loadActivity(preferCached: true));
  }

  @override
  void didUpdateWidget(covariant _DiscussionBrowser old) {
    super.didUpdateWidget(old);
    final moved =
        old.orgUnitId != widget.orgUnitId || old.client != widget.client;
    if (moved || old.forums != widget.forums) {
      retried.clear();
      unawaited(_loadActivity(forget: moved));
    }
  }

  Future<void> _loadActivity({
    bool forget = false,
    bool preferCached = false,
  }) async {
    final run = ++revision;
    if (forget || session != widget.client.sessionRevision) activity.clear();
    session = widget.client.sessionRevision;
    await _inTurns([
      for (final entry in widget.forums)
        for (final topic in _topics(entry) ?? const <AmathubaDiscussion>[])
          (entry.forum, topic),
    ], (pair) => _loadTopic(pair.$1, pair.$2, run, preferCached: preferCached));
  }

  Future<void> _loadTopic(
    AmathubaDiscussion forum,
    AmathubaDiscussion topic,
    int run, {
    bool preferCached = false,
  }) async {
    if (!mounted || run != revision) return;
    TopicActivity? result;
    try {
      result = TopicActivity(
        await widget.client.discussionPosts(
          widget.orgUnitId,
          forum.id,
          topic.id,
          preferCached: preferCached,
        ),
      );
    } catch (_) {
      // The topic still opens; only its newest thread is unknown.
    }
    if (mounted && run == revision) {
      setState(() => activity[_key(forum, topic)] = result);
    }
  }

  Future<void> _retry(AmathubaDiscussion forum) async {
    if (!retrying.add(forum.id)) return;
    setState(() {});
    final run = revision;
    List<AmathubaDiscussion>? topics;
    try {
      topics = await widget.client.discussionTopics(widget.orgUnitId, forum.id);
    } catch (_) {
      // The note stays, with its button.
    }
    if (!mounted) return;
    setState(() {
      retrying.remove(forum.id);
      if (topics != null && run == revision) retried[forum.id] = topics;
    });
    if (topics == null || run != revision) return;
    await _inTurns(topics, (topic) => _loadTopic(forum, topic, run));
  }

  Future<void> _open(AmathubaDiscussion forum, AmathubaDiscussion topic) async {
    final run = revision;
    await ridgePush(
      context,
      AmathubaDiscussionPostsPage(
        orgUnitId: widget.orgUnitId,
        forum: forum,
        topic: topic,
        client: widget.client,
        courseSeed: widget.courseSeed,
      ),
    );
    // The page of the topic has mostly just read it.
    await _loadTopic(forum, topic, run, preferCached: true);
  }

  (String, String?) _answer(DateTime now) {
    final all = [
      for (final entry in widget.forums)
        for (final topic in _topics(entry) ?? const <AmathubaDiscussion>[])
          (topic, _key(entry.forum, topic)),
    ];
    if (all.any((entry) => !activity.containsKey(entry.$2))) {
      return ('Discussions', 'Looking for new threads');
    }
    if (widget.forums.any((entry) => _topics(entry) == null) ||
        all.any((entry) => activity[entry.$2] == null)) {
      return ('Discussions', null);
    }

    var count = 0;
    var open = false;
    (AmathubaDiscussion, AmathubaDiscussionPost)? newest;
    for (final (topic, key) in all) {
      final seen = activity[key]!;
      final week = seen.thisWeek(now);
      count += week;
      open |= seen.more && week >= 50;
      final post = seen.newest;
      if (post != null &&
          (newest == null || post.date!.isAfter(newest.$2.date!))) {
        newest = (topic, post);
      }
    }
    if (newest == null) return ('No threads yet', null);
    return (
      count == 0
          ? 'No new threads this week'
          : count == 1
          ? '1 new thread this week'
          : '$count${open ? '+' : ''} new threads this week',
      'Newest: ${inSentence(postAge(newest.$2.date, now))}, in ${newest.$1.name}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    if (widget.forums.isEmpty) {
      return LearningBlank(
        title: 'No discussions',
        message: 'They show up here when your lecturer opens one on Amathuba.',
        doors: [
          LearningWebButton.row(
            orgUnitId: widget.orgUnitId,
            tool: 'Discussions',
            bare: true,
          ),
        ],
      );
    }

    final total = widget.forums.fold(
      0,
      (sum, entry) => sum + (_topics(entry)?.length ?? 0),
    );
    final sections = [
      for (final entry in widget.forums)
        (
          entry: entry,
          topics: [
            for (final topic in _topics(entry) ?? const <AmathubaDiscussion>[])
              if (learningMatches(query, [
                topic.name,
                discussionPreview(topic.description),
                entry.forum.name,
              ]))
                topic,
          ],
        ),
    ].where((s) => query.trim().isEmpty || s.topics.isNotEmpty).toList();
    final (answer, detail) = _answer(now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchableAnswer(
          answer,
          detail: detail,
          searchHint: 'Search topics',
          query: query,
          onSearch: total > 5 || query.isNotEmpty
              ? (value) => setState(() => query = value)
              : null,
        ),
        ActivitySwitch(
          value: sections
              .map((s) => '${s.entry.forum.id}/${s.topics.length}')
              .join(' '),
          child: sections.isEmpty
              ? const LearningBlank(
                  icon: PhosphorIconsRegular.magnifyingGlass,
                  title: 'No matching topics',
                  message: 'Try a different title or keyword.',
                )
              : RidgeColumns(
                  flow: true,
                  minWidth: activityColumn,
                  gap: RidgeSpace.xl,
                  runGap: 20,
                  children: [
                    for (final section in sections)
                      _ForumSection(
                        client: widget.client,
                        forum: section.entry.forum,
                        failed: _topics(section.entry) == null,
                        retrying: retrying.contains(section.entry.forum.id),
                        onRetry: () => _retry(section.entry.forum),
                        children: [
                          for (final topic in section.topics)
                            _TopicRow(
                              key: ValueKey(topic.id),
                              forum: section.entry.forum,
                              topic: topic,
                              loaded: activity.containsKey(
                                _key(section.entry.forum, topic),
                              ),
                              activity:
                                  activity[_key(section.entry.forum, topic)],
                              client: widget.client,
                              now: now,
                              onTap: () => _open(section.entry.forum, topic),
                            ),
                        ],
                      ),
                  ],
                ),
        ),
        LearningWebButton.row(orgUnitId: widget.orgUnitId, tool: 'Discussions'),
      ],
    );
  }
}

class _ForumSection extends StatelessWidget {
  const _ForumSection({
    required this.client,
    required this.forum,
    required this.failed,
    required this.retrying,
    required this.onRetry,
    required this.children,
  });

  final AmathubaClient client;
  final AmathubaDiscussion forum;
  final bool failed;
  final bool retrying;
  final VoidCallback onRetry;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final about = discussionPreview(forum.description);
    // One short line can stand here. House rules are read on request.
    final short =
        about.length <= 60 &&
        !RegExp('<(a|img|ul|ol|table)\\b').hasMatch(forum.description);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeSection(
          forum.name,
          first: true,
          action: short ? null : 'About',
          onAction: () => showRidgeSheet<void>(
            context,
            title: forum.name,
            builder: (_) => LearningProse(forum.description, client: client),
          ),
        ),
        if (short && about.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.m),
            child: Text(about, style: context.type.meta),
          ),
        if (failed)
          RidgeNote(
            'Couldn’t load the topics in this forum.',
            action: retrying ? 'Trying again' : 'Try again',
            onAction: retrying ? null : onRetry,
          )
        else if (children.isEmpty)
          const RidgeGroup(
            children: [
              RidgeRow(
                icon: PhosphorIconsDuotone.chatCircle,
                title: 'No topics yet',
              ),
            ],
          )
        else
          RidgeGroup(inset: 66, children: children),
      ],
    );
  }
}

class _TopicRow extends StatelessWidget {
  const _TopicRow({
    super.key,
    required this.forum,
    required this.topic,
    required this.loaded,
    required this.activity,
    required this.client,
    required this.now,
    required this.onTap,
  });

  final AmathubaDiscussion forum;
  final AmathubaDiscussion topic;
  final bool loaded;
  final TopicActivity? activity;
  final AmathubaClient client;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final newest = activity?.newest;
    final closed = postingClosed(forum, topic, DateTime.now(), now) != null;
    final week = activity?.thisWeek(now) ?? 0;
    final stacked = largeText(context);
    final age = newest == null
        ? null
        : Text(
            shortAge(newest.date!, now),
            style: context.type.micro.copyWith(
              color: week > 0 ? c.link : c.ink3,
            ),
          );
    return RidgePress(
      onTap: onTap,
      depth: .985,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSwitcher(
              duration: RidgeMotion.standard,
              child: newest == null
                  ? const _NoThreads()
                  : DiscussionAvatar(
                      key: ValueKey(newest.id),
                      post: newest,
                      client: client,
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          topic.name,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: context.type.lead,
                        ),
                      ),
                      if (age != null && !stacked)
                        Padding(
                          padding: const EdgeInsets.only(left: 10, top: 2),
                          child: age,
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  _line(context, newest),
                  if (age != null && stacked) age,
                  if (week > 1 || topic.group || closed)
                    Padding(
                      padding: const EdgeInsets.only(top: RidgeSpace.s),
                      child: Wrap(
                        spacing: RidgeSpace.s,
                        runSpacing: RidgeSpace.xs,
                        children: [
                          if (week > 1)
                            RidgeTag(
                              '$week${activity!.more && week >= 50 ? '+' : ''} new this week',
                              color: c.atlantic,
                            ),
                          if (topic.group)
                            const RidgeTag(
                              'Group discussion',
                              icon: PhosphorIconsBold.usersThree,
                            )
                          else if (closed)
                            const RidgeTag(
                              'Read only',
                              icon: PhosphorIconsBold.lockSimple,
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

  /// The newest thread, or what the topic is for while there is none.
  Widget _line(BuildContext context, AmathubaDiscussionPost? newest) {
    final about = discussionPreview(topic.description);
    if (newest != null) {
      return Text.rich(
        key: ValueKey(newest.id),
        TextSpan(
          children: [
            TextSpan(
              text: '${shortName(newest.author)}: ',
              style: context.type.meta.copyWith(
                color: context.rc.ink,
                fontWeight: FontWeight.w500,
              ),
            ),
            TextSpan(text: newest.subject),
          ],
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: context.type.meta,
      );
    }
    return Text(
      about.isNotEmpty
          ? about
          : !loaded
          ? 'Looking for threads'
          : activity == null
          ? 'Newest thread didn’t load'
          : 'No threads yet',
      key: ValueKey(loaded),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: context.type.meta,
    );
  }
}

/// Holds the place of a writer until there is one.
class _NoThreads extends StatelessWidget {
  const _NoThreads();

  @override
  Widget build(BuildContext context) => Container(
    width: DiscussionAvatar.size,
    height: DiscussionAvatar.size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: context.rc.neutralFill,
    ),
    child: Icon(
      PhosphorIconsRegular.chatCircle,
      size: 19,
      color: context.rc.ink2,
    ),
  );
}

class _DiscussionsLoading extends StatelessWidget {
  const _DiscussionsLoading();

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 9),
        const SkeletonBlock(width: 236, height: 26, radius: RidgeRadius.tag),
        const SizedBox(height: 13),
        const SkeletonBlock(width: 190),
        const SizedBox(height: 40),
        for (var i = 0; i < 2; i++) ...[
          SkeletonBlock(
            width: i == 0 ? 150 : 110,
            height: 20,
            radius: RidgeRadius.tag,
          ),
          const SizedBox(height: 16),
          SkeletonBlock(
            width: double.infinity,
            height: i == 0 ? 210 : 140,
            radius: RidgeRadius.card,
          ),
          const SizedBox(height: 34),
        ],
      ],
    ),
  );
}
