import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/core/calendar_reminders.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart';

class _ReminderPortal extends StudentPortal {
  @override
  int generation = 0;

  void expire() {
    authenticated = false;
    generation++;
    notifyListeners();
  }
}

class _ReminderBriefing extends CampusBriefing {
  _ReminderBriefing(super.portal);

  void publish(List<StudentEvent> items) {
    events = items;
    notifyListeners();
  }
}

class _RecordingNotifications extends Fake
    implements FlutterLocalNotificationsPlugin {
  final pending = <int, PendingNotificationRequest>{
    123: const PendingNotificationRequest(
      123,
      'Old event',
      null,
      'uct-calendar',
    ),
    456: const PendingNotificationRequest(
      456,
      'Other notification',
      null,
      'other',
    ),
  };
  final canceled = <int>[];
  final scheduled = <({int id, String? title, DateTime at})>[];
  int initializations = 0;
  int reads = 0;

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  }) async {
    initializations++;
    return true;
  }

  @override
  Future<NotificationAppLaunchDetails?>
  getNotificationAppLaunchDetails() async => null;

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async {
    reads++;
    return pending.values.toList();
  }

  @override
  Future<void> cancel({required int id, String? tag}) async {
    canceled.add(id);
    pending.remove(id);
  }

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
    scheduled.add((
      id: id,
      title: title,
      at: DateTime.fromMillisecondsSinceEpoch(
        scheduledDate.millisecondsSinceEpoch,
        isUtc: true,
      ),
    ));
    pending[id] = PendingNotificationRequest(id, title, body, payload);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Reminder sync preserves unchanged entries and cancels only modified or signed-out reminders', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({
      'calendarReminderSettings': '{"Classes":15,"Labs":10}',
    });
    final preferences = await SharedPreferences.getInstance();
    final portal = _ReminderPortal()..authenticated = true;
    final briefing = _ReminderBriefing(portal);
    final plugin = _RecordingNotifications();
    final reminders = CalendarReminders(preferences, briefing, plugin: plugin);
    addTearDown(() {
      reminders.dispose();
      briefing.dispose();
      portal.dispose();
    });

    final tomorrow = DateTime.now().toUtc().add(const Duration(days: 1));
    final start = DateTime.utc(tomorrow.year, tomorrow.month, tomorrow.day, 10);
    StudentEvent event(String name, String calendar) => StudentEvent.fromJson({
      'description1': name,
      'start': start.toIso8601String(),
    }, calendar: calendar);
    List<StudentEvent> events() => [
      event('Lecture', 'Classes'),
      event('Lab', 'Labs'),
    ];

    briefing.publish(events());
    await Future.wait([reminders.initialize(), reminders.initialize()]);
    await pumpEventQueue();
    expect(plugin.initializations, 1);
    expect(plugin.reads, 1);
    expect(plugin.canceled, [123]);
    expect(plugin.scheduled, hasLength(2));
    final lecture = plugin.scheduled.firstWhere(
      (entry) => entry.title == 'Lecture',
    );
    final lab = plugin.scheduled.firstWhere((entry) => entry.title == 'Lab');

    briefing.publish(events());
    await pumpEventQueue();
    expect(plugin.reads, 1);
    expect(plugin.canceled, [123]);
    expect(plugin.scheduled, hasLength(2));

    await preferences.setString(
      'calendarReminderSettings',
      '{"Classes":15,"Labs":30}',
    );
    briefing.publish(events());
    await pumpEventQueue();
    expect(plugin.reads, 1);
    expect(plugin.canceled, [123, lab.id]);
    expect(plugin.scheduled, hasLength(3));
    expect(
      plugin.scheduled.last.at,
      start.subtract(const Duration(minutes: 30)),
    );

    portal.expire();
    await pumpEventQueue();
    expect(plugin.canceled.skip(2), unorderedEquals([lecture.id, lab.id]));
    expect(plugin.pending.keys, [456]);
    expect(preferences.containsKey('calendarReminderSettings'), isFalse);
  });
}
