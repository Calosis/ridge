import 'package:material_ui/material_ui.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/mail/outlook_client.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';

/// Editorial inbox row from the reference: canvas, 40 px initials and a hairline
/// inset to the text, rather than a Material ListTile in a white card.
class RidgeMailRow extends StatelessWidget {
  const RidgeMailRow({
    super.key,
    required this.message,
    required this.when,
    required this.onOpen,
    required this.onRead,
    required this.onFlag,
    this.updating = false,
  });

  final MailMessage message;
  final String when;
  final VoidCallback onOpen;
  final VoidCallback onRead;
  final VoidCallback onFlag;
  final bool updating;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final tone = c.course(
      message.senderAddress.isEmpty ? message.sender : message.senderAddress,
    );
    final initials = message.sender
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0])
        .join()
        .toUpperCase();
    return Slidable(
      key: ValueKey(message.id),
      startActionPane: message.isRead
          ? null
          : ActionPane(
              motion: const DrawerMotion(),
              extentRatio: .25,
              children: [
                SlidableAction(
                  onPressed: updating ? null : (_) => onRead(),
                  backgroundColor: c.atlantic,
                  foregroundColor: Colors.white,
                  icon: PhosphorIconsRegular.envelopeOpen,
                  label: 'Read',
                ),
              ],
            ),
      endActionPane: ActionPane(
        motion: const DrawerMotion(),
        extentRatio: .25,
        children: [
          SlidableAction(
            onPressed: updating ? null : (_) => onFlag(),
            backgroundColor: c.amber,
            foregroundColor: c.canvas,
            icon: message.isFlagged
                ? PhosphorIconsRegular.flagCheckered
                : PhosphorIconsRegular.flag,
            label: message.isFlagged ? 'Unflag' : 'Flag',
          ),
        ],
      ),
      child: Semantics(
        label: message.isRead ? 'Read' : null,
        child: RidgePress(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: tone.withValues(alpha: .16),
                  ),
                  child: Text(
                    initials.isEmpty ? '?' : initials,
                    style: TextStyle(
                      fontFamily: 'Geist',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: tone,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: c.line)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Expanded(
                              child: Text(
                                message.sender,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: c.ink,
                                  fontWeight: message.isRead
                                      ? FontWeight.w500
                                      : FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              when,
                              style: TextStyle(fontSize: 12, color: c.ink3),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          message.subject.isEmpty
                              ? '(No subject)'
                              : message.subject,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            color: c.ink,
                            fontWeight: message.isRead
                                ? FontWeight.w400
                                : FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (message.attachments) ...[
                              Icon(
                                PhosphorIconsRegular.paperclip,
                                size: 13,
                                color: c.ink2,
                              ),
                              const SizedBox(width: 5),
                            ],
                            Expanded(
                              child: Text(
                                message.preview,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13, color: c.ink2),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: 16,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6, left: 8),
                    child: Column(
                      children: [
                        if (!message.isRead)
                          Semantics(
                            label: 'Unread',
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: c.atlantic,
                              ),
                            ),
                          ),
                        if (message.isFlagged)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Icon(
                              PhosphorIconsFill.flag,
                              size: 12,
                              color: c.amber,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MailSkeleton extends StatelessWidget {
  const MailSkeleton({super.key});

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: Column(
      children: [
        for (var i = 0; i < 6; i++)
          Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBlock(width: 40, height: 40, radius: 40),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FractionallySizedBox(
                        widthFactor: .72,
                        child: SkeletonBlock(height: 14),
                      ),
                      SizedBox(height: 10),
                      FractionallySizedBox(
                        widthFactor: .9,
                        child: SkeletonBlock(),
                      ),
                      SizedBox(height: 9),
                      FractionallySizedBox(
                        widthFactor: .58,
                        child: SkeletonBlock(height: 10),
                      ),
                      SizedBox(height: 16),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class MailSyncNote extends StatelessWidget {
  const MailSyncNote({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
    decoration: BoxDecoration(
      color: context.rc.amber.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.4,
              color: context.rc.ink,
            ),
          ),
        ),
        const SizedBox(width: 8),
        TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(PhosphorIconsRegular.arrowsClockwise, size: 14),
          label: const Text('Retry'),
        ),
      ],
    ),
  );
}
