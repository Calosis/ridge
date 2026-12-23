import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/mail/outlook_client.dart';
import '../../../core/campus_clock.dart';
import '../../../data/portal/portal_exception.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/campus_landscape.dart';
import '../../../ui/ridge_components.dart';
import '../mail_date.dart';

/// The newest messages in Sent Items, to find out whether one has left.
Future<void> showSentItems(
  BuildContext context,
  OutlookClient client, {
  required String subject,
  required DateTime? since,
}) => showRidgeSheet<void>(
  context,
  title: 'Sent Items',
  subtitle: 'The newest first. A message can take a minute to show up.',
  builder: (_) => _SentItems(
    client: client,
    subject: subject.trim(),
    // The phone and Outlook may not agree on the time.
    since: since?.subtract(const Duration(minutes: 3)),
  ),
);

class _SentItems extends StatefulWidget {
  const _SentItems({
    required this.client,
    required this.subject,
    required this.since,
  });

  final OutlookClient client;
  final String subject;
  final DateTime? since;

  @override
  State<_SentItems> createState() => _SentItemsState();
}

class _SentItemsState extends State<_SentItems> {
  List<MailMessage>? messages;
  String? error;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final loaded = await widget.client.sentItems();
      if (mounted) setState(() => messages = loaded);
    } on PortalException catch (problem) {
      if (mounted) setState(() => error = problem.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  /// An earlier answer in the same conversation has the same subject, so the
  /// time counts too.
  bool _same(MailMessage message) {
    final sent = message.sent, since = widget.since;
    return message.subject.trim() == widget.subject &&
        sent != null &&
        since != null &&
        !sent.isBefore(since);
  }

  @override
  Widget build(BuildContext context) {
    final messages = this.messages;
    if (error case final error?) {
      return RidgeNote(
        error,
        tone: RidgeTone.error,
        action: 'Try again',
        onAction: load,
      );
    }
    if (messages == null) {
      return Semantics(
        label: 'Loading Sent Items',
        child: SizedBox(
          height: 160,
          child: Center(
            child: RidgeLoader(width: 76, height: 26, color: context.rc.ink2),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (messages.isEmpty)
          const RidgeEmpty(
            compact: true,
            title: 'Nothing sent yet',
            message: 'There are no messages in Sent Items.',
          )
        else
          for (final message in messages)
            _SentRow(message: message, same: _same(message)),
        const SizedBox(height: RidgeSpace.m),
        RidgeButton(
          label: 'Look again',
          variant: RidgeButtonStyle.tonal,
          loading: loading,
          onPressed: load,
        ),
      ],
    );
  }
}

class _SentRow extends StatelessWidget {
  const _SentRow({required this.message, required this.same});

  final MailMessage message;

  /// Looks like the message that may have been sent.
  final bool same;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final to = [
      for (final person in message.to ?? const <MailPerson>[]) person.label,
    ];
    return Container(
      padding: const EdgeInsets.symmetric(vertical: RidgeSpace.m),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message.subject.isEmpty ? 'No subject' : message.subject,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.label,
                ),
                Text(
                  [
                    if (to.isNotEmpty) 'To ${to.join(', ')}',
                    mailWhen(
                      message.sent ?? message.received,
                      ClockScope.now(context),
                    ),
                  ].join('\n'),
                  style: context.type.meta,
                ),
              ],
            ),
          ),
          if (same) ...[
            const SizedBox(width: RidgeSpace.m),
            Semantics(
              label: 'This is your message',
              child: Icon(PhosphorIconsFill.checkCircle, color: c.fynbos),
            ),
          ],
        ],
      ),
    );
  }
}
