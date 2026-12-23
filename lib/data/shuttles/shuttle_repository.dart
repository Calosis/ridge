import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../api/shuttles/published_timetable_client.dart';
import '../bundled_campus_data.dart';
import '../campus/uct_content.dart';
import '../freshness.dart';
import '../live/live_data.dart';
import '../portal/student_models.dart' show uctTime;
import 'published_shuttles.dart';
import 'shuttle_advice.dart';
import 'shuttle_editions.dart';
import 'shuttle_pdfs.dart';
import 'shuttle_timetable.dart';

/// Owns the timetable inventory, persisted route data and refresh progress.
class ShuttleRepository extends ChangeNotifier {
  ShuttleRepository({
    required this.preferences,
    required this.content,
    required this._favoriteIds,
    http.Client? client,
    LiveFeed<JammieAdvice> Function()? page,
    this._now = DateTime.now,
  }) : _client = PublishedTimetableClient(client: client),
       _openPage = page,
       _pdfs = ShuttlePdfs(preferences: preferences, client: client, now: _now);

  final SharedPreferences preferences;
  final UctContent content;
  final Set<String> Function() _favoriteIds;
  final PublishedTimetableClient _client;
  final ShuttlePdfs _pdfs;
  final DateTime Function() _now;

  /// UCT's page about the Jammie, which lists the PDFs.
  final LiveFeed<JammieAdvice> Function()? _openPage;
  LiveFeed<JammieAdvice>? _page;

  /// As in UCT's sheets.
  List<ShuttleRoute> _sheets = [];
  List<ShuttleRoute>? _all;

  /// Every route, with the timetables that UCT has for a vacation or another
  /// special time of the year. See [ShuttleEditions.on].
  List<ShuttleRoute> get routes {
    if (_all case final all?) return all;

    final all = _all = _pdfs.addTo(_sheets, idOf: _knownId);
    _remember(all);
    return all;
  }

  set routes(List<ShuttleRoute> value) {
    _sheets = value;
    _all = null;
    _remember(value);
  }

  /// The id of each route number, for as long as Ridge is on this phone.
  ///
  /// Saved routes, pins, widgets and the last stop on a route go by the id. UCT
  /// can publish a route as a sheet, then as one PDF after the other, and then
  /// as a sheet again, and a student who is signed out only gets the PDFs. The
  /// first id a number had is the one it keeps.
  final _ids = <String, String>{};
  static const _idsKey = 'shuttleRouteIds';

  static String _idKey(Set<String> numbers) =>
      (numbers.toList()..sort()).join('-');

  /// The id of the route with these [numbers], or with one of them: UCT has had
  /// a sheet for 10 and 17 together, and a PDF for 10 alone.
  String? _knownId(Set<String> numbers) {
    final id =
        _ids[_idKey(numbers)] ??
        _ids.entries
            .where((entry) => entry.key.split('-').any(numbers.contains))
            .firstOrNull
            ?.value;
    // A sheet that has it already is another route by now.
    return _sheets.any((route) => route.id == id) ? null : id;
  }

  void _remember(List<ShuttleRoute> routes) {
    final before = _ids.length;
    for (final route in routes) {
      final numbers = jammieNumbers(route.number.replaceAll(' ', ''));
      if (numbers.isNotEmpty) _ids.putIfAbsent(_idKey(numbers), () => route.id);
    }
    if (_ids.length == before || _disposed) return;
    unawaited(preferences.setString(_idsKey, jsonEncode(_ids)));
  }

  void _loadIds() {
    try {
      final saved = jsonDecode(preferences.getString(_idsKey) ?? '{}');
      _ids.addAll((saved as Map).cast<String, String>());
    } catch (_) {
      // Damaged. The saved sheets still have theirs.
    }
  }

  /// The PDFs on UCT's page, as last read.
  List<JammieSheet> get sheets => _pdfs.sheets;

  bool _disposed = false;
  Future<void>? _catalogueRefresh;
  Future<void>? _shuttleSync;
  Future<void> _shuttleParsing = Future.value();
  Future<void> _pdfRounds = Future.value();
  List<JammieSheet>? _listed;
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

  /// How long published times can be shown without a word about their age.
  static const goodFor = GoodFor.today;

  /// What a page has to say about the times it shows, in plain words. Null
  /// while they are good, whatever became of the last attempt.
  String? shuttleError;

  /// Why the last attempt did not bring everything, for a student who asked.
  Object? shuttleTrouble;

  /// Says something only when one of [sheets] is too old to pass over. Those
  /// that are for other dates mislead nobody, and a PDF is for the dates on it.
  void _judge(Iterable<ShuttleRoute> sheets) {
    final now = _now();
    final today = shuttleDay(uctTime(now));
    final old = [
      for (final route in sheets)
        if (route.checkedAt case final at?
            when isOld(at, now, goodFor) && route.covers(today))
          at,
    ]..sort();
    shuttleError = old.isEmpty
        ? null
        : 'Some times were last updated '
              '${readWhen(uctTime(old.first), uctTime(now))}. '
              'They may have changed since.';
  }

