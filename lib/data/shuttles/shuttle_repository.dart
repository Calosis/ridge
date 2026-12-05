import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../api/shuttles/published_timetable_client.dart';
import '../bundled_campus_data.dart';
import '../campus/uct_content.dart';
import 'published_shuttles.dart';
import 'shuttle_timetable.dart';

/// Owns the timetable inventory, persisted route data and refresh progress.
class ShuttleRepository extends ChangeNotifier {
  ShuttleRepository({
    required this.preferences,
    required this.content,
    required this._favoriteIds,
    http.Client? client,
  }) : _client = PublishedTimetableClient(client: client);

  final SharedPreferences preferences;
  final UctContent content;
  final Set<String> Function() _favoriteIds;
  final PublishedTimetableClient _client;

  List<ShuttleRoute> routes = [];
  bool _disposed = false;
  Future<void>? _catalogueRefresh;
  Future<void>? _shuttleSync;
  Future<void> _shuttleParsing = Future.value();
  final Map<String, Future<ShuttleRoute>> _routeRefreshes = {};
  final _shuttleProgress = ValueNotifier((completed: 0, total: 0));

  ValueListenable<({int completed, int total})> get shuttleProgress =>
      _shuttleProgress;

  int get shuttleSyncCompleted => _shuttleProgress.value.completed;

  int get shuttleSyncTotal => _shuttleProgress.value.total;

  List<GuideItem>? _parsedGuideItems;
  List<PublishedRoute> _publishedRoutes = const [];

  bool shouldDiscoverShuttleTabs(ShuttleRoute route) {
    final at = DateTime.tryParse(
      preferences.getString('shuttleTabsDiscovered:${route.sourceUrl}') ?? '',
    );
    return at == null ||
        DateTime.now().difference(at) >= const Duration(hours: 1);
  }

  String? shuttleError;
  Future<void> load() async {
    final saved = _readSavedInventory();
    if (saved != null) {
      routes = saved.map(_withSavedTimetable).toList();
      return;
    }

    final source = await loadCampusSnapshot(
      rootBundle,
      'assets/data/shuttles.json',
    );
    if (source == null) return;

    final data = jsonDecode(source) as Map<String, dynamic>;
    routes = _decodeRoutes(data['routes'] as List)
        .map(_withSavedTimetable)
        .toList();
  }

  List<ShuttleRoute>? _readSavedInventory() {
    final saved = preferences.getString('shuttleInventory');
    if (saved == null) return null;

    try {
      final inventory = jsonDecode(saved);
      if (inventory is! List || inventory.isEmpty) return null;
      final routes = _decodeRoutes(inventory);
      final usable = routes.every(
        (route) =>
            route.tabs.isNotEmpty &&
            Uri.parse(route.sourceUrl).host == 'docs.google.com',
      );
      return usable ? routes : null;
    } catch (_) {
      return null;
    }
  }

  List<ShuttleRoute> _decodeRoutes(List<dynamic> rows) => rows
      .map(
        (row) => ShuttleRoute.fromJson(Map<String, dynamic>.from(row as Map)),
      )
      .toList();

  ShuttleRoute _withSavedTimetable(ShuttleRoute route) {
    final cached = preferences.getString('schedule:visible-v1:${route.id}');
    if (cached == null) return route;

    try {
      final candidate = ShuttleRoute.fromJson(
        jsonDecode(cached) as Map<String, dynamic>,
      );
      final checked = route.checkedAt;
      if (candidate.id == route.id &&
          candidate.sourceUrl == route.sourceUrl &&
          candidate.tabs.isNotEmpty &&
          (checked == null || candidate.checkedAt?.isAfter(checked) == true)) {
        return ShuttleRoute(
          id: route.id,
          number: route.number,
          name: route.name,
          notice: candidate.notice,
          sourceUrl: route.sourceUrl,
          tabs: candidate.tabs,
          checkedAt: candidate.checkedAt,
        );
      }
    } on FormatException {
      // Keep the inventory or bundled schedule if a route cache is damaged.
    } on TypeError {
      // Invalid local cache schema.
    }
    return route;
  }

  Future<void> _saveInventory() => preferences.setString(
    'shuttleInventory',
    jsonEncode(routes.map((route) => route.toJson()).toList()),
  );

  /// New route links and workbook tabs come from UCT's live pocket guide.
  /// A failed source never replaces a working saved timetable.
  Future<void> refreshShuttleCatalogue() {
    return _catalogueRefresh ??= _refreshShuttleCatalogue().whenComplete(
      () => _catalogueRefresh = null,
    );
  }

