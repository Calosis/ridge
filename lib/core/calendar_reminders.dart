import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../data/exams/exam_alerts.dart' show examPayload;
import '../data/personal/personal_calendar.dart';
import '../data/portal/student_models.dart';
import '../data/schedule/campus_briefing.dart';
import 'campus_clock.dart';
import 'week/week_source.dart';
import 'week/week_words.dart';

/// The hours on Sunday at which a student can hear about the week ahead, and
/// the one that is suggested: early enough to still do something about Monday.
const weekHours = [15, 16, 17, 18, 19, 20, 21];
const defaultWeekHour = 18;

const reminderLeadTimes = <int, String>{
  -1: 'Off',
  0: 'When it starts',
  5: '5 minutes before',
  10: '10 minutes before',
  15: '15 minutes before',
  30: '30 minutes before',
  60: '1 hour before',
  120: '2 hours before',
  1440: '1 day before',
  10080: '1 week before',
};

/// iOS holds 64 waiting notifications. The same on every platform.
const reminderLimit = 60;

typedef EventReminder = ({int id, StudentEvent event, DateTime at});

/// Stable IDs survive refreshes; all dates are absolute UTC instants, including
/// an event that crosses a day boundary when viewed in Cape Town.
List<EventReminder> planReminders(
  List<StudentEvent> events,
  Map<String, int> settings,
  DateTime now, {
  int limit = reminderLimit,
}) {
  final planned = <int, EventReminder>{};
  final nowUtc = now.toUtc();
  for (final e in events) {
    final lead = settings[e.calendar] ?? -1;
    if (lead < 0 || e.start == null) continue;
    final start = e.start!.toUtc();
    final at = start.subtract(Duration(minutes: lead));
    if (!at.isAfter(nowUtc)) continue;
    var hash = 2166136261;
    // UCT's own venue only: writing one down does not make it another reminder.
    for (final byte in utf8.encode(
      '${e.calendar}|${e.title}|${start.toIso8601String()}|${e.givenLocation}',
    )) {
      hash = ((hash ^ byte) * 16777619) & 0x3fffffff;
    }
    final id = 100000 + hash;
    planned[id] = (id: id, event: e, at: at);
  }
  final list = planned.values.toList()..sort((a, b) => a.at.compareTo(b.at));
  return list.take(limit).toList();
}

/// Where a reminder comes from.
enum ReminderSource { uct, entry, task, week }

/// A notification as the phone will show it, and what it is about.
@immutable
class PlannedReminder {
  const PlannedReminder({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    required this.start,
    required this.source,
    this.calendar = '',
    this.examTimetable = false,
    this.itemId = '',
    this.courseCode = '',
    this.hue,
    this.repeats = false,
  });

  /// What [reminder] looks like on the phone. Set [exam] for an event from the
  /// exam timetable.
  factory PlannedReminder.uct(EventReminder reminder, {bool exam = false}) {
    final event = reminder.event;
    return PlannedReminder(
      id: reminder.id,
      at: reminder.at,
      title: event.title,
      body: [
        _when(event.start!, reminder.at, wholeDay: event.allDay),
        if (event.location.isNotEmpty) event.location,
      ].join(' · '),
      start: event.start!,
      source: ReminderSource.uct,
      calendar: event.calendar,
      examTimetable: exam,
      courseCode: event.courseCode,
    );
  }

  final int id;

  /// An instant, like [start].
  final DateTime at;
  final String title;
  final String body;

  /// When the thing itself begins, or a task is due.
  final DateTime start;
  final ReminderSource source;

  /// UCT's name for the calendar. Empty for what the student added.
  final String calendar;

  /// From the exam timetable, which loads apart from the calendars.
  final bool examTimetable;

  /// The occurrence or task to open. Empty for UCT's events.
  final String itemId;
  final String courseCode;
  final PersonalHue? hue;
  final bool repeats;

  bool _sameOnPhone(PlannedReminder? other) =>
      other != null &&
      other.at == at &&
      other.title == title &&
      other.body == body;
}

