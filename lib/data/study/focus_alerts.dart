import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// Marks a notification of the focus timer, so that a tap opens the timer.
const focusPayload = 'ridge-focus';

typedef FocusAlert = ({DateTime at, String title, String body});

/// Tells the student that time is up while Ridge is closed.
abstract interface class FocusAlerts {
  /// Whether this device can show them at all.
  bool get available;

  /// Asks for permission if needed. False when it was refused.
  Future<bool> allow();

  /// Replaces every earlier alert. False when the device refused.
  Future<bool> schedule(List<FocusAlert> alerts);

  /// Removes pending alerts and any that are still showing.
  Future<void> cancel();
}

/// Local notifications through the plugin that calendar reminders set up.
///
/// Ridge has no permission for exact alarms and does not ask for it, so Android
/// may show these a few minutes late while the phone is idle. The timer itself
/// is not affected.
class DeviceFocusAlerts implements FocusAlerts {
  DeviceFocusAlerts({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  Future<void> _queue = Future.value();

  static const firstId = 90001;
  static const _most = 20;

  @override
  bool get available =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<bool> allow() async {
    if (!available) return false;
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        return await android.requestNotificationsPermission() ?? false;
      }
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      return await ios?.requestPermissions(alert: true, sound: true) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// iOS keeps 64 waiting notifications for the whole app, and calendar
  /// reminders use up to 60. A long session then announces its next three
  /// changes and its end.
  static List<FocusAlert> _fitting(List<FocusAlert> alerts) =>
      defaultTargetPlatform == TargetPlatform.iOS && alerts.length > 4
      ? [...alerts.take(3), alerts.last]
      : alerts.take(_most).toList();

  @override
  Future<bool> schedule(List<FocusAlert> alerts) => _next(() async {
    await _clear();
    for (final (index, alert) in _fitting(alerts).indexed) {
      await _plugin.zonedSchedule(
        id: firstId + index,
        title: alert.title,
        body: alert.body,
        scheduledDate: tz.TZDateTime.from(alert.at, tz.UTC),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'ridge_focus',
            'Focus timer',
            channelDescription: 'When study time or a break is over',
            importance: Importance.high,
            priority: Priority.high,
            visibility: NotificationVisibility.private,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: focusPayload,
      );
    }
  });

  @override
  Future<void> cancel() => _next(_clear);

  Future<void> _clear() async {
    for (var index = 0; index < _most; index++) {
      await _plugin.cancel(id: firstId + index);
    }
  }

  /// One change at a time, so that a pause cannot overtake a start.
  Future<bool> _next(Future<void> Function() change) {
    if (!available) return Future.value(false);
    final done = _queue.then((_) async {
      try {
        await change();
        return true;
      } catch (_) {
        return false;
      }
    });
    _queue = done;
    return done;
  }
}