  Future<void> _refreshShuttleCatalogue() async {
    if (_disposed) return;

    final items = content.guides['23012'];
    if (items == null || items.isEmpty) return;
    if (!identical(items, _parsedGuideItems)) {
      _publishedRoutes = await _parseShuttleData(publishedRouteItems, items);
      _parsedGuideItems = items;
    }
    final published = _publishedRoutes;
    if (_disposed || published.isEmpty) return;

    final previousError = shuttleError;
    shuttleError = null;
    final results = await Future.wait(
      published.map((source) async {
        if (_disposed) return null;
        final old = routes
            .where(
              (r) =>
                  r.number.replaceAll(' ', '') ==
                  source.number.replaceAll(' ', ''),
            )
            .firstOrNull;
        if (old != null &&
            Uri.parse(old.sourceUrl).path == source.source.path) {
          final sourceUrl = source.source.toString();
          final notice = source.notice.isEmpty ? old.notice : source.notice;
          if (old.number == source.number &&
              old.name == source.name &&
              old.notice == notice &&
              old.sourceUrl == sourceUrl) {
            return old;
          }
          return ShuttleRoute(
            id: old.id,
            number: source.number,
            name: source.name,
            notice: notice,
            sourceUrl: sourceUrl,
            tabs: old.tabs,
            checkedAt: old.checkedAt,
          );
        }
        try {
          final tabs = await _fetchTabs(source.source);
          return ShuttleRoute(
            id: old?.id ?? 'pg${source.guideId}',
            number: source.number,
            name: source.name,
            notice: source.notice.isEmpty
                ? timetableNotice(tabs)
                : source.notice,
            sourceUrl: source.source.toString(),
            tabs: tabs,
            checkedAt: DateTime.now(),
          );
        } catch (_) {
          shuttleError = 'A changed UCT timetable could not be downloaded. Check service updates for the latest source.';
          return old;
        }
      }),
    );
    final next = results.whereType<ShuttleRoute>().map((candidate) {
      final latest = routes
          .where(
            (r) => r.id == candidate.id && r.sourceUrl == candidate.sourceUrl,
          )
          .firstOrNull;
      if (latest?.checkedAt == null ||
          (candidate.checkedAt != null &&
              !latest!.checkedAt!.isAfter(candidate.checkedAt!))) {
        return candidate;
      }
      if (candidate.number == latest!.number &&
          candidate.name == latest.name &&
          candidate.notice == latest.notice) {
        return latest;
      }
      return ShuttleRoute(
        id: candidate.id,
        number: candidate.number,
        name: candidate.name,
        notice: candidate.notice,
        sourceUrl: candidate.sourceUrl,
        tabs: latest.tabs,
        checkedAt: latest.checkedAt,
      );
    }).toList();
    final changed = next.isNotEmpty && !listEquals(next, routes);
    if (_disposed) return;
    if (changed) {
      routes = next;
      await _saveInventory();
    }
    if (!_disposed && (changed || shuttleError != previousError)) {
      notifyListeners();
    }
  }

  /// Refresh public sources with bounded concurrency. Each route commits only
  /// after all of its service-day tables have been validated.
  Future<void> syncShuttles({
    required bool force,
    required Future<void> Function() refreshCatalogue,
  }) {
    return _shuttleSync ??= _syncShuttles(
      force: force,
      refreshCatalogue: refreshCatalogue,
    ).whenComplete(() => _shuttleSync = null);
  }

  Future<void> _syncShuttles({
    required bool force,
    required Future<void> Function() refreshCatalogue,
  }) async {
    if (_disposed) return;

    final started = DateTime.now();
    final attempted = <(String, String)>{};
    final failed = <(String, String)>{};
    final saved = _favoriteIds();
    _shuttleProgress.value = (completed: 0, total: 0);
    shuttleError = null;

    Future<void> checkRoutes() async {
      final pending =
          routes
              .where(
                (route) =>
                    !attempted.contains((route.id, route.sourceUrl)) &&
                    (route.checkedAt == null ||
                        route.checkedAt!.isBefore(started)) &&
                    (force ||
                        route.checkedAt == null ||
                        started.difference(route.checkedAt!) >=
                            const Duration(minutes: 5)),
              )
              .toList()
            ..sort((a, b) {
              // Saved routes get the first available request slots.
              return (saved.contains(b.favoriteId) ? 1 : 0).compareTo(
                saved.contains(a.favoriteId) ? 1 : 0,
              );
            });
      if (pending.isEmpty) return;

      attempted.addAll(pending.map((r) => (r.id, r.sourceUrl)));
      _shuttleProgress.value = (
        completed: shuttleSyncCompleted,
        total: shuttleSyncTotal + pending.length,
      );
      var cursor = 0;
      await Future.wait(
        List.generate(6, (_) async {
          while (!_disposed && cursor < pending.length) {
            final route = pending[cursor++];
            try {
              await refreshRoute(
                route,
                discoverTabs: force || shouldDiscoverShuttleTabs(route),
              );
            } catch (_) {
              failed.add((route.id, route.sourceUrl));
            } finally {
              if (!_disposed) {
                _shuttleProgress.value = (
                  completed: shuttleSyncCompleted + 1,
                  total: shuttleSyncTotal,
                );
              }
            }
          }
        }),
      );
    }

    // Cached sources can refresh immediately; unrelated map/configuration
    // requests must not hold up the first updated timetable.
    await Future.wait([checkRoutes(), refreshCatalogue()]);
    if (_disposed) return;
    // Reconcile new/changed sources discovered by the guide. Already checked
    // sources and newly downloaded catalogue entries aren't fetched twice.
    await checkRoutes();
    if (_disposed) return;

    final failures = failed
        .where((key) => routes.any((r) => (r.id, r.sourceUrl) == key))
        .length;
    if (failures > 0) {
      shuttleError =
          'Couldn’t update $failures ${failures == 1 ? 'route' : 'routes'}. Saved times are still available.';
    }
    notifyListeners();
  }

