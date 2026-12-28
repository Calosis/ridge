import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../app/campus_store.dart';
import '../../data/amathuba/amathuba_activity.dart';
import '../../data/exams/exam_details.dart';
import '../../data/live/public_holidays.dart';
import '../../data/portal/student_models.dart';
import '../../data/schedule/campus_briefing.dart';
import '../../data/shuttles/shuttle_timetable.dart';
import '../../features/amathuba/course_labels.dart';
import '../../features/shuttles/next_jammie.dart';
import '../../features/today/today_plan.dart';
import '../course_names.dart';
import 'coursework_feed.dart';
import 'widget_facts.dart';
import 'widget_timeline.dart';

/// The widgets Ridge offers for the home screen. The names are shared with
/// HomeWidgets.kt and WidgetSchedule.swift.
enum HomeWidgetKind {
  today('Today', 'Your classes, what is due and the next Jammie'),
  upNext('Up next', 'Your next class or exam, then the rest of the day'),
  coursework('Coursework', 'What is due next, and how long you have'),
  jammie('Jammie', 'The next Jammies from your stop');

  const HomeWidgetKind(this.title, this.description);

  final String title;
  final String description;
}

/// Keeps the home-screen widgets in step with what Ridge knows.
///
/// Whenever something they show changes, this writes the coming days to a
/// private file on the phone. Android and iOS draw the widgets from that file
/// alone, so they work while Ridge is closed.
class HomeWidgets with WidgetsBindingObserver {
  HomeWidgets({
    required this.store,
    required this.briefing,
    CourseworkFeed? coursework,
    CourseNames? names,
    DateTime Function()? now,
  }) : coursework = coursework ?? CourseworkFeed.instance,
       names = names ?? CourseNames.instance,
       _now = now ?? DateTime.now;

  static const channel = MethodChannel('ridge/widgets');

  /// Several feeds answer within moments of each other.
  static const _settle = Duration(milliseconds: 800);

  /// The frames reach days ahead, so without news they are only renewed when
  /// Ridge comes back after a while.
  static const _renewAfter = Duration(hours: 6);

  final CampusStore store;
  final CampusBriefing briefing;
  final CourseworkFeed coursework;
  final CourseNames names;
  final DateTime Function() _now;

  late final Listenable _sources = Listenable.merge([
    store,
    store.studentPortal,
    store.personal,
    briefing,
    names,
  ]);

  WidgetFacts _facts = const WidgetFacts();
  bool _ready = false;
  bool _disposed = false;

  /// Counts sign-outs on the native side, which refuses anything older.
  int _epoch = 0;
  Timer? _timer;
  Future<void> _writes = Future.value();
  String? _written;
  DateTime? _writtenAt;

  /// The same key as the student's own calendar. Null for a visitor.
  String? get _owner => store.personal.isVisitor ? null : store.personal.space;

  Future<void> start() async {
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }

    try {
      final saved = await channel.invokeMapMethod<String, dynamic>('read');
      _epoch = saved?['epoch'] as int? ?? 0;
      _facts = _readFacts(saved?['document'] as String?);
    } on MissingPluginException {
      return; // Nothing draws widgets here.
    } on PlatformException {
      // An unreadable file is replaced by the next write.
    }
    if (_disposed) return;