/// The reminders that a student set on their own entries and open tasks, in
/// order. Repeats are written out one by one, at most [limit] of each entry.
List<PlannedReminder> planPersonalReminders(
  Iterable<PersonalEntry> entries,
  Iterable<PersonalTask> tasks,
  DateTime now, {
  int limit = reminderLimit,
}) {
  final planned = <PlannedReminder>[];
  final today = campusDay(uctTime(now));
  for (final entry in entries) {
    if (entry.remind == null) continue;

    var count = 0;
    var next = entry.nextOn(today);
    while (next != null && count < limit) {
      final at = next.remindAt!;
      if (at.isAfter(now)) {
        count++;
        planned.add(
          PlannedReminder(
            id: _personalId(next.id),
            at: at,
            title: next.title,
            body: [
              _when(next.start, at, wholeDay: next.allDay),
              if (next.place.isNotEmpty) next.place,
            ].join(' · '),
            start: next.start,
            source: ReminderSource.entry,
            itemId: next.id,
            courseCode: next.courseCode,
            hue: entry.hue,
            repeats: next.repeats,
          ),
        );
      }
      next = next.repeats
          ? entry.nextOn(next.day.add(const Duration(days: 1)))
          : null;
    }
  }
  for (final task in tasks) {
    final at = task.remindAt;
    if (at == null || !at.isAfter(now)) continue;

    final wholeDay = task.dueTime == null;
    final start = wholeDay ? campusInstant(task.dueDay!) : task.due!;
    planned.add(
      PlannedReminder(
        id: _personalId(task.id),
        at: at,
        title: task.title,
        body: [
          'Due ${_when(start, at, wholeDay: wholeDay, inSentence: true)}',
          if (task.courseCode.isNotEmpty) task.courseCode,
        ].join(' · '),
        start: start,
        source: ReminderSource.task,
        itemId: task.id,
        courseCode: task.courseCode,
      ),
    );
  }
  return planned..sort((a, b) => a.at.compareTo(b.at));
}

/// Numbers that UCT's reminders cannot have.
int _personalId(String item) {
  var hash = 2166136261;
  for (final byte in utf8.encode(item)) {
    hash = ((hash ^ byte) * 16777619) & 0x1fffffff;
  }
  return 1100000000 + hash;
}

/// When something is, as seen from the moment that its reminder arrives:
/// "14:00", "Tomorrow, 14:00", or "Thursday, 14 March".
String _when(
  DateTime start,
  DateTime at, {
  required bool wholeDay,
  bool inSentence = false,
}) {
  final day = campusDay(uctTime(start));
  final near = switch (day.difference(campusDay(uctTime(at))).inDays) {
    0 => wholeDay ? 'Today' : '',
    1 => 'Tomorrow',
    _ => null,
  };
  return [
    if (near == null)
      campusDate(day)
    else if (near.isNotEmpty)
      inSentence ? near.toLowerCase() : near,
    if (!wholeDay) hhmm(start),
  ].join(', ');
}

/// A reminder of UCT's that waits on the phone while its calendar is not
/// loaded here.
typedef _Kept = ({int id, DateTime at, String calendar, bool exam});

/// The phone's permission to show what Ridge sends.
class NotificationPermission {
  NotificationPermission([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// For screens that let a student set a reminder. Replaced in tests.
  static NotificationPermission instance = NotificationPermission();

  final FlutterLocalNotificationsPlugin _plugin;

  /// Asks the student, unless the phone already has an answer.
  Future<bool> request() async =>
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission() ??
      await _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, sound: true, badge: true) ??
      false;
}

/// Keeps the phone's waiting notifications in step with UCT's calendars and
/// with what the student added.
class CalendarReminders extends ChangeNotifier {
  CalendarReminders(
    this.preferences,
    this.briefing, {
    this.personal,
    this.week,
    FlutterLocalNotificationsPlugin? plugin,
    this._now = DateTime.now,
  }) : plugin = plugin ?? FlutterLocalNotificationsPlugin() {
    briefing.addListener(_changed);
    briefing.portal.addListener(_changed);
    personal?.addListener(_changed);
    week?.reminded.addListener(_changed);
    _sessionGeneration = briefing.portal.generation;
  }

