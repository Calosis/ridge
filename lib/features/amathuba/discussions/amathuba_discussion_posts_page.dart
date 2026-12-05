import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/campus_landscape.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_navigation.dart';
import '../course_labels.dart';
import '../learning_content.dart';
import '../learning_course_components.dart';
import '../learning_web_button.dart';

class AmathubaDiscussionPostsPage extends StatefulWidget {
  const AmathubaDiscussionPostsPage({
    super.key,
    required this.orgUnitId,
    required this.forum,
    required this.topic,
    this.thread,
    this.client,
  });

  final String orgUnitId;
  final AmathubaDiscussion forum;
  final AmathubaDiscussion topic;
  final AmathubaDiscussionPost? thread;
  final AmathubaClient? client;

  @override
  State<AmathubaDiscussionPostsPage> createState() => _DiscussionPostsState();
}

class _DiscussionPostsState extends State<AmathubaDiscussionPostsPage> {
  AmathubaClient get api => widget.client ?? AmathubaClient.instance;

  final items = <String, AmathubaDiscussionPost>{};
  int page = 1;
  bool busy = false;
  bool hasMore = true;
  String? error;
  String query = '';

  @override
  void initState() {
    super.initState();
    load(reset: true);
  }

  Future<void> load({bool reset = false}) async {
    if (busy) return;

    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await api.discussionPosts(
        widget.orgUnitId,
        widget.forum.id,
        widget.topic.id,
        page: reset ? 1 : page,
        threadId: widget.thread?.threadId,
      );
      if (!mounted) return;
      setState(() {
        if (reset) {
          items.clear();
          page = 1;
        }
        final added = result.items
            .where((p) => !items.containsKey(p.id))
            .length;
        for (final item in result.items) {
          items[item.id] = item;
        }
        if (result.hasMore && added == 0) {
          error = 'Amathuba repeated a page. Refresh to retry.';
          hasMore = false;
        } else {
          hasMore = result.hasMore;
        }
        page++;
      });
    } catch (e) {
      if (mounted) setState(() => error = learningError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> compose({AmathubaDiscussionPost? parent}) async {
    final result = await ridgePush<bool>(
      context,
      _DiscussionComposer(
        orgUnitId: widget.orgUnitId,
        forum: widget.forum,
        topic: widget.topic,
        parent: parent,
        client: api,
      ),
    );
    if (result == true && mounted) await load(reset: true);
  }

  void _openThread(AmathubaDiscussionPost post) => ridgePush(
    context,
    AmathubaDiscussionPostsPage(
      orgUnitId: widget.orgUnitId,
      forum: widget.forum,
      topic: widget.topic,
      thread: post,
      client: api,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final topic = widget.topic;
    final inThread = widget.thread != null;
    final now = DateTime.now();
    final canPost =
        widget.forum.canPost(now) && topic.canPost(now) && !topic.group;
    final visible = items.values.where(
      (post) =>
          inThread ||
          query.trim().isEmpty ||
          learningMatches(query, [
            post.subject,
            post.author,
            discussionPreview(post.message),
          ]),
    );
    return Scaffold(
      appBar: AppBar(title: Text(inThread ? 'Thread' : 'Discussion topic')),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: () => load(reset: true),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: coursePagePadding,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              CourseDetailHeader(
                title: widget.thread?.subject ?? topic.name,
                contextLabel: inThread ? topic.name : widget.forum.name,
                icon: Icons.forum_outlined,
                accent: context.rc.amber,
                body:
                    !inThread &&
                        (topic.description.isNotEmpty ||
                            topic.start != null ||
                            topic.end != null)
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (topic.description.isNotEmpty)
                            nativeLearningHtml(context, topic.description),
                          if (topic.start != null)
                            CourseMeta(
                              'Starts: ${learningDateLabel(context, topic.start, '')}',
                            ),
                          if (topic.end != null)
                            CourseMeta(
                              'Closes: ${learningDateLabel(context, topic.end, '')}',
                            ),
                        ],
                      )
                    : null,
              ),
              if (topic.mustPost && !inThread)
                const CourseNotice(
                  'Post to this topic to see other threads if your lecturer has enabled that requirement.',
                ),
              if (topic.approval || widget.forum.approval)
                const CourseNotice(
                  'Posts may need lecturer approval before they appear.',
                ),
              if (canPost && !inThread)
                RidgeButton(
                  label: 'Start a discussion',
                  icon: Icons.edit_outlined,
                  onPressed: () => compose(),
                ),
              if (!canPost)
                CourseNotice(
                  topic.group
                      ? 'Use Amathuba to participate in this group discussion.'
                      : 'Posting is closed or locked for this discussion.',
                  icon: Icons.lock_outline,
                ),
              CourseSection(
                inThread ? 'Posts' : 'Threads',
                count: hasMore || error != null ? null : visible.length,
              ),
              if (!inThread && (items.isNotEmpty || query.isNotEmpty)) ...[
                CourseSearch(
                  'Search loaded threads',
                  query: query,
                  onChanged: (value) => setState(() => query = value),
                ),
                const SizedBox(height: 10),
              ],
              if (error != null) ...[
                CourseNotice(error!),
                TextButton(
                  onPressed: busy
                      ? null
                      : () => load(reset: items.isEmpty || !hasMore),
                  child: const Text('Retry'),
                ),
              ],
              if (!busy && error == null && visible.isEmpty)
                CourseEmpty(
                  items.isEmpty
                      ? (inThread ? 'No posts available' : 'No threads yet')
                      : 'No matching threads',
                  items.isEmpty
                      ? (topic.mustPost && !inThread
                            ? 'Threads may be hidden until you post.'
                            : 'There are no posts visible to you here yet.')
                      : hasMore
                      ? 'Load more threads or change your search.'
                      : 'Try a different subject, name or keyword.',
                  icon: Icons.forum_outlined,
                ),
              if (!inThread)
                for (final post in visible)
                  Padding(
                    key: ValueKey(post.id),
                    padding: const EdgeInsets.only(bottom: 8),
                    child: CourseSurface(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CourseListRow(
                            title: post.deleted ? 'Deleted post' : post.subject,
                            leading: _DiscussionAvatar(post: post, client: api),
                            details: [
                              CourseMeta(
                                '${post.author} · ${learningDateLabel(context, post.date, 'Date unavailable')}',
                              ),
                              if (post.approval)
                                const CourseMeta('Awaiting approval'),
                              if (discussionPreview(post.message)
                                  case final preview
                                  when !post.deleted && preview.isNotEmpty)
                                CourseMeta(preview, maxLines: 2),
                            ],
                            onTap: () => _openThread(post),
                          ),
                          if (canPost && !post.deleted)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: _replyButton(post),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              if (inThread)
                for (final post in visible)
                  Padding(
                    key: ValueKey(post.id),
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _DiscussionAvatar(post: post, client: api),
                        const SizedBox(width: 9),
                        Expanded(
                          child: CourseSurface(
                            padding: const EdgeInsets.all(13),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  post.deleted ? 'Deleted post' : post.author,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                CourseMeta(
                                  learningDateLabel(
                                    context,
                                    post.date,
                                    'Date unavailable',
                                  ),
                                ),
                                if (post.approval)
                                  const CourseMeta('Awaiting approval'),
                                if (items[post.parentId] case final parent?)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: CourseMeta(
                                      'Replying to ${parent.author}',
                                      icon: Icons.subdirectory_arrow_right,
                                    ),
                                  ),
                                if (!post.deleted) ...[
                                  const SizedBox(height: 10),
                                  if (post.subject != widget.thread?.subject)
                                    Text(
                                      post.subject,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  nativeLearningHtml(context, post.message),
                                  if (canPost)
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: _replyButton(post),
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              if (busy) const Center(child: RidgeLoader()),
              if (hasMore && !busy && error == null)
                TextButton(
                  onPressed: load,
                  child: Text(
                    inThread ? 'Load more posts' : 'Load older threads',
                  ),
                ),
              LearningWebButton(
                orgUnitId: widget.orgUnitId,
                tool: 'Discussions',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _replyButton(AmathubaDiscussionPost post) => TextButton.icon(
    onPressed: () => compose(parent: post),
    icon: const Icon(Icons.reply, size: 17),
    label: const Text('Reply'),
  );
}

class _DiscussionAvatar extends StatefulWidget {
  const _DiscussionAvatar({required this.post, required this.client});

  final AmathubaDiscussionPost post;
  final AmathubaClient client;

  @override
  State<_DiscussionAvatar> createState() => _DiscussionAvatarState();
}

class _DiscussionAvatarState extends State<_DiscussionAvatar> {
  Future<Uint8List?>? photo;
  int? session;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _DiscussionAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.authorId != widget.post.authorId ||
        oldWidget.client != widget.client ||
        session != widget.client.sessionRevision) {
      _load();
    }
  }

  void _load() {
    session = widget.client.sessionRevision;
    final id = widget.post.authorId;
    photo = id == null ? null : widget.client.profilePhoto(id);
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final initials = post.author
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => word.characters.first.toUpperCase())
        .join();
    final colors = context.rc;
    final fallback = Center(
      child: post.deleted || post.author == 'Anonymous' || initials.isEmpty
          ? Icon(Icons.person_outline, size: 20, color: colors.ink2)
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                initials,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: colors.ink,
                ),
              ),
            ),
    );
    return ExcludeSemantics(
      child: ClipOval(
        child: ColoredBox(
          color: colors.sunk,
          child: SizedBox.square(
            dimension: 38,
            child: FutureBuilder<Uint8List?>(
              future: photo,
              builder: (context, snapshot) {
                final bytes =
                    snapshot.connectionState == ConnectionState.done &&
                        session == widget.client.sessionRevision
                    ? snapshot.data
                    : null;
                if (bytes == null) return fallback;
                return Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  cacheWidth: 128,
                  errorBuilder: (_, _, _) => fallback,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscussionComposer extends StatefulWidget {
  const _DiscussionComposer({
    required this.orgUnitId,
    required this.forum,
    required this.topic,
    required this.client,
    this.parent,
  });

  final String orgUnitId;
  final AmathubaDiscussion forum;
  final AmathubaDiscussion topic;
  final AmathubaDiscussionPost? parent;
  final AmathubaClient client;

  @override
  State<_DiscussionComposer> createState() => _ComposerState();
}

class _ComposerState extends State<_DiscussionComposer> {
  late final subject = TextEditingController(
    text: widget.parent == null ? '' : 'Re: ${widget.parent!.subject}',
  );
  final message = TextEditingController();
  bool busy = false;
  bool sent = false;
  String? error;

  @override
  void dispose() {
    subject.dispose();
    message.dispose();
    super.dispose();
  }

  Future<void> post() async {
    if (busy || sent) return;
    if (!widget.topic.canPost(DateTime.now()) ||
        !widget.forum.canPost(DateTime.now()) ||
        widget.topic.group) {
      setState(() => error = 'This discussion is closed for posting.');
      return;
    }

    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.client.createDiscussionPost(
        widget.orgUnitId,
        widget.forum.id,
        widget.topic.id,
        subject: subject.text,
        message: message.text,
        parentId: widget.parent?.id,
      );
      if (!mounted) return;
      sent = true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.approval ? 'Post sent for approval.' : 'Your post was sent.',
          ),
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(
          () => error =
              '${learningError(e)}\nIf the connection dropped after sending, check the thread before retrying.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.parent == null ? 'Start a discussion' : 'Reply'),
      ),
      body: ListView(
        padding: coursePagePadding,
        children: [
          CourseDetailHeader(
            title: widget.topic.name,
            contextLabel: widget.parent == null
                ? widget.forum.name
                : 'Replying to ${widget.parent!.author}',
            icon: Icons.edit_outlined,
            accent: context.rc.amber,
          ),
          TextField(
            controller: subject,
            enabled: !busy,
            decoration: const InputDecoration(labelText: 'Subject'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: message,
            enabled: !busy,
            minLines: 6,
            maxLines: 16,
            decoration: const InputDecoration(
              labelText: 'Message',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 20),
          if (error != null) Text(error!),
          RidgeButton(
            label: busy ? 'Sending…' : 'Post',
            icon: Icons.send_outlined,
            onPressed: busy ? null : post,
          ),
          LearningWebButton(orgUnitId: widget.orgUnitId, tool: 'Discussions'),
        ],
      ),
    ),
  );
}
