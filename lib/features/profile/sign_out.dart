import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../today/pins/today_shelf.dart';

/// Something the student typed into Ridge that is kept on this phone, apart
/// for each account.
class AddedData {
  const AddedData({required this.find, required this.delete});

  /// What [account] has of it here, in words that fit after "your", such as
  /// "tasks". Empty when there is nothing. Without an account it is about
  /// whoever uses Ridge now: an expired session no longer has a name.
  final Future<List<String>> Function(String? account) find;

  /// Removes it for [account] only.
  final Future<void> Function(String? account) delete;
}

/// Everything a student can add to Ridge themselves.
List<AddedData> addedDataOf(CampusStore store) => [
  AddedData(find: store.personal.find, delete: store.personal.delete),
  AddedData(find: store.study.find, delete: store.study.delete),
  AddedData(find: store.card.find, delete: store.card.delete),
  AddedData(find: store.followedClubs.find, delete: store.followedClubs.delete),
  AddedData(find: store.startList.find, delete: store.startList.delete),
  AddedData(
    find: TodayShelf.of(store).find,
    delete: TodayShelf.of(store).delete,
  ),
];

/// Storage that does not answer must not keep anyone signed in.
const _patience = Duration(seconds: 2);

/// Asks, then signs out. Deletes [added] first when the student chose that:
/// once the account is gone, nothing could find its data any more.
Future<void> confirmSignOut(
  BuildContext context, {
  required String? account,
  required List<AddedData> added,
  required Future<void> Function() signOut,
}) async {
  // The button that asked is gone once the student is signed out, the pages
  // under it are not.
  final pages = Navigator.of(context);
  final here = <AddedData>[];
  final names = <String>[];
  for (final data in added) {
    try {
      final found = await data.find(account).timeout(_patience);
      if (found.isEmpty) continue;
      here.add(data);
      names.addAll(found);
    } catch (_) {
      // It cannot be read, but it may be there. Offer to remove it.
      here.add(data);
    }
  }
  if (!context.mounted) return;

  final delete = await showRidgeSheet<bool>(
    context,
    title: 'Sign out of UCT?',
    builder: (_) => _SignOutSheet(hasAdded: here.isNotEmpty, names: names),
  );
  if (delete == null) return;

  if (delete) {
    try {
      for (final data in here) {
        await data.delete(account).timeout(_patience);
      }
    } catch (_) {
      if (context.mounted) {
        showRidgeToast(
          context,
          'Not deleted. You’re still signed in.',
          icon: PhosphorIconsRegular.warningCircle,
        );
      }
      return;
    }
  }
  if (pages.mounted) await leaveUct(pages.context, signOut);
}

/// Signs out, and says so when only half of it worked.
///
/// `CampusStore.signOut` always closes UCT's session. It throws afterwards when
/// Amathuba could not be disconnected, and can be called again for that.
/// [pages] has to outlive the sign-out, as a navigator's context does.
Future<void> leaveUct(
  BuildContext pages,
  Future<void> Function() signOut,
) async {
  try {
    await signOut();
  } catch (_) {
    if (!pages.mounted) return;
    showRidgeToast(
      pages,
      'You’re signed out of UCT, but still signed in to Amathuba.',
      icon: PhosphorIconsRegular.warningCircle,
      action: 'Try again',
      onAction: () => leaveUct(pages, signOut),
    );
  }
}

/// Closes with whether to delete what was added, or null to stay signed in.
class _SignOutSheet extends StatefulWidget {
  const _SignOutSheet({required this.hasAdded, required this.names});

  final bool hasAdded;
  final List<String> names;

  @override
  State<_SignOutSheet> createState() => _SignOutSheetState();
}

class _SignOutSheetState extends State<_SignOutSheet> {
  bool delete = false;

  /// "Your calendar entries, tasks and typed-in marks".
  String get _what => switch (widget.names) {
    [] => 'What you added',
    [final only] => 'Your $only',
    [...final most, final last] => 'Your ${most.join(', ')} and $last',
  };

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Your UCT information is removed from this phone. Saved places and routes stay.',
        style: context.type.body.copyWith(color: context.rc.ink2),
      ),
      if (widget.hasAdded) ...[
        const SizedBox(height: RidgeSpace.l),
        RidgeGroup(
          children: [
            // A RidgeSwitchRow, but no text size may cut off what is deleted.
            MergeSemantics(
              child: RidgeRow(
                title: 'Also delete what I added on this phone',
                titleLines: 5,
                subtitle: delete
                    ? '$_what will be deleted for good.'
                    : '$_what will be hidden, and return when you sign in again.',
                subtitleLines: 12,
                onTap: () => setState(() => delete = !delete),
                trailing: Switch(
                  value: delete,
                  onChanged: (value) => setState(() => delete = value),
                ),
              ),
            ),
          ],
        ),
      ],
      const SizedBox(height: RidgeSpace.xl),
      RidgeButton(
        label: delete ? 'Delete and sign out' : 'Sign out',
        variant: RidgeButtonStyle.danger,
        expand: true,
        onPressed: () => Navigator.pop(context, delete),
      ),
      const SizedBox(height: RidgeSpace.s),
      RidgeButton(
        label: 'Cancel',
        variant: RidgeButtonStyle.outline,
        expand: true,
        onPressed: () => Navigator.pop(context),
      ),
    ],
  );
}
