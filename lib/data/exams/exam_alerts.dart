import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'exam_release.dart';

/// Marks a notification about exams, so that a tap opens them.
const examPayload = 'ridge-exams';

/// What the check that runs while Ridge is closed looks out for: that UCT's
/// public notice says a timetable is out. It carries nothing about the student,
/// and runs only for those who switched that check on.
@immutable
class ExamDuty {
  const ExamDuty({
    required this.season,
    required this.cycle,
    required this.year,
    required this.from,
    required this.until,
  });

  /// `ExamSeason.key`, so that one timetable is told once.
  final String season;
  final ExamCycle cycle;
  final int year;

  /// Instants. Nothing is asked before or after.
  final DateTime from;
  final DateTime until;

  Map<String, Object> toMap() => {
    'season': season,
    'cycle': cycle.name,
    'year': year,
    'from': from.millisecondsSinceEpoch,
    'until': until.millisecondsSinceEpoch,
  };

  @override
  bool operator ==(Object other) =>
      other is ExamDuty && mapEquals(other.toMap(), toMap());

  @override
  int get hashCode => Object.hash(season, from, until);
}

/// The check that runs while Ridge is closed: whether it is on, and which
/// season it has told the student about.
typedef ExamBackground = ({bool on, String told});

/// Tells the student about their exam timetable outside of Ridge.
abstract interface class ExamAlerts {
  /// Whether this device can show notifications at all.
  bool get available;

  /// Asks for permission if needed. False when it was refused.
  Future<bool> allow();

  /// The one reminder that a timetable is due. Replaces the one before.
  Future<void> remind(DateTime at, String title, String body);
  Future<void> forget();

  /// Shows something now. Does nothing without the student's permission.
  Future<void> tell(String title, String body);

  Future<ExamBackground> background();

  /// What the background check looks out for from now on. Null for nothing.
  Future<void> assign(ExamDuty? duty);

  /// Whether the student pays for this connection. False when the phone does
  /// not say.
  Future<bool> metered();
}

/// Local notifications through the plugin that calendar reminders set up, and
/// Android's check for new notices.
class DeviceExamAlerts implements ExamAlerts {
  DeviceExamAlerts({FlutterLocalNotificationsPlugin? plugin}) : _given = plugin;

  static const _channel = MethodChannel('ridge/session');
  static const reminderId = 90101;
  static const newsId = 90102;

  final FlutterLocalNotificationsPlugin? _given;
  late final _plugin = _given ?? FlutterLocalNotificationsPlugin();

  @override
  bool get available =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<bool> allow() async =>
      await _try(() async {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        if (android != null) return android.requestNotificationsPermission();
        return _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, sound: true);
      }) ??
      false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'ridge_exams',
      'Exam timetable',
      channelDescription: 'When your exam timetable is out or changes',
      visibility: NotificationVisibility.private,
    ),
    iOS: DarwinNotificationDetails(),
  );

  @override
  Future<void> remind(DateTime at, String title, String body) => _try(
    () => _plugin.zonedSchedule(
      id: reminderId,
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: examPayload,
    ),
  );

  @override
  Future<void> forget() => _try(() => _plugin.cancel(id: reminderId));

  @override
  Future<void> tell(String title, String body) => _try(
    () => _plugin.show(
      id: newsId,
      title: title,
      body: body,
      notificationDetails: _details,
      payload: examPayload,
    ),
  );

  @override
  Future<ExamBackground> background() async {
    final status = !_android
        ? null
        : await _try(
            () => _channel.invokeMethod<Map<Object?, Object?>>(
              'alertNotificationStatus',
            ),
          );
    return (
      on: status?['enabled'] == true && status?['allowed'] == true,
      told: '${status?['examsTold'] ?? ''}',
    );
  }

  @override
  Future<void> assign(ExamDuty? duty) async {
    if (!_android) return;
    await _try(
      () => _channel.invokeMethod<void>('assignExamCheck', duty?.toMap()),
    );
  }

  @override
  Future<bool> metered() async =>
      _android &&
      (await _try(() => _channel.invokeMethod<bool>('isMetered')) ?? false);

  /// A phone that will not show a notification still shows the exams.
  Future<T?> _try<T>(Future<T?>? Function() action) async {
    if (!available) return null;
    try {
      return await action();
    } catch (_) {
      return null;
    }
  }
}