    _ready = true;
    channel.setMethodCallHandler(_called);
    WidgetsBinding.instance.addObserver(this);
    _sources.addListener(_changed);
    coursework.addListener(_workChanged);
    if (coursework.items != null || coursework.ended) _workChanged();
    _remind();
    _changed();
    unawaited(_loadHolidays());
    unawaited(canAdd());
  }

  /// Hands the deadlines in the file to the Amathuba tab, which shows them with
  /// their age while it waits for Amathuba. Only to the student they are about.
  void _remind() {
    final work = _facts.work, readAt = _facts.workAt;
    if (coursework.items != null ||
        work == null ||
        readAt == null ||
        _facts.owner != _owner) {
      return;
    }
    coursework.remembered.value = RememberedWork([
      for (final item in work)
        if (!item.own)
          AmathubaActivity.fromJson({
            'id': item.id,
            'dueDate': item.due.toUtc().toIso8601String(),
            'source': {
              'name': item.title,
              'organization': {'name': item.course},
            },
          }),
    ], readAt);
  }

  /// Buses run other times on a public holiday, also on one declared for this
  /// year only. The list is public and is asked for at most once a day.
  Future<void> _loadHolidays() async {
    if (jammieStop(store) == null) return;

    await store.live.feed(publicHolidays).open();
    if (!_disposed) _changed();
  }

  static WidgetFacts _readFacts(String? document) {
    if (document == null) return const WidgetFacts();
    try {
      final facts = (jsonDecode(document) as Map)['facts'];
      return facts == null
          ? const WidgetFacts()
          : WidgetFacts.fromJson(Map<String, dynamic>.from(facts as Map));
    } catch (_) {
      return const WidgetFacts(); // From another version, or cut short.
    }
  }

  Future<void> _called(MethodCall call) async {
    if (call.method != 'cleared' || _disposed) return;

    // Signed out. Nothing that belonged to the account may be written again.
    _epoch = call.arguments as int;
    _facts = WidgetFacts(owner: _owner);
    coursework.remembered.value = null;
    _written = null;
    _schedule(Duration.zero);
  }

  void _workChanged() {
    if (_disposed) return;
    if (_checkOwner()) return;

    final items = coursework.items, synced = coursework.synced;
    _facts = items == null || synced == null
        ? _facts.withWork(null, null)
        : _facts.withWork([for (final item in items) ?_work(item)], synced);
    _changed();
  }

  /// Drops everything that belongs to another account. True when an account
  /// was left behind.
  bool _checkOwner() {
    final owner = _owner;
    if (_facts.owner == owner) return false;

    final left = _facts.owner != null;
    _facts = left
        ? WidgetFacts(owner: owner)
        // A visitor can connect Amathuba first and sign in to UCT later.
        : WidgetFacts(owner: owner).withWork(_facts.work, _facts.workAt);
    _written = null;
    if (left) {
      _schedule(Duration.zero);
      // What is in memory may still be the last student's.
      coursework.remembered.value = null;
      if (coursework.items != null) coursework.clear();
    }
    return left;
  }

  void _changed() {
    if (_ready && !_disposed && !_checkOwner()) _schedule(_settle);
  }

  void _schedule(Duration delay) {
    if (_disposed || !_ready) return;

    // A sign-out that is waiting to be written is not put off by other news.
    if (_timer != null && delay > Duration.zero && _urgent) return;
    _urgent = delay == Duration.zero;
    _timer?.cancel();
    _timer = Timer(delay, () {
      _timer = null;
      _urgent = false;
      _writes = _writes.then((_) => _write());
    });
  }

  bool _urgent = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _changed();
      unawaited(_loadHolidays());
    }
    // Leaving Ridge is when the student next sees the widgets.
    if (state == AppLifecycleState.paused && _timer != null) {
      _schedule(Duration.zero);
    }
  }

  Future<void> _write() async {
    if (_disposed) return;
    _checkOwner();

    // The briefing says how old its classes are, also when they come from the
    // copy on this phone. A visitor has none.
    final at = _facts.owner == null ? null : briefing.eventsAt;
    _facts = _facts.withDay(
      lapsed: store.personal.lapsed,
      classes: at == null
          ? null
          : [for (final event in briefing.events) ?_event(event)],
      classesAt: at,
      classesUntil: at == null ? null : briefing.eventsUntil,
      partial: at != null && briefing.eventsPartial,
      exams: [
        if (_facts.owner != null)
          for (final event in store.studentPortal.examEvents) ?_event(event),
      ],
      nameOf: names.nameOf,
    );

    final now = _now().toUtc();
    final request = (
      facts: _facts,
      now: now,
      entries: _entries(now),
      tasks: _tasks(now),
      routes: store.routes,
      stop: jammieStop(store),
      holidays: jammieHolidays(store),
      campusLight: store.campusLight,
    );
    final key = _key(request);
    final written = _writtenAt;
    if (key == _written &&
        written != null &&
        now.difference(written) < _renewAfter) {
      return;
    }

    final epoch = _epoch;
    try {
      final document = await compute(_encode, request);
      if (_disposed || epoch != _epoch || request.facts.owner != _owner) return;

      final kept = await channel.invokeMethod<bool>('publish', {
        'epoch': epoch,
        'document': document,
      });
      if (kept == true) {
        _written = key;
        _writtenAt = now;
      }
    } on PlatformException {
      // The old frames stay up. The next change tries again.
    }
  }

  List<WidgetEvent> _entries(DateTime now) => [
    for (final entry in store.personal.between(
      now,
      now.add(const Duration(days: widgetDays)),
    ))
      WidgetEvent(
        id: entry.id,
        title: entry.title,
        start: entry.start,
        end: entry.end,
        allDay: entry.allDay,
        place: entry.place,
        code: entry.courseCode,
      ),
  ];

  List<WidgetWork> _tasks(DateTime now) => [
    for (final task in store.personal.dueTasks(
      now.add(const Duration(days: widgetDays * 2)),
    ))
      WidgetWork(
        id: task.id,
        title: task.title,
        // Without a time it is due when the day ends, which is midnight of the
        // next day.
        due: task.dueTime == null
            ? task.due!.subtract(const Duration(seconds: 1))
            : task.due!,
        course: task.courseCode,
        own: true,
        wholeDay: task.dueTime == null,
      ),
  ];

  static String _key(WidgetRequest request) => jsonEncode([
    request.facts.toJson(),
    request.facts.lapsed,
    request.facts.classesAt?.millisecondsSinceEpoch,
    request.facts.classesUntil?.millisecondsSinceEpoch,
    request.facts.partial,
    for (final event in [...?request.facts.classes, ...request.facts.exams])
      event.toJson(),
    for (final entry in request.entries) entry.toJson(),
    for (final task in request.tasks) task.toJson(),
    for (final route in request.routes)
      [route.id, route.checkedAt?.toString(), identityHashCode(route)],
    request.stop,
    request.holidays?.names.length,
    request.campusLight,
  ]);

  static WidgetEvent? _event(StudentEvent event) {
    final start = event.start;
    if (start == null) return null;

    final item = TodayClass(event);
    final end = item.publishedEnd == null ? null : event.end;
    if (event.calendar != 'Examinations') {
      return WidgetEvent(
        title: item.title,
        start: start,
        end: end,
        allDay: event.allDay,
        detail: item.kind ?? '',
        place: item.venue,
        code: event.courseCode,
      );
    }
    final exam = ExamDetails(event);
    return WidgetEvent(
      title: event.courseCode.isEmpty ? exam.subject : event.courseCode,
      start: start,
      end: end,
      detail: ['Exam', ?exam.paper].join(' · '),
      place: exam.venue,
      code: event.courseCode,
      exam: true,
    );
  }

  static WidgetWork? _work(AmathubaActivity item) {
    final due = item.due;
    if (due == null || item.completed) return null;

    final label = courseLabel(item.course);
    return WidgetWork(
      id: item.id,
      title: item.title,
      due: due,
      course: label.code.isEmpty ? label.title : label.code,
    );
  }

  // For settings: adding a widget from inside Ridge.

  /// Whether this phone's home screen lets an app offer it a widget. An iPhone
  /// does not, and is true when Ridge's widgets can be added by hand.
  static Future<bool> canAdd() async => addable = await _ask('canAdd');

  /// The last answer to [canAdd]. A page that knows it when it opens doesn't
  /// have to make room for another row while it does.
  static bool addable = false;

  /// Asks the home screen to place [kind]. The system shows its own question,
  /// so true means that it was asked, not that the answer was yes.
  static Future<bool> add(HomeWidgetKind kind) => _ask('add', kind.name);

  static Future<bool> _ask(String method, [Object? argument]) async {
    try {
      return await channel.invokeMethod<bool>(method, argument) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    if (!_ready) return;

    channel.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    _sources.removeListener(_changed);
    coursework.removeListener(_workChanged);
  }
}

/// Everything a snapshot is made from.
typedef WidgetRequest = ({
  WidgetFacts facts,
  DateTime now,
  List<WidgetEvent> entries,
  List<WidgetWork> tasks,
  List<ShuttleRoute> routes,
  String? stop,
  PublicHolidays? holidays,
  bool campusLight,
});

/// Runs beside the app: a week of published departures is a lot of rows.
String _encode(WidgetRequest request) => jsonEncode({
  ...widgetSnapshot(
    facts: request.facts,
    now: request.now,
    entries: request.entries,
    tasks: request.tasks,
    routes: request.routes,
    stop: request.stop,
    holidays: request.holidays,
    campusLight: request.campusLight,
  ),
  // For the next start, before Amathuba has answered.
  'facts': request.facts.toJson(),
});
