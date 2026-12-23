import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/mail/mail_access.dart';
import '../../data/mail/mail_models.dart';

/// What can be done to messages: by swiping, by choosing several, and from the
/// open message. All three ask [mailDeeds], so they never offer different
/// things.
enum MailDeed {
  read('Read', 'Mark as read', PhosphorIconsRegular.envelopeSimpleOpen),
  unread('Unread', 'Mark as unread', PhosphorIconsRegular.envelopeSimple),
  flag('Flag', 'Flag for later', PhosphorIconsRegular.flag),
  unflag('Unflag', 'Remove flag', PhosphorIconsRegular.flagPennant),
  archive('Archive', 'Archive', PhosphorIconsRegular.archive),
  inbox('To Inbox', 'Move to Inbox', PhosphorIconsRegular.tray),
  move('Move', 'Move to a folder', PhosphorIconsRegular.folderSimple),
  delete('Delete', 'Delete', PhosphorIconsRegular.trash);

  const MailDeed(this.short, this.label, this.icon);

  /// Under an icon, where there is room for one word.
  final String short;
  final String label;
  final IconData icon;

  /// The messages leave the folder they are in.
  bool get moves => index >= archive.index;
}

/// What [messages] in a folder of this [kind] need and this account may do.
/// Empty when Ridge can only read the mailbox.
List<MailDeed> mailDeeds(
  Iterable<MailMessage> messages, {
  required MailAccess access,
  required MailFolderKind kind,
}) {
  if (!access.mark) return const [];

  final drafts = kind == MailFolderKind.drafts;
  final unread = messages.isEmpty || messages.any((m) => !m.isRead);
  final flagged = messages.isNotEmpty && messages.every((m) => m.isFlagged);
  return [
    if (!drafts && kind != MailFolderKind.sent)
      if (unread) MailDeed.read else if (access.organise) MailDeed.unread,
    if (!drafts) flagged ? MailDeed.unflag : MailDeed.flag,
    if (access.organise) ...[
      if (!drafts) ...[
        switch (kind) {
          MailFolderKind.archive ||
          MailFolderKind.deleted ||
          MailFolderKind.junk => MailDeed.inbox,
          _ => MailDeed.archive,
        },
        MailDeed.move,
      ],
      // Emptying Deleted Items is for good, and stays in Outlook.
      if (kind != MailFolderKind.deleted) MailDeed.delete,
    ],
  ];
}
