import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/mail/outlook_client.dart';
import '../../app/campus_store.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../mail/compose/mail_compose.dart';

/// How long the student may look at the button before the phone's own mail app
/// opens instead.
const _patience = Duration(seconds: 6);

/// The message was saved in Drafts, and can be discarded from the toast.
const _afterwards = Duration(seconds: 12);

/// Starts a message to [address]: in Ridge for a student whose UCT mailbox
/// allows it, otherwise in the phone's mail app. Nothing is sent by itself.
Future<void> writeTo(
  BuildContext context,
  CampusStore store,
  String address,
) async {
  final portal = store.studentPortal;
  if (!portal.authenticated) return openLink(context, 'mailto:$address');

  final client = OutlookClient(portal: portal);
  final String me;
  try {
    // Also tells whether the mailbox lets Ridge write.
    me = (await client.identity().timeout(_patience)).address;
  } catch (_) {
    client.close();
    if (context.mounted) await openLink(context, 'mailto:$address');
    return;
  }
  if (!context.mounted) return client.close();

  var elsewhere = false;
  final result = await openMailCompose(
    context,
    client: client,
    intent: MailIntent.write(to: [MailPerson(address: address)]),
    me: me,
    onWeb: (_) => elsewhere = true,
  );
  if (result == MailComposed.saved) {
    Timer(_afterwards, client.close);
  } else {
    client.close();
  }
  if (elsewhere && context.mounted) await openLink(context, 'mailto:$address');
}

/// "Write to them", busy while Ridge looks whether it can do that itself.
class WriteButton extends StatefulWidget {
  const WriteButton({super.key, required this.store, required this.address});

  final CampusStore store;
  final String address;

  @override
  State<WriteButton> createState() => _WriteButtonState();
}

class _WriteButtonState extends State<WriteButton> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) => RidgeButton(
    label: 'Write to them',
    icon: PhosphorIconsRegular.envelopeSimple,
    variant: RidgeButtonStyle.tonal,
    small: true,
    loading: _busy,
    onPressed: _busy
        ? null
        : () async {
            setState(() => _busy = true);
            await writeTo(context, widget.store, widget.address);
            if (mounted) setState(() => _busy = false);
          },
  );
}
