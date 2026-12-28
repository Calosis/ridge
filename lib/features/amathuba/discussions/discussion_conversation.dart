import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/course_tools_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../reading/learning_prose.dart';
import '../reading/lecturer_html.dart';
import 'discussion_byline.dart';
import 'discussion_feed.dart';
import 'discussion_feed_page.dart';
import 'discussion_reply.dart';
import 'discussion_thread.dart';
import 'speech_sheet.dart';
import 'topics_seen.dart';

/// One thread, read as a conversation: the question in full from the person in
/// the header, then every reply with what was said about it.
class DiscussionConversation extends StatelessWidget {
  const DiscussionConversation({
    super.key,
    required this.feed,
    this.courseSeed,
  });

  final DiscussionFeed feed;
  final String? courseSeed;

  @override
  Widget build(BuildContext context) => DiscussionFeedPage(
    feed: feed,
    courseSeed: courseSeed,
    slivers: (context, now, canPost, place, show) {
      final root = feed.root!;
      final gutters = ridgeGutters(context);
      final strands = replyStrands(feed.posts, rootId: root.id);
      final waiting = feed.items.isEmpty && feed.busy;
      void reply(AmathubaDiscussionPost post) => feed.update(() {
        feed
          ..target = post
          ..sendResult = null;
      });
      return [
        SliverPadding(
          padding: gutters.copyWith(top: RidgeSpace.m),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (root.approval)
                  const Padding(
                    padding: EdgeInsets.only(bottom: RidgeSpace.m),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AwaitingApproval(),
                    ),
                  ),
                if (root.deleted)
                  RidgeCard(
                    child: Text(
                      'This post was deleted.',
                      style: context.type.body.copyWith(color: context.rc.ink2),
                    ),
                  )
                else if (!lecturerHtmlIsEmpty(root.message))
                  SpeechSheet(
                    from: SpeechFrom.above,
                    child: RidgeWords(
                      child: LearningProse(
                        root.message,
                        known: root.subject,
                        client: feed.client,
                      ),
                    ),
                  ),
                // The replies below come in while the placeholder goes.
                RidgeArrival(
                  stamp: waiting ? null : (feed.error == null, strands.isEmpty),
                  resize: false,
                  child: waiting
                      ? const Padding(
                          padding: EdgeInsets.only(top: RidgeSpace.xxl),
                          child: PostsLoading(),
                        )
                      : strands.isNotEmpty
                      ? _RepliesHeading(
                          count: feed.hasMore || feed.error != null
                              ? null
                              : feed.posts.length - 1,
                          from: whoReplied(feed.posts, root),
                          toMe: [
                            for (final strand in strands)
                              for (final reply in strand)
                                if (answersMe(reply)) reply.post,
                          ],
                          onShow: show,
                        )
                      : feed.error == null
                      ? Padding(
                          padding: const EdgeInsets.only(top: RidgeSpace.l),
                          child: RidgeGroup(
                            children: [
                              RidgeRow(
                                icon: PhosphorIconsDuotone.chatCircleDots,
                                title: 'No replies yet',
                                subtitle: canPost
                                    ? 'Write the first one below.'
                                    : null,
                              ),
                            ],
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: gutters,
          sliver: SliverList.builder(
            itemCount: strands.length,
            findChildIndexCallback: (key) {
              final index = strands.indexWhere(
                (strand) => key == ValueKey(strand.first.post.id),
              );
              return index < 0 ? null : index;
            },
            itemBuilder: (context, index) {
              final strand = strands[index];
              return place(
                strand.first.post,
                index,
                // The gap belongs to the card, so that it opens with it.
                Padding(
                  padding: EdgeInsets.only(top: index == 0 ? 0 : RidgeSpace.m),
                  child: DiscussionStrand(
                    strand: strand,
                    threadSubject: root.subject,
                    client: feed.client,
                    now: now,
                    onReply: canPost ? reply : null,
                    place: (post, child) => place(post, null, child),
                  ),
                ),
              );
            },
          ),
        ),
      ];
    },
  );
}

/// How many replies there are, from whom, and the way to one that answers the
/// student.
class _RepliesHeading extends StatelessWidget {
  const _RepliesHeading({
    required this.count,
    required this.from,
    required this.toMe,
    required this.onShow,
  });

  /// Null while there may be more.
  final int? count;
  final String? from;
  final List<AmathubaDiscussionPost> toMe;
  final void Function(AmathubaDiscussionPost post) onShow;

  @override
  Widget build(BuildContext context) {
    final people = {
      for (final post in toMe) post.authorId ?? post.author: shortWriter(post),
    }.values;
    final answered = switch (people.length) {
      0 => null,
      1 => '${people.first} answered you',
      2 => '${people.first} and ${people.last} answered you',
      final count => '$count people answered you',
    };
    return RidgeArrival(
      stamp: (count, from, answered),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RidgeSection(switch (count) {
            null => 'Replies',
            1 => '1 reply',
            final count => '$count replies',
          }),
          if (from case final from?)
            Padding(
              padding: const EdgeInsets.only(bottom: RidgeSpace.m),
              child: Text(from, style: context.type.meta),
            ),
          if (answered != null)
            Padding(
              padding: const EdgeInsets.only(bottom: RidgeSpace.m),
              child: RidgeButton(
                label: answered,
                icon: PhosphorIconsBold.arrowDown,
                variant: RidgeButtonStyle.tonal,
                small: true,
                onPressed: () => onShow(toMe.first),
              ),
            ),
        ],
      ),
    );
  }
}

/// "From Tom and Lindiwe", "From you and 3 others". Null when somebody among
/// them can't be told apart from the others.
String? whoReplied(
  Iterable<AmathubaDiscussionPost> posts,
  AmathubaDiscussionPost root,
) {
  final replies = [
    for (final post in posts)
      if (post.id != root.id && !post.deleted) post,
  ];
  if (replies.isEmpty || replies.any((post) => post.authorId == null)) {
    return null;
  }
  final people = <String, AmathubaDiscussionPost>{
    for (final post in replies) post.authorId!: post,
  }.values.toList()..sort((a, b) => (isMine(a) ? 0 : 1) - (isMine(b) ? 0 : 1));
  final names = people.map(inSentenceWriter).toList();
  return switch (names.length) {
    1 => 'From ${names.first}',
    2 => 'From ${names.first} and ${names.last}',
    3 => 'From ${names[0]}, ${names[1]} and ${names[2]}',
    final count when isMine(people.first) => 'From you and ${count - 1} others',
    final count => 'From $count people',
  };
}
