import 'package:material_ui/material_ui.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../course_labels.dart';
import 'discussion_byline.dart';
import 'discussion_thread.dart';
import 'speech_sheet.dart';

/// What was said last in a course, and who said it. It leads the discussions
/// and opens the thread itself.
class NewestVoice extends StatelessWidget {
  const NewestVoice({
    super.key,
    required this.post,
    required this.topic,
    required this.client,
    required this.now,
    required this.isNew,
    required this.onTap,
  });

  final AmathubaDiscussionPost post;
  final AmathubaDiscussion topic;
  final AmathubaClient client;
  final DateTime now;

  /// Posted since the student last looked.
  final bool isNew;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final preview = discussionPreview(post.message);
    return RidgePress(
      onTap: onTap,
      depth: .985,
      focusRadius: RidgeRadius.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SpeechSheet(
            from: SpeechFrom.below,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  post.subject,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.heading,
                ),
                if (preview.isNotEmpty) ...[
                  const SizedBox(height: RidgeSpace.s),
                  Text(
                    preview,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.body.copyWith(color: context.rc.ink2),
                  ),
                ],
                ThreadFacts(post: post, isNew: isNew, top: RidgeSpace.m),
              ],
            ),
          ),
          const SizedBox(height: RidgeSpace.xs),
          DiscussionByline(
            post: post,
            client: client,
            detail: '${postAge(post.date, now)} · ${topic.name}',
          ),
        ],
      ),
    );
  }
}

/// "New", and whether anybody has answered. Nothing about answers when
/// Amathuba doesn't say.
class ThreadFacts extends StatelessWidget {
  const ThreadFacts({
    super.key,
    required this.post,
    required this.isNew,
    this.top = RidgeSpace.s,
  });

  final AmathubaDiscussionPost post;
  final bool isNew;
  final double top;

  @override
  Widget build(BuildContext context) {
    final answered = answeredWord(post);
    if (answered == null && !isNew) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: Wrap(
        spacing: RidgeSpace.s,
        runSpacing: RidgeSpace.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (isNew) RidgeTag('New', color: context.rc.link),
          if (answered != null)
            Text(
              answered,
              style: context.type.micro.copyWith(color: context.rc.ink2),
            ),
        ],
      ),
    );
  }
}
