import 'dart:async';

import 'package:flutter/foundation.dart'
    show ValueListenable, visibleForTesting;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../api/amathuba/amathuba_client.dart';
import '../api/exams/exam_web_session.dart';
import '../api/portal/student_portal.dart';
import '../api/transport/request_log.dart';
import '../core/device_security.dart';
import '../core/exam_celebrations.dart';
import '../data/campus/building.dart';
import '../data/campus/building_source.dart';
import '../data/campus/uct_content.dart';
import '../data/clubs/followed_clubs.dart';
import '../data/exams/exam_sync.dart';
import '../data/exams/exam_watch.dart';
import '../data/live/live_data.dart';
import '../data/personal/personal_calendar.dart';
import '../data/schedule/student_timetable.dart';
import '../data/shuttles/shuttle_advice.dart' show JammieSheet, jammieAdvice;
import '../data/shuttles/shuttle_repository.dart';
import '../data/shuttles/shuttle_timetable.dart';
import '../data/start/start_list.dart';
import '../data/status/uct_status.dart';
import '../data/student_card/student_card.dart';
import '../data/study/study_desk.dart';
import '../features/mail/inbox_check.dart';
import '../features/notices/notices_feed.dart';

class CampusStore extends ChangeNotifier {
  CampusStore(
    this.preferences, {
    http.Client? client,
    StudentPortal? portal,
    Future<void> Function()? secondarySignOut,
    this._notices,
    this._study,
    this._card,
    this._live,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       studentPortal = portal ?? StudentPortal(),
       _client = client,
       _secondarySignOut =
           secondarySignOut ?? AmathubaClient.instance.disconnect {
    _shuttles = ShuttleRepository(
      preferences: preferences,
      content: content,
      favoriteIds: () => favorites,
      client: client,
      page: () => live.feed(jammieAdvice),
      now: _now,
    )..addListener(notifyListeners);
  }

  final SharedPreferences preferences;
  final StudentPortal studentPortal;
  final Future<void> Function() _secondarySignOut;
  final DateTime Function() _now;

  late final security = DeviceSecurity(preferences);
  late final examCelebrations = ExamCelebrations(preferences, studentPortal);
  late final examSync = ExamSync(studentPortal, WebExamSession.new);
  late final content = UctContent(studentPortal, preferences);

  /// The student's own entries and tasks, or a visitor's.
  late final personal = PersonalCalendar(preferences, studentPortal, now: _now);
  late final ShuttleRepository _shuttles;

  final http.Client? _client;

  // These start work of their own, so closing the store must not create them.
  NoticesFeed? _notices;
  StudyDesk? _study;
  StudentCard? _card;
  InboxCheck? _inbox;
  LiveData? _live;
  UctStatus? _status;
  StudentTimetable? _classes;
  FollowedClubs? _followedClubs;
  StartList? _startList;
  ExamWatch? _examWatch;

  /// Everything addressed to the student, for the bell, Today and the page.
  NoticesFeed get notices => _notices ??= NoticesFeed(
    portal: studentPortal,
    preferences: preferences,
    routes: () => routes,
    savedRoutes: () => favorites,
  );

  /// The student's classes, kept on this phone for a start without a network.
  StudentTimetable get classes => _classes ??= StudentTimetable(
    studentPortal,
    personal: personal,
    now: _now,
  );

  /// Mark plans and the study timer.
  StudyDesk get study => _study ??= StudyDesk(preferences, studentPortal);

  /// The student's name and UCT numbers, saved on this phone.
  StudentCard get card => _card ??= StudentCard(preferences, studentPortal);

  /// Finds out how much mail is unread while Mail is closed.
  InboxCheck get inbox => _inbox ??= InboxCheck(studentPortal, now: _now);

  /// The clubs and societies this student keeps at the top.
  FollowedClubs get followedClubs =>
      _followedClubs ??= FollowedClubs(preferences, personal);

  /// What the student has done for the start of this year.
  StartList get startList => _startList ??= StartList(preferences, personal);

  /// Waits for the next exam timetable and says when it is here.
  ExamWatch get examWatch => _examWatch ??= ExamWatch(
    sync: examSync,
    live: live,
    preferences: preferences,
    personal: personal,
  );

  /// What official pages say right now. Public, so signing out leaves it alone.
  LiveData get live => _live ??= LiveData(client: _client);

  /// What UCT has posted about something that is down.
  UctStatus get status => _status ??= UctStatus(live, now: _now);

  late final _theme = ValueNotifier(_savedTheme);
  DateTime? _catalogueVersion;
  bool _disposed = false;

  VoidCallback? onSignedOut;

  LiveFeed<List<Building>>? _buildingFeed;
  List<Building>? _testBuildings;

  /// UCT's buildings, departments and offices, as last read. This only looks:
  /// a page that shows them opens the feed.
  List<Building> get buildings {
    if (_testBuildings case final fixed?) return fixed;

    final feed = _buildingFeed ??= live.feed(buildingDirectory)
      ..addListener(notifyListeners);
    return feed.value.valueOrNull ?? const [];
  }

  @visibleForTesting
  set buildings(List<Building> value) => _testBuildings = value;

  // Shuttle screens and the shell share the same repository state.
  List<ShuttleRoute> get routes => _shuttles.routes;

  set routes(List<ShuttleRoute> value) => _shuttles.routes = value;

  /// The timetables that UCT publishes as PDFs, with or without their times.
  List<JammieSheet> get jammieSheets => _shuttles.sheets;

  String? get shuttleError => _shuttles.shuttleError;

  Object? get shuttleTrouble => _shuttles.shuttleTrouble;

  ValueListenable<({int completed, int total})> get shuttleProgress =>
      _shuttles.shuttleProgress;

  Future<void> refreshShuttleCatalogue() => _shuttles.refreshShuttleCatalogue();

  Future<void> syncShuttles({bool force = false}) => _shuttles.syncShuttles(
    force: force,
    refreshCatalogue: () => _refreshShuttleSources(force: force),
  );

  Future<void> _refreshShuttleSources({required bool force}) async {
    await content.refresh(force: force);
    if (!_disposed) {
      await refreshShuttleCatalogue();
    }
  }

  Future<ShuttleRoute> refreshRoute(
    ShuttleRoute route, {
    bool discoverTabs = false,
    bool asked = false,
  }) => _shuttles.refreshRoute(route, discoverTabs: discoverTabs, asked: asked);

  bool shouldDiscoverShuttleTabs(ShuttleRoute route) =>
      _shuttles.shouldDiscoverShuttleTabs(route);

  String? boardingStop(String routeId) => _shuttles.boardingStop(routeId);

  Future<void> setBoardingStop(String routeId, String stop) =>
      _shuttles.setBoardingStop(routeId, stop);

  // Preferences

  Set<String> get favorites =>
      (preferences.getStringList('favorites') ?? []).toSet();

  ThemeMode get _savedTheme =>
      ThemeMode.values[preferences.getInt('themeMode')?.clamp(0, 2) ?? 0];

  ValueListenable<ThemeMode> get theme => _theme;

  ThemeMode get themeMode => _theme.value;

  bool get campusLight => preferences.getBool('campusLight') ?? true;

  bool get welcomed => preferences.getBool('ridgeWelcomed') ?? false;

  bool get miles => preferences.getBool('distanceMiles') ?? false;

  Future<void> setCampusLight(bool value) async {
    await preferences.setBool('campusLight', value);
    notifyListeners();
  }

  Future<void> completeWelcome() async {
    await preferences.setBool('ridgeWelcomed', true);
    notifyListeners();
  }

  Future<void> setMiles(bool value) async {
    await preferences.setBool('distanceMiles', value);
    notifyListeners();
  }

  bool isFavorite(String id) => favorites.contains(id);

  /// How long signing out waits for one step before it goes on without it.
  static const _cleanUpLimit = Duration(seconds: 3);

  /// Ends the UCT session, whatever goes wrong on the way there.
  ///
  /// When Amathuba could not be disconnected this throws after everything else
  /// is done, because its sign-in may still be stored on the phone.
  Future<void> signOut() async {
    (Object, StackTrace)? connected;
    try {
      await _secondarySignOut().timeout(_cleanUpLimit);
    } on MissingPluginException {
      // Platforms without secure storage have no sign-in to remove.
    } catch (error, stack) {
      connected = (error, stack);
    }
    await _cleanUp(() => notices.signedOut());

    // These hide what they show at once and tidy up afterwards. Nothing may
    // wait between them and the portal: while it still has a session, any
    // change in it opens the student's own entries again.
    final hidden = [
      _cleanUp(() => personal.signedOut()),
      _cleanUp(() => study.signedOut()),
      _cleanUp(() => card.signedOut()),
      _cleanUp(() => classes.signedOut()),
    ];
    try {
      await studentPortal.signOut();
    } finally {
      onSignedOut?.call();
    }
    await Future.wait(hidden);
    if (connected case (final error, final stack)) {
      Error.throwWithStackTrace(error, stack);
    }
  }

  /// Starts [step] at once. It can neither fail nor hold up the sign-out.
  static Future<void> _cleanUp(FutureOr<void> Function() step) async {
    try {
      final rest = step();
      if (rest is Future<void>) await rest.timeout(_cleanUpLimit);
    } catch (_) {
      // The next step matters more than this one.
    }
  }

  Future<void> load() async {
    await Future.wait([
      content.load().then((_) => logStep('university content')),
      _shuttles.load().then((_) => logStep('Jammie times')),
      // Who was signed in here. Reads the phone and asks nobody.
      studentPortal
          .recall()
          .then((_) {
            logStep('account');
            return classes.open();
          })
          .then((_) => logStep('classes')),
    ]);
    content.addListener(_contentChanged);
  }

  void _contentChanged() {
    final updatedAt = content.updatedAt;
    if (_disposed || updatedAt == null || updatedAt == _catalogueVersion) {
      return;
    }

    _catalogueVersion = updatedAt;
    unawaited(refreshShuttleCatalogue());
  }

  Future<void> toggleFavorite(String id) async {
    final updated = favorites;
    if (!updated.add(id)) {
      updated.remove(id);
    }

    await preferences.setStringList('favorites', updated.toList());
    notifyListeners();
  }

  Future<void> setTheme(ThemeMode mode) async {
    await preferences.setInt('themeMode', mode.index);
    if (_disposed) return;

    _theme.value = _savedTheme;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    content.removeListener(_contentChanged);
    _shuttles.dispose();
    content.dispose();
    _examWatch?.dispose();
    examSync.dispose();
    _followedClubs?.dispose();
    _startList?.dispose();
    personal.dispose();
    _notices?.dispose();
    _study?.dispose();
    _card?.dispose();
    _inbox?.dispose();
    _status?.dispose();
    _live?.dispose();
    _classes?.dispose();
    studentPortal.dispose();
    security.dispose();
    _theme.dispose();
    super.dispose();
  }
}
