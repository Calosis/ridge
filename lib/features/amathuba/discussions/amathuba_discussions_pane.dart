import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_navigation.dart';
import '../course_labels.dart';
import '../learning_content.dart';
import '../learning_course_components.dart';
import '../learning_web_button.dart';
import 'amathuba_discussion_posts_page.dart';

class AmathubaDiscussionsPane extends StatelessWidget {
  const AmathubaDiscussionsPane({
    super.key,
    required this.orgUnitId,
    this.client,
    this.padding = coursePagePadding,
  });

  final String orgUnitId;
  final AmathubaClient? client;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final api = client ?? AmathubaClient.instance;
    Future<_DiscussionIndex> load({bool preferCached = false}) async {
      final forums = await api.discussionForums(
        orgUnitId,
        preferCached: preferCached,
      );
      if (forums.length == 1) {
        final forum = forums.single;
        try {
          final topics = await api.discussionTopics(
            orgUnitId,
            forum.id,
            preferCached: preferCached,
          );
          return (entries: topics, forum: forum);
        } on Exception catch (error) {
          if (error is AmathubaException && error.signInRequired) rethrow;
          // Keep the forum available to open or retry if its topics fail.
        }
      }
      return (entries: forums, forum: null);
    }

    return LearningLoad<_DiscussionIndex>(
      title: 'Discussions',
      embedded: true,
      load: load,
      loadInitial: () => load(preferCached: true),
      errorAction: LearningWebButton(orgUnitId: orgUnitId, tool: 'Discussions'),
      padding: padding,
      content: (index) => [
        _DiscussionBrowser(
          orgUnitId: orgUnitId,
          entries: index.entries,
          client: api,
          forum: index.forum,
          embedded: true,
        ),
      ],
    );
  }
}

typedef _DiscussionIndex = ({
  List<AmathubaDiscussion> entries,
  AmathubaDiscussion? forum,
});

class AmathubaDiscussionTopicsPage extends StatelessWidget {
  const AmathubaDiscussionTopicsPage({
    super.key,
    required this.orgUnitId,
    required this.forum,
    required this.client,
  });

  final String orgUnitId;
  final AmathubaDiscussion forum;
  final AmathubaClient client;

  @override
  Widget build(BuildContext context) => LearningLoad<List<AmathubaDiscussion>>(
    title: 'Discussion forum',
    padding: coursePagePadding,
    load: () => client.discussionTopics(orgUnitId, forum.id),
    loadInitial: () =>
        client.discussionTopics(orgUnitId, forum.id, preferCached: true),
    errorAction: LearningWebButton(orgUnitId: orgUnitId, tool: 'Discussions'),
    content: (topics) => [
      _DiscussionBrowser(
        orgUnitId: orgUnitId,
        entries: topics,
        client: client,
        forum: forum,
      ),
    ],
  );
}

class _DiscussionBrowser extends StatefulWidget {
  const _DiscussionBrowser({
    required this.orgUnitId,
    required this.entries,
    required this.client,
    this.forum,
    this.embedded = false,
  });

  final String orgUnitId;
  final List<AmathubaDiscussion> entries;
  final AmathubaClient client;
  final AmathubaDiscussion? forum;
  final bool embedded;

  @override
  State<_DiscussionBrowser> createState() => _DiscussionBrowserState();
}

class _DiscussionBrowserState extends State<_DiscussionBrowser> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final forum = widget.forum;
    final now = DateTime.now();
    final entries = [
      for (final entry in widget.entries)
        (entry: entry, preview: discussionPreview(entry.description)),
    ];
    final visible = entries
        .where((row) => learningMatches(query, [row.entry.name, row.preview]))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.embedded)
          CourseToolHeading(
            'Discussions',
            searchHint: forum == null ? 'Search forums' : 'Search topics',
            query: query,
            onSearch: entries.length > 1 || query.isNotEmpty
                ? (value) => setState(() => query = value)
                : null,
          ),
        if (forum != null)
          CourseDetailHeader(
            title: forum.name,
            contextLabel: 'Forum',
            icon: Icons.forum_outlined,
            accent: context.rc.amber,
            body: forum.description.isEmpty
                ? null
                : nativeLearningHtml(context, forum.description),
          ),
        if (!widget.embedded && (entries.length > 1 || query.isNotEmpty))
          CourseSearch(
            'Search topics',
            query: query,
            onChanged: (value) => setState(() => query = value),
          ),
        if (visible.isNotEmpty) ...[
          CourseSection(
            forum == null ? 'Forums' : 'Topics',
            count: visible.length,
          ),
          CourseRuleList(
            rows: [
              for (final row in visible)
                CourseListRow(
                  title: row.entry.name,
                  leading: RidgeGlyph(
                    forum == null
                        ? Icons.forum_outlined
                        : Icons.chat_bubble_outline,
                    color: context.rc.restio,
                    size: 32,
                  ),
                  details: [
                    if (row.preview.isNotEmpty)
                      CourseMeta(row.preview, maxLines: 2),
                    if (row.entry.group)
                      const CourseMeta(
                        'Group discussion',
                        icon: Icons.group_outlined,
                      )
                    else if (!row.entry.canPost(now) ||
                        forum?.canPost(now) == false)
                      const CourseMeta('Read only', icon: Icons.lock_outline),
                  ],
                  onTap: () => ridgePush(
                    context,
                    forum == null
                        ? AmathubaDiscussionTopicsPage(
                            orgUnitId: widget.orgUnitId,
                            forum: row.entry,
                            client: widget.client,
                          )
                        : AmathubaDiscussionPostsPage(
                            orgUnitId: widget.orgUnitId,
                            forum: forum,
                            topic: row.entry,
                            client: widget.client,
                          ),
                  ),
                ),
            ],
          ),
        ] else
          CourseEmpty(
            entries.isEmpty
                ? (forum == null
                      ? 'No discussion forums'
                      : 'No discussion topics')
                : 'No matches',
            entries.isEmpty
                ? 'Discussions will appear here once they’re available in Amathuba.'
                : 'Try a different title or keyword.',
            icon: Icons.forum_outlined,
          ),
        LearningWebButton(orgUnitId: widget.orgUnitId, tool: 'Discussions'),
      ],
    );
  }
}
