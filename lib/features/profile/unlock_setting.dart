import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/device_security.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

/// The lock of Ridge in You, and what it needs from the phone.
class UnlockSetting extends StatelessWidget {
  const UnlockSetting({super.key, required this.security});

  final DeviceSecurity security;

  /// Whether there is anything to say. Not before the phone has answered.
  static bool shows(DeviceSecurity security) =>
      security.available != null || security.enabled;

  Future<void> _change(BuildContext context, bool on) async {
    if (!on) return security.disable();
    if (await security.enable()) return;
    if (!context.mounted) return;
    if (security.trouble case final trouble?) {
      showRidgeToast(context, 'Not turned on. ${trouble.words}');
    }
  }

  Future<void> _openSettings(BuildContext context) async {
    if (await security.openSettings() || !context.mounted) return;
    showRidgeToast(context, 'Open your phone’s settings to set a screen lock.');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: security,
    builder: (context, _) {
      final way = security.way;
      final missing = security.available == false;
      final settings = DeviceSecurity.canOpenSettings
          ? 'Open phone settings'
          : null;
      void open() => _openSettings(context);
      if (missing && !security.enabled) {
        return RidgeNote(
          DeviceSecurity.canOpenSettings
              ? 'To lock Ridge, your phone needs a screen lock first.'
              : 'To lock Ridge, first set a passcode in your device’s settings.',
          action: settings,
          onAction: settings == null ? null : open,
        );
      }
      void change(bool on) => _change(context, on);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RidgeGroup(
            children: [
              // A RidgeSwitchRow, but no text size may cut off who can open it.
              MergeSemantics(
                child: RidgeRow(
                  title: 'Lock Ridge',
                  titleLines: 4,
                  subtitle:
                      'Asks for ${way.words} after five minutes away. Anyone who knows '
                      '${way.onlyBackup ? 'it' : way.backup} can open Ridge.',
                  subtitleLines: 12,
                  icon: PhosphorIconsDuotone.lockKey,
                  color: context.rc.erica,
                  onTap: security.busy ? null : () => change(!security.enabled),
                  trailing: Switch(
                    value: security.enabled,
                    onChanged: security.busy ? null : change,
                  ),
                ),
              ),
            ],
          ),
          if (missing) ...[
            const SizedBox(height: RidgeSpace.m),
            RidgeNote(
              'Your phone has no screen lock any more. Set one, or Ridge asks '
              'for your UCT sign-in next time.',
              tone: RidgeTone.caution,
              action: settings,
              onAction: settings == null ? null : open,
            ),
          ] else if (security.widened && !way.onlyBackup) ...[
            const SizedBox(height: RidgeSpace.m),
            RidgeNote(
              'New: when ${way.words} doesn’t work, ${way.backup} opens '
              'Ridge too.',
              onDismiss: security.understood,
            ),
          ],
        ],
      );
    },
  );
}
