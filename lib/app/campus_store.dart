import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../api/amathuba/amathuba_client.dart';
import '../api/exams/exam_web_session.dart';
import '../api/portal/student_portal.dart';
import '../core/device_security.dart';
import '../core/exam_celebrations.dart';
import '../data/bundled_campus_data.dart';
import '../data/campus/building.dart';
import '../data/campus/uct_content.dart';
import '../data/exams/exam_sync.dart';
import '../data/shuttles/shuttle_repository.dart';
import '../data/shuttles/shuttle_timetable.dart';

const shuttleWebsite =
    'https://uct.ac.za/students/services-transport-parking-uct-shuttle/route-maps-timetables';
const mapsWebsite = 'https://uct.ac.za/contacts-maps/campus-maps';
const portalWebsite = 'https://uct.ombiel.co.uk/campusm/home';

class CampusStore extends ChangeNotifier {
  CampusStore(
    this.preferences, {
    http.Client? client,
    StudentPortal? portal,
    Future<void> Function()? secondarySignOut,
  }) : studentPortal = portal ?? StudentPortal(),
       _secondarySignOut =
           secondarySignOut ?? AmathubaClient.instance.disconnect {
    _shuttles = ShuttleRepository(
      preferences: preferences,
      content: content,
      favoriteIds: () => favorites,
      client: client,
    )..addListener(notifyListeners);
  }

  final SharedPreferences preferences;
  final StudentPortal studentPortal;
  final Future<void> Function() _secondarySignOut;

  late final security = DeviceSecurity(preferences);
  late final examCelebrations = ExamCelebrations(preferences, studentPortal);
  late final examSync = ExamSync(studentPortal, WebExamSession.new);
  late final content = UctContent(studentPortal, preferences);
  late final ShuttleRepository _shuttles;

  late final _theme = ValueNotifier(_savedTheme);
  DateTime? _catalogueVersion;
  bool _disposed = false;

  List<Building> buildings = [];
  VoidCallback? onSignedOut;

  // Shuttle screens and the shell share the same repository state.
  List<ShuttleRoute> get routes => _shuttles.routes;

  set routes(List<ShuttleRoute> value) => _shuttles.routes = value;

  String? get shuttleError => _shuttles.shuttleError;

  ValueListenable<({int completed, int total})> get shuttleProgress =>
      _shuttles.shuttleProgress;

  int get shuttleSyncCompleted => shuttleProgress.value.completed;

  int get shuttleSyncTotal => shuttleProgress.value.total;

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
  }) => _shuttles.refreshRoute(route, discoverTabs: discoverTabs);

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

  List<String> get hubPins =>
      preferences.getStringList('hubPins') ??
      ['Amathuba', 'Results', 'Mail', 'Jammie'];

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

  Future<void> setHubPins(List<String> value) async {
    await preferences.setStringList('hubPins', value);
    notifyListeners();
  }

  bool isFavorite(String id) => favorites.contains(id);

  Future<void> signOut() async {
    try {
      await _secondarySignOut();
    } on MissingPluginException {
      // Platforms without secure storage can still close the portal session.
    } finally {
      await studentPortal.signOut();
      onSignedOut?.call();
    }
  }

  Future<void> load() async {
    await Future.wait([content.load(), _shuttles.load(), _loadBuildings()]);
    content.addListener(_contentChanged);
  }

  Future<void> _loadBuildings() async {
    final source = await loadCampusSnapshot(
      rootBundle,
      'assets/data/buildings.json',
    );
    if (source == null) return;

    buildings = (jsonDecode(source) as List)
        .map(
          (value) => Building.fromJson(Map<String, dynamic>.from(value as Map)),
        )
        .toList();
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
    examSync.dispose();
    studentPortal.dispose();
    security.dispose();
    _theme.dispose();
    super.dispose();
  }
}
