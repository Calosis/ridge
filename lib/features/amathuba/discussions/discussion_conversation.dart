import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../reading/learning_prose.dart';
import '../reading/lecturer_html.dart';
import 'discussion_feed.dart';
import 'discussion_feed_page.dart';
import 'discussion_reply.dart';
import 'discussion_thread.dart';

/// One thread, read as a conversation: the opening post in full, then every
/// reply under the post it answers.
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
    slivers: (context, now, canPost, place) {
      final root = feed.root!;
      final gutters = ridgeGutters(context);
      final cramped =
          MediaQuery.sizeOf(context).width /
              MediaQuery.textScalerOf(context).scale(1) <
          340;
      final replies = arrangeReplies(
        feed.posts,
        rootId: root.id,
        maxDepth: cramped ? 1 : 2,
      );
      return [
        SliverPadding(
          padding: gutters.copyWith(top: RidgeSpace.l),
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
                  RidgeReading(
                    folds: false,
                    child: LearningProse(
                      root.message,
                      known: root.subject,
                      client: feed.client,
                    ),
                  ),
                if (feed.items.isEmpty && feed.busy) ...[
                  const SizedBox(height: RidgeSpace.xxl),
                  const PostsLoading(),
                ] else if (replies.isEmpty && feed.error == null)
                  Padding(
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
                else if (replies.isNotEmpty)
                  RidgeSection(
                    feed.hasMore || feed.error != null
                        ? 'Replies'
                        : replies.length == 1
                        ? '1 reply'
                        : '${replies.length} replies',
                  ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: gutters,
          sliver: SliverList.builder(
            itemCount: replies.length,
            itemBuilder: (context, index) => place(
              replies[index].post,
              index,
              DiscussionReply(
                reply: replies[index],
                threadSubject: root.subject,
                client: feed.client,
                now: now,
                onReply: canPost
                    ? () => feed.update(() {
                        feed
                          ..target = replies[index].post
                          ..sendResult = null;
                      })
                    : null,
              ),
            ),
          ),
        ),
      ];
    },
  );
}
