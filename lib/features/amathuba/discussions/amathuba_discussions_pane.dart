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
import 'discussion_thread.dart';
import 'newest_voice.dart';
import 'topic_row.dart';
import 'topics_seen.dart';

/// Topics are null when only that forum failed to load.
typedef _Forum = ({AmathubaDiscussion forum, List<AmathubaDiscussion>? topics});

/// Who wrote last and about what, then every forum with its topics.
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

  /// Every topic has been read once. Until then nobody can say which thread is
  /// the newest, so a placeholder keeps its room instead of the rows below
  /// making way for one after the other.
  bool compared = false;

  /// Whether the student was here before, so that "new" has a beginning. It
  /// stays as it was when the list was opened.
  bool returning = false;

  String _key(AmathubaDiscussion forum, AmathubaDiscussion topic) =>
      '${forum.id}:${topic.id}';

  List<AmathubaDiscussion>? _topics(_Forum entry) =>
      entry.topics ?? retried[entry.forum.id];

  @override
  void initState() {
    super.initState();
    TopicsSeen.instance.addListener(_seenChanged);
    unawaited(_loadActivity(preferCached: true));
  }

  @override
  void dispose() {
    TopicsSeen.instance.removeListener(_seenChanged);
    super.dispose();
  }

  void _seenChanged() {
    if (mounted) setState(() {});
  }

  Iterable<(AmathubaDiscussion, AmathubaDiscussion)> get _all => [
    for (final entry in widget.forums)
      for (final topic in _topics(entry) ?? const <AmathubaDiscussion>[])
        (entry.forum, topic),
  ];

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
    final seen = TopicsSeen.instance;
    if (forget || session != widget.client.sessionRevision) {
      activity.clear();
      returning = false;
      compared = false;
    }
    session = widget.client.sessionRevision;
    final topics = _all.toList();
    if (topics.isEmpty) return;
    await Future.wait([
      seen.load().then((_) {
        if (!mounted || run != revision) return;
        final before = seen.since(widget.orgUnitId, topics.first.$2) != null;
        if (before != returning) setState(() => returning = before);
      }),
      _inTurns(
        topics,
        (pair) => _loadTopic(pair.$1, pair.$2, run, preferCached: preferCached),
      ),
    ]);
    if (!mounted || run != revision) return;
    await seen.begin(
      widget.orgUnitId,
      _newest?.$3.date,
      DateTime.now().toUtc(),
    );
  }

  /// The newest thread of all, with where it is.
  (AmathubaDiscussion, AmathubaDiscussion, AmathubaDiscussionPost)?
  get _newest {
    (AmathubaDiscussion, AmathubaDiscussion, AmathubaDiscussionPost)? newest;
    for (final (forum, topic) in _all) {
      final post = activity[_key(forum, topic)]?.newest;
      if (post != null &&
          (newest == null || post.date!.isAfter(newest.$3.date!))) {
        newest = (forum, topic, post);
      }
    }
    return newest;
  }

  int? _fresh(AmathubaDiscussion forum, AmathubaDiscussion topic) {
    if (!returning) return null;
    final seen = TopicsSeen.instance;
    final since = seen.since(widget.orgUnitId, topic);
    return activity[_key(forum, topic)]?.count(
      (thread) => seen.isNew(thread, since),
    );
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
      setState(() {
        activity[_key(forum, topic)] = result;
        compared |= _all.every((e) => activity.containsKey(_key(e.$1, e.$2)));
      });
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

  Future<void> _open(
    AmathubaDiscussion forum,
    AmathubaDiscussion topic, [
    AmathubaDiscussionPost? thread,
  ]) async {
    final run = revision;
    await ridgePush(
      context,
      AmathubaDiscussionPostsPage(
        orgUnitId: widget.orgUnitId,
        forum: forum,
        topic: topic,
        thread: thread,
        client: widget.client,
        courseSeed: widget.courseSeed,
      ),
    );
    // The page of the topic has mostly just read it.
    await _loadTopic(forum, topic, run, preferCached: true);
  }

  (String, String?) _answer(DateTime now, {required bool leads}) {
    if (_all.any((entry) => !activity.containsKey(_key(entry.$1, entry.$2)))) {
      return ('Discussions', 'Looking for new threads');
    }
    final all = [
      for (final (forum, topic) in _all) activity[_key(forum, topic)],
    ];
    if (widget.forums.any((entry) => _topics(entry) == null) ||
        all.contains(null)) {
      return ('Discussions', null);
    }

    final newest = _newest;
    if (newest == null) return ('No threads yet', null);
    final fresh = [for (final (forum, topic) in _all) _fresh(forum, topic) ?? 0]
        .fold(0, (a, b) => a + b);
    var week = 0;
    var open = false;
    for (final seen in all.nonNulls) {
      final count = seen.thisWeek(now);
      week += count;
      open |= seen.more && count >= 50;
    }
    final thisWeek = threadsThisWeek(week, open: open);
    if (!returning) {
      return (
        thisWeek,
        leads
            ? null
            : 'Newest: ${inSentence(postAge(newest.$3.date, now))}, in ${newest.$2.name}',
      );
    }
    return (
      fresh == 0 ? 'Nothing new' : newThreads(fresh),
      'Since you last looked here · $thisWeek',
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    if (widget.forums.isEmpty) {
      return LearningBlank(
        place: LearningPlace.talk,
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

    final searching = query.trim().isNotEmpty;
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
    ].where((s) => !searching || s.topics.isNotEmpty).toList();
    final waiting = !compared && total > 0 && !searching;
    final newest = waiting ? null : _newest;
    final isNew =
        returning &&
        newest != null &&
        TopicsSeen.instance.isNew(
          newest.$3,
          TopicsSeen.instance.since(widget.orgUnitId, newest.$2),
        );
    final leads =
        newest != null &&
        !searching &&
        (isThisWeek(newest.$3, now) || (_fresh(newest.$1, newest.$2) ?? 0) > 0);
    final (answer, detail) = _answer(now, leads: leads);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeArrival(
          stamp: waiting ? null : (answer, detail),
          child: waiting
              ? const RidgeSkeleton(child: _AnswerLoading())
              : SearchableAnswer(
                  answer,
                  detail: detail,
                  searchHint: 'Search topics',
                  query: query,
                  onSearch: total > 5 || query.isNotEmpty
                      ? (value) => setState(() => query = value)
                      : null,
                ),
        ),
        RidgeArrival(
          stamp: waiting ? null : (leads ? newest.$3.id : '', isNew),
          child: !waiting && !leads
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(bottom: RidgeSpace.xxl),
                  child: ReadableWidth(
                    child: newest == null
                        ? const RidgeSkeleton(child: _VoiceLoading())
                        : NewestVoice(
                            post: newest.$3,
                            topic: newest.$2,
                            client: widget.client,
                            now: now,
                            isNew: isNew,
                            onTap: () => _open(newest.$1, newest.$2, newest.$3),
                          ),
                  ),
                ),
        ),
        RidgeArrival(
          stamp: sections
              .map((s) => '${s.entry.forum.id}/${s.topics.length}')
              .join(' '),
          child: sections.isEmpty
              ? const LearningBlank(
                  place: LearningPlace.search,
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
                            TopicRow(
                              key: ValueKey(topic.id),
                              forum: section.entry.forum,
                              topic: topic,
                              loaded: activity.containsKey(
                                _key(section.entry.forum, topic),
                              ),
                              activity:
                                  activity[_key(section.entry.forum, topic)],
                              fresh: _fresh(section.entry.forum, topic),
                              leads: leads && newest.$2 == topic,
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
          RidgeGroup(inset: TopicRow.inset, children: children),
      ],
    );
  }
}

/// Keeps the place of what there is to say about all topics.
class _AnswerLoading extends StatelessWidget {
  const _AnswerLoading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.fromLTRB(0, 9, 0, 21),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 13,
      children: [
        SkeletonBlock(width: 180, height: 26, radius: RidgeRadius.tag),
        SkeletonBlock(width: 236),
      ],
    ),
  );
}

/// Keeps the place of a [NewestVoice].
class _VoiceLoading extends StatelessWidget {
  const _VoiceLoading();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SkeletonBlock(
        width: double.infinity,
        height: 200,
        radius: RidgeRadius.card,
      ),
      SizedBox(height: 18),
      Row(
        children: [
          SkeletonBlock(width: 42, height: 42, radius: 21),
          SizedBox(width: 12),
          SkeletonBlock(width: 150),
        ],
      ),
    ],
  );
}

class _DiscussionsLoading extends StatelessWidget {
  const _DiscussionsLoading();

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _AnswerLoading(),
        const _VoiceLoading(),
        const SizedBox(height: 34),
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
