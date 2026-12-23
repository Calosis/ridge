import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/mail/outlook_client.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';

/// What Ridge may do in this mailbox, and what is left to Outlook web.
Future<void> showMailAccess(BuildContext context, OutlookClient client) =>
    showRidgeSheet<void>(
      context,
      title: 'What Ridge can do here',
      subtitle: 'UCT decides what Ridge may do. Use Outlook for the rest.',
      builder: (_) => ValueListenableBuilder(
        valueListenable: client.access,
        builder: (context, access, _) => _Access(access: access),
      ),
    );

class _Access extends StatelessWidget {
  const _Access({required this.access});

  final MailAccess access;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Can(
          'Read and search your mail',
          'Open messages and save their files.',
          allowed: true,
        ),
        _Can(
          'Organise your mail',
          access.organise
              ? 'Archive, move, delete, flag, and keep drafts.'
              : access.mark
              ? 'Marking as read and flagging may work here. Use Outlook for '
                    'the rest.'
              : 'Use Outlook to archive, move, delete or flag.',
          allowed: access.organise,
        ),
        _Can(
          'Write and send mail',
          access.send
              ? access.organise
                    ? 'Write, reply and forward.'
                    : 'Write, reply and forward, without saved drafts.'
              : 'Ridge opens Outlook when you write.',
          allowed: access.send,
        ),
      ],
    );
  }
}

class _Can extends StatelessWidget {
  const _Can(this.title, this.detail, {required this.allowed});

  final String title;
  final String detail;
  final bool allowed;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: RidgeSpace.m),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              allowed
                  ? PhosphorIconsFill.checkCircle
                  : PhosphorIconsRegular.globeSimple,
              color: allowed ? c.fynbos : c.ink2,
              semanticLabel: allowed ? 'In Ridge' : 'In Outlook',
            ),
            const SizedBox(width: RidgeSpace.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.type.label),
                  Text(detail, style: context.type.meta),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
