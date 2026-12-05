import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../api/portal/student_portal.dart';

class AlertNotificationSettings extends StatefulWidget {
  const AlertNotificationSettings({super.key, required this.portal});

  final StudentPortal portal;

  @override
  State<AlertNotificationSettings> createState() =>
      _AlertNotificationSettingsState();
}

class _AlertNotificationSettingsState extends State<AlertNotificationSettings> {
  static const channel = MethodChannel('ridge/session');

  bool enabled = false;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    try {
      final value =
          await channel.invokeMethod<bool>('alertNotificationsEnabled') ??
          false;
      if (mounted) setState(() => enabled = value);
    } on MissingPluginException {
      /* Unsupported platforms omit the switch. */
    } on PlatformException {
      /* Keep disabled until the user retries. */
    }
  }

  Future<void> toggle(bool value) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final alerts = value ? await widget.portal.alerts() : null;
      final ok =
          await channel.invokeMethod<bool>('setAlertNotifications', {
            'enabled': value,
            'owner': widget.portal.personId,
            'codes': alerts?.map((a) => a.code).toList() ?? <String>[],
          }) ??
          false;
      if (mounted) {
        setState(() {
          enabled = ok;
          if (value && !ok) error = 'Notifications are not enabled. Allow them in Android’s app notification settings, then retry.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Could not enable background alerts. Please check your connection and retry.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const SizedBox.shrink();
    }

    return Card(
      child: Column(
        children: [
          SwitchListTile(
            title: const Text('Background alert notifications'),
            subtitle: const Text(
              'Checks about every 15 minutes while your UCT session is valid. Android may delay checks. Notification previews contain no personal alert text.',
            ),
            value: enabled,
            onChanged: busy ? null : toggle,
          ),
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Padding(padding: const EdgeInsets.all(16), child: Text(error!)),
        ],
      ),
    );
  }
}