  String? boardingStop(String routeId) =>
      preferences.getString('shuttleStop:$routeId');

  Future<void> setBoardingStop(String routeId, String stop) async {
    await preferences.setString('shuttleStop:$routeId', stop);
    if (!_disposed) notifyListeners();
  }

  Future<List<Timetable>> _fetchTabs(Uri source) async {
    final tabs = await _parseShuttleData(
      _parsePublishedTabs,
      await _client.workbook(source),
    );
    final tables = await _fetchTimetableTabs(source, tabs, skipDiagrams: true);
    if (!_disposed) {
      await preferences.setString(
        'shuttleTabsDiscovered:$source',
        DateTime.now().toIso8601String(),
      );
    }
    return tables;
  }

  Future<List<Timetable>> _fetchTimetableTabs(
    Uri source,
    List<({String label, String gid})> tabs, {
    bool skipDiagrams = false,
  }) async {
    final pages = await Future.wait(
      tabs.map((tab) async {
        final page = await _client.sheet(source, tab.gid);
        return (label: tab.label, gid: tab.gid, page: page);
      }),
    );
    return _parseShuttleData(_parseTimetableTabs, (
      pages: pages,
      skipDiagrams: skipDiagrams,
    ));
  }

  // Downloads overlap, but Sheets HTML can arrive in bursts. Queue the CPU
  // work so parsers don't compete with scrolling for several cores at once.
  Future<R> _parseShuttleData<M, R>(ComputeCallback<M, R> parse, M data) {
    final result = _shuttleParsing.then((_) => compute(parse, data));
    _shuttleParsing = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<ShuttleRoute> refreshRoute(
    ShuttleRoute route, {
    bool discoverTabs = false,
  }) {
    final current = routes.where((r) => r.id == route.id).firstOrNull ?? route;
    final key = '${current.id}|${current.sourceUrl}|$discoverTabs';
    return _routeRefreshes[key] ??=
        _refreshRoute(current, discoverTabs: discoverTabs).whenComplete(() {
          _routeRefreshes.remove(key);
        });
  }

  Future<ShuttleRoute> _refreshRoute(
    ShuttleRoute route, {
    required bool discoverTabs,
  }) async {
    final source = Uri.parse(route.sourceUrl);
    if (!PublishedTimetableClient.supports(source)) {
      throw const FormatException('Unrecognised timetable source');
    }

    final tabs = discoverTabs
        ? await _fetchTabs(source)
        : await _fetchTimetableTabs(
            source,
            route.tabs.map((tab) => (label: tab.label, gid: tab.gid)).toList(),
          );
    final current = routes.where((r) => r.id == route.id).firstOrNull;
    if (_disposed || current == null || current.sourceUrl != route.sourceUrl) {
      return current ?? route;
    }

    final notice = timetableNotice(tabs);
    final updated = ShuttleRoute(
      id: route.id,
      number: current.number,
      name: current.name,
      notice: notice.isEmpty ? current.notice : notice,
      sourceUrl: route.sourceUrl,
      tabs: tabs,
      checkedAt: DateTime.now(),
    );
    // Catalogue changes own the inventory snapshot. Each refresh writes only
    // its own table cache, which is overlaid on that snapshot at load time.
    final save = preferences.setString(
      'schedule:visible-v1:${route.id}',
      updated.encode(),
    );
    routes = routes.map((r) => identical(r, current) ? updated : r).toList();
    await save;
    if (!_disposed) notifyListeners();
    return updated;
  }

  @override
  void dispose() {
    _disposed = true;
    _client.close();
    _shuttleProgress.dispose();
    super.dispose();
  }
}

List<({String label, String gid})> _parsePublishedTabs(List<int> bytes) =>
    publishedTabs(utf8.decode(bytes));

List<Timetable> _parseTimetableTabs(
  ({
    List<({String label, String gid, List<int> page})> pages,
    bool skipDiagrams,
  })
  workbook,
) {
  final tables = <Timetable>[];
  for (final tab in workbook.pages) {
    try {
      tables.add(
        Timetable.fromPublishedHtml(
          label: tab.label,
          gid: tab.gid,
          source: utf8.decode(tab.page),
        ),
      );
    } on FormatException {
      // A failed service-day tab invalidates the refresh. Diagram tabs are
      // still available through the published source.
      if (!workbook.skipDiagrams ||
          !RegExp(
            r'^(route|map|notice|information)\b',
            caseSensitive: false,
          ).hasMatch(tab.label)) {
        rethrow;
      }
    }
  }
  if (tables.isEmpty) {
    throw const FormatException('No usable published departures');
  }

  return tables;
}
