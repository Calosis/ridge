import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../assignments/activity_parts.dart';
import '../reading/folded_prose.dart';
import 'discussion_byline.dart';
import 'discussion_thread.dart';

const _avatar = RidgeAvatar.regular;

/// How far an answer sits to the right of what it answers.
const _step = 20.0;

/// One reply on a card of its own, tied to the post it answers by a line that
/// runs down beside it.
class DiscussionReply extends StatelessWidget {
  const DiscussionReply({
    super.key,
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

  /// Null when posting is closed.
  final VoidCallback? onReply;

  static const _gap = 10.0, _inset = 14.0;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final post = reply.post;
    final subject = bareSubject(post.subject);
    // RidgeByline centres its avatar on the two lines beside it.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
    double line(TextStyle style) =>
        scaler.scale(style.fontSize!) * (style.height ?? 1);
    final byline = math.max(
      _avatar,
      line(context.type.label) + line(context.type.meta),
    );
    return CustomPaint(
      painter: _ThreadLines(
        depth: reply.depth,
        through: reply.through,
        centre: _gap + _inset + byline / 2,
        color: c.line,
      ),
      child: Padding(
        padding: EdgeInsets.only(left: reply.depth * _step, top: _gap),
        child: RidgeCard(
          padding: const EdgeInsets.fromLTRB(_inset, _inset, _inset, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DiscussionByline(
                post: post,
                client: client,
                detail: postAge(post.date, now),
              ),
              if (reply.answering case final name?)
                Padding(
                  padding: const EdgeInsets.only(top: RidgeSpace.s),
                  child: ActivityFact(
                    'Replying to $name',
                    icon: PhosphorIconsBold.arrowBendDownRight,
                  ),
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
                const SizedBox(height: RidgeSpace.s)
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
                          label: 'Reply to ${post.author}',
                          button: true,
                          excludeSemantics: true,
                          onTap: onReply,
                          child: RidgeButton(
                            label: 'Reply',
                            variant: RidgeButtonStyle.quiet,
                            small: true,
                            onPressed: onReply,
                          ),
                        ),
                ),
              ],
            ],
          ),
        ),
      ),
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

class _ThreadLines extends CustomPainter {
  const _ThreadLines({
    required this.depth,
    required this.through,
    required this.centre,
    required this.color,
  });

  final int depth;
  final Set<int> through;

  /// The middle of this reply's avatar.
  final double centre;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    double x(int level) => (level + .5) * _step;

    for (final level in through) {
      canvas.drawLine(
        Offset(x(level), 0),
        Offset(x(level), size.height),
        paint,
      );
    }
    if (depth > 0) {
      final from = x(depth - 1);
      const bend = _step / 2;
      canvas.drawPath(
        Path()
          ..moveTo(from, 0)
          ..lineTo(from, centre - bend)
          ..quadraticBezierTo(from, centre, from + bend, centre),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ThreadLines old) =>
      old.depth != depth ||
      old.centre != centre ||
      old.color != color ||
      old.through.length != through.length ||
      !old.through.containsAll(through);
}

/// A post the student just sent slides up into its place, once.
class JustPosted extends StatefulWidget {
  const JustPosted({
    super.key,
    required this.id,
    required this.seen,
    required this.child,
  });

  final String id;
  final Set<String> seen;
  final Widget child;

  @override
  State<JustPosted> createState() => _JustPostedState();
}

class _JustPostedState extends State<JustPosted> {
  late final bool arriving = widget.seen.add(widget.id);

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: arriving && !context.reduceMotion ? 0 : 1, end: 1),
    duration: const Duration(milliseconds: 520),
    curve: RidgeMotion.enter,
    builder: (context, t, child) => ClipRect(
      clipper: const _SidesOpen(),
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: t.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, 44 * (1 - t)),
          child: Opacity(opacity: t.clamp(0, 1), child: child),
        ),
      ),
    ),
    child: widget.child,
  );
}

class _SidesOpen extends CustomClipper<Rect> {
  const _SidesOpen();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-RidgeSpace.gutter, 0, size.width + 20, size.height);

  @override
  bool shouldReclip(covariant CustomClipper<Rect> old) => false;
}