  static const _settingsKey = 'calendarReminderSettings';
  static const _scheduleKey = 'calendarReminders.scheduled.v1';
  static const _uctPayload = 'uct-calendar';
  static const _personalPayload = 'ridge-personal:';
  static const _focusPayload = 'ridge-focus';

  /// Also stands for the calendar of the week ahead where reminders are kept.
  static const _weekPayload = 'ridge-week';
  static const _weekKey = 'weekAhead.hour.v1';

  /// Four numbers in turn, so that one that is still on the lock screen is not
  /// replaced by the next.
  static const _weekId = 90201;

  /// Repeats further away than this wait until everything else has a place.
  static const _repeatHorizon = Duration(days: 28);

  final SharedPreferences preferences;
  final CampusBriefing briefing;

  /// The student's own entries and tasks. Also tells whose reminders these
  /// are: an expired session is still the same student, a sign-out is not.
  final PersonalCalendar? personal;

  /// What the notification on Sunday is made from. Without it there is none.
  final WeekSource? week;
  final FlutterLocalNotificationsPlugin plugin;
  final DateTime Function() _now;

  /// A reminder was tapped.
  VoidCallback? onOpen;

  /// The same, for an entry or task of the student's own. Takes its id.
  /// Without it, [onOpen] is called.
  ValueChanged<String>? onOpenItem;

  /// The notification of the focus timer was tapped. The study feature plans
  /// that one; this class only receives every tap.
  VoidCallback? onOpenFocus;

  /// The same for a notification about the exam timetable.
  VoidCallback? onOpenExams;

  /// The same for the one about the week ahead.
  VoidCallback? onOpenWeek;
  bool ready = false;
  bool disposed = false;
  String? error;
  int _revision = 0;
  int _sessionGeneration = 0;
  Future<void> _queue = Future.value();
  Future<void>? _initializing;
  AppLifecycleListener? _lifecycle;

  /// What this run of Ridge put on the phone, and for whom.
  Map<int, PlannedReminder>? _scheduled;
  Set<int> _keptIds = const {};
  String? _scheduledFor;

  Map<String, int> get settings {
    try {
      return Map<String, int>.from(
        jsonDecode(preferences.getString(_settingsKey) ?? '{}') as Map,
      );
    } catch (_) {
      return {};
    }
  }

  /// The hour on Sunday at which the week ahead arrives, or null while it is
  /// off. It is off until the student switches it on, also for somebody who
  /// has other reminders.
  int? get weekHour {
    final hour = preferences.getInt(_weekKey);
    return hour != null && hour >= 0 ? hour : null;
  }

  /// Whether the student has said yes or no to it before. Ridge asks once.
  bool get weekAnswered => preferences.containsKey(_weekKey);

  /// Switches the week ahead on, or off with null.
  Future<void> setWeekHour(int? hour) async {
    if (hour != null && !weekHours.contains(hour)) return;
    if (hour != null && !await allow()) return;

    await preferences.setInt(_weekKey, hour ?? -1);
    error = null;
    _changed();
    notifyListeners();
    await _queue;
  }

  /// Everything of UCT's that a bell can ring for: its calendars, and those
  /// exams of the timetable that are not in them.
  List<StudentEvent> get events {
    if (personal == null) return briefing.events;

    final listed = {for (final e in briefing.events) (e.courseCode, e.start)};
    return [
      ...briefing.events,
      for (final exam in briefing.portal.examEvents)
        if (!listed.contains((exam.courseCode, exam.start))) exam,
    ];
  }

  /// Everything that will arrive, in order, as the phone will show it.
  /// [now] is an instant.
  List<PlannedReminder> upcoming(DateTime now) => _plan(now).planned;

  /// How many more there are than a phone holds at a time. They are added when
  /// Ridge is opened again.
  int later(DateTime now) => _plan(now).later;

  /// How many of UCT's reminders are still on the phone while the calendars
  /// they came from are not loaded. They arrive, but [upcoming] cannot tell
  /// what they say.
  int kept(DateTime now) => _plan(now).kept.length;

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
        onDidReceiveNotificationResponse: (response) => _open(response.payload),
      );
      final launch = await plugin.getNotificationAppLaunchDetails();
      if (disposed) return;

