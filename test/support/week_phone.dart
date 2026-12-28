import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart';

/// The phone: what waits on it, and whether it lets Ridge notify.
class WeekPhone extends Fake implements FlutterLocalNotificationsPlugin {
  final waiting =
      <int, ({String title, String body, String payload, DateTime at})>{};
  bool allows = true;

  /// What has arrived is shown, and waits no longer.
  DateTime Function() clock = DateTime.now;
  int asked = 0;
  DidReceiveNotificationResponseCallback? onTap;

  List<String> get says => [
    for (final item in [
      ...waiting.values,
    ]..sort((a, b) => a.at.compareTo(b.at)))
      '${item.title}: ${item.body}',
  ];

  @override
  T? resolvePlatformSpecificImplementation<
    T extends FlutterLocalNotificationsPlatform
  >() =>
      T == AndroidFlutterLocalNotificationsPlugin ? _Android(this) as T : null;

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  }) async {
    onTap = onDidReceiveNotificationResponse;
    return true;
  }

  @override
  Future<NotificationAppLaunchDetails?>
  getNotificationAppLaunchDetails() async => null;

  @override
  Future<List<PendingNotificationRequest>>
  pendingNotificationRequests() async => [
    for (final MapEntry(:key, :value) in waiting.entries)
      if (value.at.isAfter(clock()))
        PendingNotificationRequest(key, value.title, value.body, value.payload),
  ];

  @override
  Future<void> cancel({required int id, String? tag}) async =>
      waiting.remove(id);

  @override
  Future<void> zonedSchedule({
    required int id,
    required TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    String? title,
    String? body,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    expect(androidScheduleMode, AndroidScheduleMode.inexactAllowWhileIdle);
    waiting[id] = (
      title: title!,
      body: body!,
      payload: payload!,
      at: DateTime.fromMillisecondsSinceEpoch(
        scheduledDate.millisecondsSinceEpoch,
        isUtc: true,
      ),
    );
  }

  void tap(String payload) => onTap!(
    NotificationResponse(
      notificationResponseType: NotificationResponseType.selectedNotification,
      payload: payload,
    ),
  );
}

class _Android extends Fake implements AndroidFlutterLocalNotificationsPlugin {
  _Android(this.phone);

  final WeekPhone phone;

  @override
  Future<bool?> requestNotificationsPermission() async {
    phone.asked++;
    return phone.allows;
  }

  @override
  Future<bool?> areNotificationsEnabled() async => phone.allows;
}
