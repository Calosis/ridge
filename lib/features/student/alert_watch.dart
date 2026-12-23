import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Whether this phone will really tell the student about a new UCT notice.
enum AlertWatchState {
  /// This platform has no background check.
  unavailable,
  off,

  /// Switched on, but the phone does not let Ridge show notifications.
  blocked,

  /// Switched on, but the phone does not let Ridge run in the background.
  restricted,

  /// Switched on, and waiting for the student to sign in to UCT again.
  paused,

  /// Switched on, and Android has the check in its plan.
  on,
}

/// What Android reports about the background check, without interpretation.
@immutable
class AlertWatchStatus {
  const AlertWatchStatus({
    this.available = true,
    this.enabled = false,
    this.allowed = true,
    this.restricted = false,
    this.paused = false,
    this.scheduled = false,
    this.failing = false,
    this.lastSuccess,
  });

  factory AlertWatchStatus.fromMap(Map<Object?, Object?> map) {
    final last = map['lastSuccess'];
    return AlertWatchStatus(
      enabled: map['enabled'] == true,
      allowed: map['allowed'] == true,
      restricted: map['restricted'] == true,
      paused: map['paused'] == true,
      scheduled: map['scheduled'] == true,
      failing: map['failing'] == true,
      lastSuccess: last is int && last > 0
          ? DateTime.fromMillisecondsSinceEpoch(last, isUtc: true)
          : null,
    );
  }

  static const unavailable = AlertWatchStatus(available: false);

  final bool available;
  final bool enabled;

  /// Notifications are on for Ridge, and for this kind of notification.
  final bool allowed;

  /// The student limited Ridge's battery use in Android's settings.
  final bool restricted;

  /// UCT ended the session, twice in a row by the check's own count.
  final bool paused;

  /// Android holds the job. False after "Force stop", until Ridge opens.
  final bool scheduled;

  /// The last check got no usable answer.
  final bool failing;

  /// When UCT last answered a background check.
  final DateTime? lastSuccess;

  /// [ended] is set when the app itself saw UCT end the session, which the next
  /// background checks still have to find out.
  AlertWatchState state({bool ended = false}) => !available
      ? AlertWatchState.unavailable
      : !enabled
      ? AlertWatchState.off
      : !allowed
      ? AlertWatchState.blocked
      : ended || paused
      ? AlertWatchState.paused
      : restricted || !scheduled
      ? AlertWatchState.restricted
      : AlertWatchState.on;
}

/// The Android side of "tell me about new UCT notices". See
/// AlertNotifications.kt for what it does between two openings of the app.
class AlertWatch {
  const AlertWatch();

  static const channel = MethodChannel('ridge/session');

  Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<AlertWatchStatus> status() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return AlertWatchStatus.unavailable;
    }
    final map = await _call<Map<Object?, Object?>>('alertNotificationStatus');
    return map == null
        ? AlertWatchStatus.unavailable
        : AlertWatchStatus.fromMap(map);
  }

  /// Asks for permission when Android wants that. [known] are the notices the
  /// student has already received, which are not news.
  Future<bool> enable(String owner, List<String> known) async =>
      await _call<bool>('setAlertNotifications', {
        'enabled': true,
        'owner': owner,
        'codes': known,
      }) ??
      false;

  Future<void> disable() =>
      _call<bool>('setAlertNotifications', {'enabled': false});

  /// The app has just read the inbox with a live session: nothing in it needs
  /// announcing, and a paused check can go on. Does nothing while it is off.
  Future<void> inboxRead(String owner, List<String> codes) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    await _call<void>('alertInboxRead', {'owner': owner, 'codes': codes});
  }

  /// Android's own page about Ridge's notifications, or about the app.
  Future<void> openSettings({bool battery = false}) =>
      _call<void>('openAlertSettings', {'battery': battery});
}
