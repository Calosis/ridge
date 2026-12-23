import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/mail/mail_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';

const inboxFolder = 'inbox';
const allMail = '*';

/// What is known about the student's folders right now.
@immutable
class MailFolders {
  const MailFolders({this.all = const [], this.address = '', this.error});

  final List<MailFolder> all;
  final String address;
  final String? error;

  /// Outlook lists the inbox under an ID of its own. Ridge always asks for it
  /// by its well-known name, so the two are matched here.
  MailFolder? get inbox => all
      .where(
        (f) => f.id == inboxFolder || mailFolderKind(f) == MailFolderKind.inbox,
      )
      .firstOrNull;

  MailFolder? byId(String id) =>
      id == inboxFolder ? inbox : all.where((f) => f.id == id).firstOrNull;

  String label(String id) => switch (id) {
    inboxFolder => 'Inbox',
    allMail => 'All mail',
    _ => byId(id)?.name ?? 'Mail folder',
  };

  /// The role of the folder on screen. [allMail] has none.
  MailFolderKind kind(String id) => switch (id) {
    inboxFolder => MailFolderKind.inbox,
    _ => switch (byId(id)) {
      final folder? => mailFolderKind(folder),
      null => MailFolderKind.other,
    },
  };

  MailFolders copyWith({
    List<MailFolder>? all,
    String? address,
    String? Function()? error,
  }) => MailFolders(
    all: all ?? this.all,
    address: address ?? this.address,
    error: error == null ? this.error : error(),
  );
}

/// What Outlook uses a folder for. Goes by its usual name until Outlook has
/// said so itself.
MailFolderKind mailFolderKind(MailFolder folder) =>
    folder.kind != MailFolderKind.other
    ? folder.kind
    : switch (folder.name.toLowerCase()) {
        'inbox' => MailFolderKind.inbox,
        'sent items' || 'sent' || 'outbox' => MailFolderKind.sent,
        'drafts' => MailFolderKind.drafts,
        'archive' => MailFolderKind.archive,
        'deleted items' || 'trash' => MailFolderKind.deleted,
        'junk email' || 'junk e-mail' || 'spam' => MailFolderKind.junk,
        _ => MailFolderKind.other,
      };

/// Opened from the title. Returns the chosen folder's ID.
Future<String?> showMailFolders(
  BuildContext context, {
  required ValueListenable<MailFolders> folders,
  required String selected,
  required VoidCallback onRetry,
}) => showRidgeSheet<String>(
  context,
  title: 'Folders',
  subtitle: folders.value.address.isEmpty ? null : folders.value.address,
  builder: (context) => ValueListenableBuilder(
    valueListenable: folders,
    builder: (context, value, _) {
      final inbox = value.inbox;
      final others = value.all.where((f) => f.id != inbox?.id);
      Widget row(String id, String name, int unread, IconData icon) =>
          _FolderRow(
            name: name,
            icon: icon,
            unread: unread,
            selected: id == selected,
            onTap: () => Navigator.pop(context, id),
          );
      return RidgeBleed(
        amount: RidgeSpace.m,
        child: Column(
          children: [
            row(
              inboxFolder,
              'Inbox',
              inbox?.unread ?? 0,
              _icon(MailFolderKind.inbox),
            ),
            row(allMail, 'All mail', 0, PhosphorIconsRegular.stack),
            for (final folder in others)
              row(
                folder.id,
                folder.name,
                folder.unread,
                _icon(mailFolderKind(folder)),
              ),
            if (value.error case final error?)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: RidgeNote(error, action: 'Try again', onAction: onRetry),
              ),
          ],
        ),
      );
    },
  ),
);

IconData _icon(MailFolderKind kind) => switch (kind) {
  MailFolderKind.inbox => PhosphorIconsRegular.tray,
  MailFolderKind.sent => PhosphorIconsRegular.paperPlaneTilt,
  MailFolderKind.drafts => PhosphorIconsRegular.pencilSimpleLine,
  MailFolderKind.archive => PhosphorIconsRegular.archive,
  MailFolderKind.deleted => PhosphorIconsRegular.trash,
  MailFolderKind.junk => PhosphorIconsRegular.warningOctagon,
  MailFolderKind.other => PhosphorIconsRegular.folderSimple,
};

/// Asks where messages should go. Drafts and Sent are left out: Outlook fills
/// those itself.
Future<MailFolder?> showMailMove(
  BuildContext context, {
  required int count,
  required String from,
  required Future<List<MailFolder>> Function() load,
}) => showRidgeSheet<MailFolder>(
  context,
  title: count == 1 ? 'Move message' : 'Move $count messages',
  builder: (_) => _MoveTargets(from: from, load: load),
);

class _MoveTargets extends StatefulWidget {
  const _MoveTargets({required this.from, required this.load});

  final String from;
  final Future<List<MailFolder>> Function() load;

  @override
  State<_MoveTargets> createState() => _MoveTargetsState();
}

class _MoveTargetsState extends State<_MoveTargets> {
  late Future<List<MailFolder>> folders = widget.load();

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: folders,
    builder: (context, state) {
      if (state.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(child: RidgeLoader()),
        );
      }
      if (state.hasError) {
        return RidgeNote(
          'Your folders didn’t load.',
          action: 'Try again',
          onAction: () => setState(() => folders = widget.load()),
        );
      }
      final targets = [
        for (final folder in state.data!)
          if (!const {
                MailFolderKind.sent,
                MailFolderKind.drafts,
              }.contains(mailFolderKind(folder)) &&
              folder.id != widget.from &&
              !(widget.from == inboxFolder &&
                  mailFolderKind(folder) == MailFolderKind.inbox))
            folder,
      ];
      if (targets.isEmpty) {
        return const RidgeEmpty(
          compact: true,
          icon: PhosphorIconsRegular.folderSimple,
          title: 'No other folders',
          message: 'You can add folders to your mailbox in Outlook.',
        );
      }
      return RidgeBleed(
        amount: RidgeSpace.m,
        child: Column(
          children: [
            for (final folder in targets)
              _FolderRow(
                name: folder.name,
                icon: _icon(mailFolderKind(folder)),
                depth: folder.depth,
                onTap: () => Navigator.pop(context, folder),
              ),
          ],
        ),
      );
    },
  );
}

class _FolderRow extends StatelessWidget {
  const _FolderRow({
    required this.name,
    required this.icon,
    this.unread = 0,
    this.selected = false,
    this.depth = 0,
    required this.onTap,
  });

  final String name;
  final IconData icon;
  final int unread;
  final bool selected;

  /// How far it is nested in other folders.
  final int depth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Semantics(
      container: true,
      selected: selected,
      child: RidgePress(
        haptic: true,
        depth: .985,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: EdgeInsets.fromLTRB(
            12 + 22.0 * depth.clamp(0, 4),
            11,
            12,
            11,
          ),
          decoration: selected
              ? ShapeDecoration(
                  color: context.isNight ? c.line : c.sunk,
                  shape: ridgeShape(RidgeRadius.control),
                )
              : null,
          child: Row(
            children: [
              Icon(icon, size: 21, color: selected ? c.ink : c.ink2),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  name,
                  style: selected ? context.type.lead : context.type.body,
                ),
              ),
              if (unread > 0) ...[
                const SizedBox(width: 12),
                Text(
                  '$unread',
                  semanticsLabel: '$unread unread',
                  style: context.type.code.copyWith(
                    color: c.link,
                    fontWeight: FontWeight.w600,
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