  Future<void> load() async {
    _loadIds();
    _pdfs.load();
    _page = _openPage?.call()?..addListener(_pageChanged);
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
    jsonEncode(_sheets.map((route) => route.toJson()).toList()),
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
    final unread = <ShuttleRoute>[];
    final results = await Future.wait(
      published.map((source) async {
        if (_disposed) return null;
        final old = _sheets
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
            id:
                old?.id ??
                _knownId(jammieNumbers(source.number.replaceAll(' ', ''))) ??
                'pg${source.guideId}',
            number: source.number,
            name: source.name,
            notice: source.notice.isEmpty
                ? timetableNotice(tabs)
                : source.notice,
            sourceUrl: source.source.toString(),
            tabs: tabs,
            checkedAt: DateTime.now(),
          );
        } catch (reason) {
          shuttleTrouble = reason;
          if (old != null) unread.add(old);
          return old;
        }
      }),
    );
    final next = results.whereType<ShuttleRoute>().map((candidate) {
      final latest = _sheets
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
    final changed = next.isNotEmpty && !listEquals(next, _sheets);
    if (_disposed) return;
    if (changed) {
      routes = next;
      await _saveInventory();
    }
    if (unread.isNotEmpty) _judge(unread);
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
    shuttleTrouble = null;

    Future<void> checkRoutes() async {
      final pending =
          _sheets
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
              await _refreshSheet(
                route,
                discoverTabs: force || shouldDiscoverShuttleTabs(route),
              );
            } catch (reason) {
              shuttleTrouble = reason;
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
    await Future.wait([
      checkRoutes(),
      refreshCatalogue(),
      _syncPdfs(asked: force),
    ]);
    if (_disposed) return;
    // Reconcile new/changed sources discovered by the guide. Already checked
    // sources and newly downloaded catalogue entries aren't fetched twice.
    await checkRoutes();
    if (_disposed) return;

    _judge(_sheets.where((r) => failed.contains((r.id, r.sourceUrl))));
    notifyListeners();
  }

  /// Looks for PDFs when UCT's sheets leave out one of the coming days, which
  /// is before and in a vacation. In the term nothing is asked for here.
  Future<void> _syncPdfs({required bool asked}) async {
    final page = _page;
    if (page == null || _disposed) return;

    final today = shuttleDay(uctTime(_now()));
    final covered =
        _sheets.isNotEmpty &&
        _sheets.every(
          (route) => [
            for (var ahead = 0; ahead <= 7; ahead++)
              today.add(Duration(days: ahead)),
          ].every(route.covers),
        );
    if (!covered) await (asked ? page.refresh() : page.open());
    await _readPdfs(asked: asked);
  }

  /// The list on UCT's page, from the copy on this phone or from UCT.
  void _pageChanged() {
    final sheets = _page?.value.valueOrNull?.sheets;
    if (_disposed || sheets == null || identical(sheets, _listed)) return;

    _listed = sheets;
    _pdfs.list(sheets);
    _all = null;
    notifyListeners();
    unawaited(_readPdfs(asked: false));
  }

  /// One round at a time. With nothing new to read a round ends at once.
  Future<void> _readPdfs({required bool asked}) =>
      _pdfRounds = _pdfRounds.then((_) async {
        if (_disposed) return;
        final trouble = await _pdfs.refresh(
          _sheets,
          asked: asked,
          onChange: () {
            if (_disposed) return;
            _all = null;
            notifyListeners();
          },
        );
        if (trouble != null) shuttleTrouble = trouble;
      });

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

  /// The timetables of one route, because the student has it open: its sheet,
  /// and the PDFs when the sheet is for other dates.
  Future<ShuttleRoute> refreshRoute(
    ShuttleRoute route, {
    bool discoverTabs = false,
    bool asked = false,
  }) {
    final today = shuttleDay(uctTime(_now()));
    ShuttleRoute? current() =>
        routes.where((r) => r.id == route.id).firstOrNull;
    final sheet = _sheets.where((r) => r.id == route.id).firstOrNull;
    if (sheet != null &&
        sheet.covers(today) &&
        current()?.on(today).isPdf != true) {
      return _refreshSheet(sheet, discoverTabs: discoverTabs);
    }
    return Future(() async {
      final reading = _syncPdfs(asked: asked);
      try {
        if (sheet != null) {
          await _refreshSheet(sheet, discoverTabs: discoverTabs);
        }
      } finally {
        await reading;
      }
      return current() ?? route;
    });
  }

  Future<ShuttleRoute> _refreshSheet(
    ShuttleRoute route, {
    bool discoverTabs = false,
  }) {
    final current = _sheets.where((r) => r.id == route.id).firstOrNull ?? route;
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
    final current = _sheets.where((r) => r.id == route.id).firstOrNull;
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
    routes = _sheets.map((r) => identical(r, current) ? updated : r).toList();
    await save;
    if (!_disposed) notifyListeners();
    return updated;
  }

  @override
  void dispose() {
    _disposed = true;
    _page?.removeListener(_pageChanged);
    _client.close();
    _pdfs.close();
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