      ready = true;
      // Those that did not fit come in as the ones before them pass.
      _lifecycle ??= AppLifecycleListener(onResume: _changed);
      if (launch?.didNotificationLaunchApp == true) {
        _open(launch?.notificationResponse?.payload);
      }
      _changed();
    } catch (_) {
      error = 'Reminders don’t work on this phone.';
    }
  }

  void _open(String? payload) {
    if (disposed) return;

    if (payload == _focusPayload) {
      onOpenFocus?.call();
    } else if (payload == examPayload && onOpenExams != null) {
      onOpenExams!();
    } else if (payload == _weekPayload && onOpenWeek != null) {
      onOpenWeek!();
    } else if (payload != null &&
        payload.startsWith(_personalPayload) &&
        onOpenItem != null) {
      onOpenItem!(payload.substring(_personalPayload.length));
    } else {
      onOpen?.call();
    }
  }

  /// Whether the phone lets Ridge notify, asking the student where it can.
  /// When it does not, [error] says what to do.
  Future<bool> allow() async {
    if (!ready) await initialize();
    final granted = await NotificationPermission(plugin).request();
    if (disposed) return granted;

    error = granted ? null : 'Allow notifications for Ridge in your phone’s settings to get reminders.';
    notifyListeners();
    return granted;
  }

  Future<void> setLead(String calendar, int minutes) async {
    if (!reminderLeadTimes.containsKey(minutes)) return;
    if (minutes >= 0 && !await allow()) return;

    final values = settings;
    values[calendar] = minutes;
    await preferences.setString(_settingsKey, jsonEncode(values));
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
      // Without [personal] there is no telling who comes next.
      if (personal == null && !briefing.portal.authenticated) {
        preferences
          ..remove(_settingsKey)
          ..remove(_weekKey);
      }
    }
    final revision = ++_revision;
    _queue = _queue.then((_) => _sync(revision));
  }

  /// Whose reminders these are at this moment.
  String get _owner =>
      personal?.space ??
      (briefing.portal.authenticated ? 'account' : PersonalCalendar.visitor);

  /// Whether what UCT says about [calendar] is known here. If it is not, the
  /// reminders that are on the phone are the best there is.
  bool _isLoaded(String calendar, {required bool exam}) {
    if (personal == null) return true;
    if (exam) return briefing.portal.examsUpdated != null;

    return briefing.portal.authenticated &&
        briefing.updatedAt != null &&
        briefing.calendars.isNotEmpty &&
        !briefing.missing.contains(calendar);
  }

  ({List<PlannedReminder> planned, List<_Kept> kept, int later}) _plan(
    DateTime now,
  ) {
    final owner = _owner, leads = settings, saved = _saved;
    final uct = owner == PersonalCalendar.visitor
        ? const <PlannedReminder>[]
        : [
            for (final reminder in planReminders(events, leads, now))
              PlannedReminder.uct(
                reminder,
                exam: !briefing.events.contains(reminder.event),
              ),
          ];
    final ids = {for (final reminder in uct) reminder.id};
    final kept = [
      if (owner != PersonalCalendar.visitor && saved.owner == owner)
        for (final item in saved.items)
          if (item.at.isAfter(now) &&
              !ids.contains(item.id) &&
              (leads[item.calendar] ?? -1) >= 0 &&
              !_isLoaded(item.calendar, exam: item.exam))
            item,
    ];

    // The same for the week ahead: with nothing from UCT here, what is on the
    // phone was right when it was planned.
    final sundays = _sundays(now);
    if (sundays.isNotEmpty &&
        owner != PersonalCalendar.visitor &&
        saved.owner == owner &&
        briefing.eventsAt == null) {
      kept.addAll(
        saved.items.where(
          (item) =>
              item.calendar == _weekPayload &&
              sundays.any((sunday) => sunday.at == item.at),
        ),
      );
    }
    final waiting = {for (final item in kept) item.id};
    final weeks = [
      for (final sunday in sundays)
        if (!waiting.contains(sunday.id)) ?_weekReminder(sunday),
    ];

    // The nearest first, except that the tenth repeat of a weekly shift does
    // not take the place of something that happens once.
    final horizon = now.add(_repeatHorizon);
    final all = <({bool last, DateTime at, Object item})>[
      for (final reminder in uct.followedBy(
        planPersonalReminders(
          personal?.entries ?? const [],
          personal?.tasks ?? const [],
          now,
        ),
      ))
        (
          last: reminder.repeats && reminder.at.isAfter(horizon),
          at: reminder.at,
          item: reminder,
        ),
      for (final reminder in weeks)
        (last: false, at: reminder.at, item: reminder),
      for (final item in kept) (last: false, at: item.at, item: item),
    ];
    all.sort(
      (a, b) => a.last == b.last
          ? a.at.compareTo(b.at)
          : a.last
          ? 1
          : -1,
    );
    final chosen = [for (final entry in all.take(reminderLimit)) entry.item];
    return (
      planned: chosen.whereType<PlannedReminder>().toList()
        ..sort((a, b) => a.at.compareTo(b.at)),
      kept: chosen.whereType<_Kept>().toList(),
      later: all.length - chosen.length,
    );
  }

  /// The next two Sundays on which the week ahead is told, in instants. Two,
  /// so that somebody who only opens Ridge from this notification gets the
  /// next one too.
  List<({int id, DateTime at, DateTime monday})> _sundays(DateTime now) {
    final hour = weekHour;
    if (hour == null || week == null) return const [];

    final today = campusDay(uctTime(now));
    final sunday = today.add(Duration(days: DateTime.sunday - today.weekday));
    return [
      for (var i = 0; i < 3; i++)
        if (sunday.add(Duration(days: 7 * i)) case final day)
          (
            // fact: any day will do that the weeks are counted from
            id: _weekId + day.difference(DateTime.utc(2024)).inDays ~/ 7 % 4,
            at: campusInstant(day.add(Duration(hours: hour))),
            monday: day.add(const Duration(days: 1)),
          ),
    ].where((sunday) => sunday.at.isAfter(now)).take(2).toList();
  }

  /// What it says then, or null when it has nothing to say.
  PlannedReminder? _weekReminder(
    ({int id, DateTime at, DateTime monday}) sunday,
  ) {
    final (:id, :at, :monday) = sunday;
    final notice = weekNotice(
      week!.read(monday, at: at),
      usual: week!.isUsual(monday),
    );
    return notice == null
        ? null
        : PlannedReminder(
            id: id,
            at: at,
            title: notice.title,
            body: notice.body,
            start: campusInstant(monday),
            source: ReminderSource.week,
            calendar: _weekPayload,
          );
  }

  Future<void> _sync(int revision) async {
    bool isCurrent() => !disposed && revision == _revision;
    if (!ready || !isCurrent()) return;

    try {
      final now = _now(), owner = _owner;
      final before = _scheduledFor ?? _saved.owner;
      if (before != owner && before != PersonalCalendar.visitor) {
        // Another student, or none, must never inherit reminders.
        await preferences.remove(_settingsKey);
        await preferences.remove(_weekKey);
        await preferences.remove(_scheduleKey);
        if (!isCurrent()) return;
      }

      final plan = _plan(now);
      final planned = {
        for (final reminder in plan.planned) reminder.id: reminder,
      };
      final kept = {for (final item in plan.kept) item.id};
      final previous = _scheduled;
      if (previous != null &&
          _scheduledFor == owner &&
          setEquals(kept, _keptIds) &&
          planned.length == previous.length &&
          planned.values.every((r) => r._sameOnPhone(previous[r.id]))) {
        return;
      }

      // The platform returns pending IDs but omits their trigger dates.
      final onPhone = previous != null
          ? {...previous.keys, ..._keptIds}
          : (await plugin.pendingNotificationRequests())
                .where((request) => _isOurs(request.payload))
                .map((request) => request.id)
                .toSet();
      if (!isCurrent()) return;

      // Written down first, so that an update which is cut short leaves no
      // reminder unaccounted for.
      await _remember(owner, plan.planned, plan.kept);
      // An interrupted update must reconcile again with the platform.
      _scheduled = null;
      for (final id in onPhone) {
        if (!isCurrent()) return;

        final old = previous?[id], next = planned[id];
        if (kept.contains(id)) continue;
        // It is replaced below, or stays.
        if (next != null && (old == null || next._sameOnPhone(old))) continue;
        // It has arrived. Cancelling would take it away before it is read.
        if (next == null &&
            before == owner &&
            old != null &&
            !old.at.isAfter(now)) {
          continue;
        }
        await plugin.cancel(id: id);
      }
      for (final reminder in planned.values) {
        if (!isCurrent()) return;
        if (reminder._sameOnPhone(previous?[reminder.id])) continue;

        await plugin.zonedSchedule(
          id: reminder.id,
          title: reminder.title,
          body: reminder.body,
          scheduledDate: tz.TZDateTime.from(reminder.at, tz.UTC),
          notificationDetails: switch (reminder.source) {
            ReminderSource.uct => _uctDetails,
            ReminderSource.week => _weekDetails(reminder.body),
            _ => _personalDetails,
          },
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: switch (reminder.source) {
            ReminderSource.uct => _uctPayload,
            ReminderSource.week => _weekPayload,
            _ => '$_personalPayload${reminder.itemId}',
          },
        );
      }
      if (!isCurrent()) return;

      _scheduled = planned;
      _keptIds = kept;
      _scheduledFor = owner;
    } catch (_) {
      error = 'Your reminders didn’t update. Turn them off and on again.';
      if (!disposed) notifyListeners();
    }
  }

  static const _uctDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'uct_calendar',
      'UCT calendar reminders',
      channelDescription: 'Upcoming classes and events',
      visibility: NotificationVisibility.private,
    ),
    iOS: DarwinNotificationDetails(),
  );

  static const _personalDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'ridge_personal',
      'Your entries and tasks',
      channelDescription: 'Reminders you set on what you added yourself',
      visibility: NotificationVisibility.private,
    ),
    iOS: DarwinNotificationDetails(),
  );

  /// Its words may take more than the one line that Android shows at first.
  static NotificationDetails _weekDetails(String body) => NotificationDetails(
    android: AndroidNotificationDetails(
      'ridge_week',
      'Your week ahead',
      channelDescription: 'What the next week holds, on Sunday',
      visibility: NotificationVisibility.private,
      styleInformation: BigTextStyleInformation(body),
    ),
    iOS: const DarwinNotificationDetails(),
  );

  static bool _isOurs(String? payload) =>
      payload != null &&
      (payload == _uctPayload ||
          payload == _weekPayload ||
          payload.startsWith(_personalPayload));

  /// UCT's reminders, and those of the week ahead, that were given to the
  /// phone, by number and time. What they say is not written down.
  ({String owner, List<_Kept> items}) get _saved {
    try {
      final data = jsonDecode(preferences.getString(_scheduleKey)!) as Map;
      return (
        owner: data['space'] as String,
        items: [
          for (final item in data['items'] as List)
            (
              id: item['id'] as int,
              at: DateTime.fromMillisecondsSinceEpoch(
                item['at'] as int,
                isUtc: true,
              ),
              calendar: item['calendar'] as String,
              exam: item['exam'] as bool,
            ),
        ],
      );
    } catch (_) {
      return (owner: PersonalCalendar.visitor, items: const []);
    }
  }

  Future<void> _remember(
    String owner,
    List<PlannedReminder> planned,
    List<_Kept> kept,
  ) => preferences.setString(
    _scheduleKey,
    jsonEncode({
      'space': owner,
      'items': [
        for (final (:id, :at, :calendar, :exam) in kept.followedBy([
          for (final r in planned)
            if (r.calendar.isNotEmpty)
              (id: r.id, at: r.at, calendar: r.calendar, exam: r.examTimetable),
        ]))
          {
            'id': id,
            'at': at.millisecondsSinceEpoch,
            'calendar': calendar,
            'exam': exam,
          },
      ],
    }),
  );

  @override
  void dispose() {
    disposed = true;
    _revision++;
    _lifecycle?.dispose();
    briefing.removeListener(_changed);
    briefing.portal.removeListener(_changed);
    personal?.removeListener(_changed);
    week?.reminded.removeListener(_changed);
    super.dispose();
  }
}
