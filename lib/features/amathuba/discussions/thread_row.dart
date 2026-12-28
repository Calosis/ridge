import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../assignments/activity_parts.dart';
import '../course_labels.dart';
import 'discussion_byline.dart';
import 'discussion_reply.dart';
import 'discussion_thread.dart';
import 'newest_voice.dart';

/// A thread in its topic: what it is about, who started it and when, and
/// whether anybody has answered. A [quiet] one leaves out how it begins.
class ThreadRow extends StatelessWidget {
  const ThreadRow({
    super.key,
    required this.post,
    required this.client,
    required this.now,
    required this.isNew,
    required this.quiet,
    required this.selected,
    required this.drafted,
    required this.onTap,
  });

  static const inset = 16 + RidgeAvatar.regular + 12;

  final AmathubaDiscussionPost post;
  final AmathubaClient client;
  final DateTime now;
  final bool isNew;
  final bool quiet;
  final bool selected;

  /// The student has started a reply in it and not posted it.
  final bool drafted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final preview = post.deleted || quiet
        ? ''
        : discussionPreview(post.message);
    return SelectableRow(
      selected: selected,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: quiet ? 12 : 16,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: RidgeAvatar.regular,
              child: Center(
                child: DiscussionAvatar(
                  post: post,
                  client: client,
                  size: quiet ? 30 : RidgeAvatar.regular,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!post.deleted)
                    Text(
                      post.subject,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: quiet
                          ? context.type.label.copyWith(color: context.rc.ink)
                          : context.type.lead,
                    ),
                  const SizedBox(height: 1),
                  Text(
                    [
                      writerName(post),
                      postAge(post.date, now),
                      if (quiet) ?answeredWord(post),
                    ].join(' · '),
                    style: context.type.meta,
                  ),
                  if (preview.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        preview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.type.meta.copyWith(
                          color: context.rc.ink,
                        ),
                      ),
                    ),
                  if (!quiet) ThreadFacts(post: post, isNew: isNew),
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
