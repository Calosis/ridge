import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../data/portal/student_models.dart';
import '../data/schedule/campus_briefing.dart';

const reminderLeadTimes = <int, String>{
  -1: 'Off',
  0: 'At time of event',
  5: '5 minutes before',
  10: '10 minutes before',
  15: '15 minutes before',
  30: '30 minutes before',
  60: '1 hour before',
  120: '2 hours before',
  1440: '1 day before',
  10080: '1 week before',
};

typedef EventReminder = ({int id, StudentEvent event, DateTime at});

/// Stable IDs survive refreshes; all dates are absolute UTC instants, including
/// an event that crosses a day boundary when viewed in Cape Town.
List<EventReminder> planReminders(
  List<StudentEvent> events,
  Map<String, int> settings,
  DateTime now,
) {
  final planned = <int, EventReminder>{};
  final nowUtc = now.toUtc();
  for (final e in events) {
    final lead = settings[e.calendar] ?? -1;
    if (lead < 0 || e.start == null) continue;
    final start = e.start!.toUtc();
    final at = start.subtract(Duration(minutes: lead));
    if (!at.isAfter(nowUtc)) continue;
    var hash = 2166136261;
    for (final byte in utf8.encode(
      '${e.calendar}|${e.title}|${start.toIso8601String()}|${e.location}',
    )) {
      hash = ((hash ^ byte) * 16777619) & 0x3fffffff;
    }
    final id = 100000 + hash;
    planned[id] = (id: id, event: e, at: at);
  }
  final list = planned.values.toList()..sort((a, b) => a.at.compareTo(b.at));
  // iOS allows 64 pending requests. Keep the nearest 60 on every platform.
  return list.take(60).toList();
}

typedef _Notification = ({DateTime at, String title, String body});

class CalendarReminders extends ChangeNotifier {
  CalendarReminders(
    this.preferences,
    this.briefing, {
    FlutterLocalNotificationsPlugin? plugin,
  }) : plugin = plugin ?? FlutterLocalNotificationsPlugin() {
    briefing.addListener(_changed);
    _sessionGeneration = briefing.portal.generation;
  }

  final SharedPreferences preferences;
  final CampusBriefing briefing;
  final FlutterLocalNotificationsPlugin plugin;
  VoidCallback? onOpen;
  bool ready = false;
  bool disposed = false;
  String? error;
  int _revision = 0;
  int _sessionGeneration = 0;
  Future<void> _queue = Future.value();
  Future<void>? _initializing;
  Map<int, _Notification>? _scheduled;

  Map<String, int> get settings {
    try {
      return Map<String, int>.from(
        jsonDecode(preferences.getString('calendarReminderSettings') ?? '{}'),
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> initialize() {
    if (disposed ||
        ready ||
        kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return Future.value();
    }

    return _initializing ??= _initialize().whenComplete(() {
      _initializing = null;
    });
  }

  Future<void> _initialize() async {
    try {
      await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
          iOS: IOSInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (_) {
          if (!disposed) onOpen?.call();
        },
      );
      final launch = await plugin.getNotificationAppLaunchDetails();
      if (disposed) return;

      ready = true;
      if (launch?.didNotificationLaunchApp == true) onOpen?.call();
      _changed();
    } catch (_) {
      error = 'Calendar reminders aren’t available on this device.';
    }
  }

  Future<void> setLead(String calendar, int minutes) async {
    if (!reminderLeadTimes.containsKey(minutes)) return;
    if (minutes >= 0) {
      if (!ready) await initialize();
      final android = plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final ios = plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      final granted =
          await android?.requestNotificationsPermission() ??
          await ios?.requestPermissions(
            alert: true,
            sound: true,
            badge: true,
          ) ??
          false;
      if (!granted) {
        error =
            'Allow notifications in your device settings to enable reminders.';
        notifyListeners();
        return;
      }
    }
    final values = settings;
    values[calendar] = minutes;
    await preferences.setString('calendarReminderSettings', jsonEncode(values));
    error = null;
    _changed();
    notifyListeners();
    await _queue;
  }

  void _changed() {
    if (disposed) return;

    final generation = briefing.portal.generation;
    if (_sessionGeneration != generation) {
      _sessionGeneration = generation;
      // A signed-out or different account must never inherit scheduled events.
      if (!briefing.portal.authenticated) {
        preferences.remove('calendarReminderSettings');
      }
    }
    final revision = ++_revision;
    _queue = _queue.then((_) => _sync(revision));
  }

  Future<void> _sync(int revision) async {
    bool isCurrent() => !disposed && revision == _revision;
    if (!ready || !isCurrent()) return;

    try {
      final planned = <int, _Notification>{
        if (briefing.portal.authenticated)
          for (final reminder in planReminders(
            briefing.events,
            settings,
            DateTime.now(),
          ))
            reminder.id: (
              at: reminder.at,
              title: reminder.event.title,
              body:
                  '${hhmm(reminder.event.start!)}'
                  '${reminder.event.location.isEmpty ? '' : ' · ${reminder.event.location}'}',
            ),
      };
      final previous = _scheduled;
      if (mapEquals(planned, previous)) return;

      // The platform returns pending IDs but omits their trigger dates.
      final pendingIds =
          previous?.keys ??
          (await plugin.pendingNotificationRequests())
              .where((request) => request.payload == 'uct-calendar')
              .map((request) => request.id);
      if (!isCurrent()) return;

      // An interrupted update must reconcile again with the platform.
      _scheduled = null;
      for (final id in pendingIds) {
        if (!isCurrent()) return;
        if (previous == null || previous[id] != planned[id]) {
          await plugin.cancel(id: id);
        }
      }
      for (final MapEntry(key: id, value: reminder) in planned.entries) {
        if (!isCurrent()) return;
        if (previous?[id] == reminder) continue;

        await plugin.zonedSchedule(
          id: id,
          title: reminder.title,
          body: reminder.body,
          scheduledDate: tz.TZDateTime.from(reminder.at, tz.UTC),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'uct_calendar',
              'UCT calendar reminders',
              channelDescription: 'Upcoming classes and events',
              visibility: NotificationVisibility.private,
            ),
            iOS: DarwinNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: 'uct-calendar',
        );
      }
      if (isCurrent()) _scheduled = planned;
    } catch (_) {
      error = 'Reminders didn’t update. Reopen reminder settings to retry.';
      if (!disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    disposed = true;
    _revision++;
    briefing.removeListener(_changed);
    super.dispose();
  }
}
