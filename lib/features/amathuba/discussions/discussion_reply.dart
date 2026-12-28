import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../reading/folded_prose.dart';
import 'discussion_byline.dart';
import 'discussion_thread.dart';
import 'topics_seen.dart';

/// One reply to the question and what was said about it, on one card and in
/// one column. Whoever answers somebody else than the asker says so beside
/// their name, which reads better than a staircase of lines.
class DiscussionStrand extends StatelessWidget {
  const DiscussionStrand({
    super.key,
    required this.strand,
    required this.threadSubject,
    required this.client,
    required this.now,
    required this.onReply,
    required this.place,
  });

  final List<ThreadReply> strand;
  final String threadSubject;
  final AmathubaClient client;
  final DateTime now;

  /// Null when posting is closed.
  final void Function(AmathubaDiscussionPost post)? onReply;

  /// Puts each post in its place.
  final Widget Function(AmathubaDiscussionPost post, Widget child) place;

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, reply) in strand.indexed)
          place(
            reply.post,
            Padding(
              padding: EdgeInsets.only(top: index == 0 ? 0 : 14),
              child: _Post(
                reply: reply,
                threadSubject: threadSubject,
                client: client,
                now: now,
                onReply: onReply,
              ),
            ),
          ),
      ],
    ),
  );
}

/// Somebody else answers what the student wrote in this thread. Under a
/// question of their own every reply does, so there it isn't said.
bool answersMe(ThreadReply reply) =>
    reply.answers != null && isMine(reply.answers!) && !isMine(reply.post);

class _Post extends StatelessWidget {
  const _Post({
    required this.reply,
    required this.threadSubject,
    required this.client,
    required this.now,
    required this.onReply,
  });

  final ThreadReply reply;
  final String threadSubject;
  final AmathubaClient client;
  final DateTime now;
  final void Function(AmathubaDiscussionPost post)? onReply;

  @override
  Widget build(BuildContext context) {
    final post = reply.post, answers = reply.answers;
    final subject = bareSubject(post.subject);
    final age = postAge(post.date, now);
    final onReply = this.onReply;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DiscussionByline(
          post: post,
          client: client,
          mineApart: true,
          size: answers == null ? RidgeAvatar.regular : 34,
          lead: answersMe(reply) ? 'Answers you' : null,
          detail: answers == null || answersMe(reply)
              ? age
              : 'To ${answers.deleted ? 'a deleted post' : inSentenceWriter(answers)} · $age',
        ),
        if (post.approval)
          const Padding(
            padding: EdgeInsets.only(top: RidgeSpace.s),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: AwaitingApproval(),
            ),
          ),
        if (post.deleted)
          const SizedBox(height: 10)
        else ...[
          if (subject.isNotEmpty && subject != bareSubject(threadSubject))
            Padding(
              padding: const EdgeInsets.only(top: RidgeSpace.s),
              child: Text(subject, style: context.type.lead),
            ),
          const SizedBox(height: RidgeSpace.s),
          FoldedProse(
            post.message,
            client: client,
            action: onReply == null
                ? const SizedBox(height: RidgeSpace.s)
                : Semantics(
                    container: true,
                    label: isMine(post)
                        ? 'Reply to your own post'
                        : 'Reply to ${post.author}',
                    button: true,
                    excludeSemantics: true,
                    onTap: () => onReply(post),
                    child: RidgeButton(
                      label: 'Reply',
                      variant: RidgeButtonStyle.quiet,
                      small: true,
                      onPressed: () => onReply(post),
                    ),
                  ),
          ),
        ],
      ],
    );
  }
}

class AwaitingApproval extends StatelessWidget {
  const AwaitingApproval({super.key});

  @override
  Widget build(BuildContext context) => RidgeTag(
    'Awaiting approval',
    icon: PhosphorIconsFill.hourglassMedium,
    color: context.rc.amber,
  );
}

/// A post that Amathuba has just taken unfolds into its place like a letter,
/// once.
class JustPosted extends StatefulWidget {
  const JustPosted({
    super.key,
    required this.id,
    required this.seen,
    required this.child,
    this.onArrived,
  });

  final String id;
  final Set<String> seen;

  /// It has its whole height now.
  final VoidCallback? onArrived;
  final Widget child;

  @override
  State<JustPosted> createState() => _JustPostedState();
}

class _JustPostedState extends State<JustPosted> {
  late final bool arriving = widget.seen.add(widget.id);

  @override
  Widget build(BuildContext context) {
    if (!arriving || context.reduceMotion) return widget.child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 620),
      curve: RidgeMotion.enter,
      onEnd: widget.onArrived,
      builder: (context, t, child) => t >= 1
          ? child!
          : ClipRect(
              clipper: const _SidesOpen(),
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: t.clamp(0, 1),
                child: Transform(
                  alignment: Alignment.topCenter,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, .0012)
                    ..rotateX(-1.25 * (1 - t)),
                  child: Opacity(opacity: (t * 1.6).clamp(0, 1), child: child),
                ),
              ),
            ),
      child: widget.child,
    );
  }
}

class _SidesOpen extends CustomClipper<Rect> {
  const _SidesOpen();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    -RidgeSpace.gutter,
    0,
    size.width + RidgeSpace.gutter,
    size.height,
  );

  @override
  bool shouldReclip(covariant CustomClipper<Rect> old) => false;
}
