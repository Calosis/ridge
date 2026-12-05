import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../api/portal/student_portal.dart';
import '../bundled_campus_data.dart';
import '../content_json.dart';
import 'uct_content_models.dart';
import 'uct_content_parser.dart';

export '../content_json.dart';
export 'uct_content_models.dart';
export 'uct_content_parser.dart' show publishedIntegrations;

typedef _RefreshKey = ({String profile, int generation});
typedef _RefreshRetry = ({_RefreshKey key, int step, DateTime after});

/// Published configuration and content only. No account records, cookies or
/// delegated product tokens are cached. Each profile has its own content cache.
class UctContent extends ChangeNotifier {
  UctContent(
    this.portal,
    this.preferences, {
    AssetBundle? assets,
    this._now = DateTime.now,
  }) : _assets = assets ?? rootBundle {
    portal.addListener(_sessionChanged);
  }

  final StudentPortal portal;
  final SharedPreferences preferences;
  final AssetBundle _assets;
  final DateTime Function() _now;
  List<UctFeature> features = [];
  Map<String, List<GuideItem>> guides = {};
  List<UctMap> maps = [];
  Map<String, CampusPosition> positions = {};
  Map<String, dynamic> config = {};
  DateTime? updatedAt;
  String? error;
  bool loading = false;
  bool disposed = false;
  String profile = '13307';
  int _request = 0;
  int _sessionGeneration = -1;
  String? _queuedProfile;
  _RefreshRetry? _retry;

  static const _retryDelays = [
    Duration(minutes: 2),
    Duration(minutes: 4),
    Duration(minutes: 8),
    Duration(minutes: 15),
  ];

  void _sessionChanged() {
    if (disposed || _sessionGeneration == portal.generation) return;

    _sessionGeneration = portal.generation;
    final selected = portal.authenticated
        ? '13307'
        : preferences.getString('publicProfile') ?? '349';
    preferences.setString('contentProfile', selected);
    refresh(force: true, profileId: selected);
  }

  List<String> get hidden =>
      (preferences.getStringList('hiddenServices') ?? []);

  List<String> get order => (preferences.getStringList('serviceOrder') ?? []);

  bool get gridView => preferences.getBool('serviceGrid') ?? false;

  Future<void> setGridView(bool value) async {
    await preferences.setBool('serviceGrid', value);
    notifyListeners();
  }

  List<UctFeature> get orderedFeatures {
    final savedOrder = order;
    final priority = {for (final (index, id) in savedOrder.indexed) id: index};
    final publishedOrder = {
      for (final (index, feature) in features.indexed) feature.id: index,
    };
    int rank(UctFeature feature) =>
        priority[feature.id] ?? savedOrder.length + publishedOrder[feature.id]!;

    final services = features.where((feature) {
      return feature.kind != 'CONTAINER';
    }).toList();
    services.sort((first, second) => rank(first).compareTo(rank(second)));
    return services;
  }

  List<UctFeature> get visibleFeatures {
    final hiddenIds = hidden.toSet();
    return orderedFeatures
        .where((feature) => !hiddenIds.contains(feature.id))
        .toList();
  }

  UctFeature? feature(String id) =>
      features.where((f) => f.id == id).firstOrNull;

  GuideItem? item(String id) => guides.values
      .expand((g) => g)
      .expand((g) => g.descendants)
      .where((g) => g.id == id)
      .firstOrNull;

  String? component(String toolbar) {
    final bar = records(config['aekToolbars'])
        .where((b) => b['code'] == toolbar)
        .firstOrNull;
    final screen = records(bar?['items']).firstOrNull?['webUIMDCode'];
    return records(config['webUIComponents'])
            .where((c) => c['menuRefCode'] == screen)
            .firstOrNull?['path']
        as String?;
  }

  void _apply(UctContentSnapshot snapshot) {
    config = snapshot.config;
    features = snapshot.features;
    guides = snapshot.guides;
    maps = snapshot.maps;
    positions = snapshot.positions;
    portal.configureServices(config);
  }

  Future<void> load() async {
    profile = preferences.getString('contentProfile') ?? profile;
    final cached = await _readCachedContent();
    if (cached != null) {
      _apply(cached.snapshot);
      updatedAt = cached.updatedAt;
      return;
    }

    final files = await Future.wait([
      loadCampusSnapshot(_assets, 'assets/data/services.json'),
      loadCampusSnapshot(_assets, 'assets/data/pocket_guide.json'),
      loadCampusSnapshot(_assets, 'assets/data/campus_maps.json'),
    ]);
    final available = files.whereType<String>().toList();
    if (available.length != files.length) return;

    _apply(
      await compute(parseBundledUctContent, (
        files: available,
        platform: defaultTargetPlatform,
      )),
    );
  }

  Future<CachedUctContent?> _readCachedContent() async {
    try {
      final source = preferences.getString('uct-content:$profile');
      if (source == null) return null;

      final cached = await compute(parseCachedUctContent, (
        source: source,
        platform: defaultTargetPlatform,
      ));
      if (cached != null &&
          !cached.snapshot.config.containsKey('productContent')) {
        // Older caches need product metadata from the bundled catalogue.
        final services = await loadCampusSnapshot(
          _assets,
          'assets/data/services.json',
        );
        if (services != null) {
          cached.snapshot.config['productContent'] = object(
            jsonDecode(services),
          )['productContent'];
        }
      }
      return cached;
    } catch (_) {
      // Fall back to the complete bundled snapshot if the cache is unreadable.
      return null;
    }
  }

  Future<void> refresh({bool force = false, String? profileId}) async {
    if (disposed) return;

    final requested =
        profileId ??
        preferences.getString('contentProfile') ??
        (portal.authenticated
            ? '13307'
            : preferences.getString('publicProfile') ?? '349');
    if (loading) {
      if (force || profileId != null) _queuedProfile = requested;
      return;
    }
    final key = (profile: requested, generation: portal.generation);
    if (!force) {
      final now = _now();
      final retry = _retry;
      if (retry != null && retry.key == key && now.isBefore(retry.after)) {
        return;
      }
      if (requested == profile &&
          updatedAt != null &&
          now.difference(updatedAt!) < const Duration(minutes: 15)) {
        return;
      }
    }

    final requestId = ++_request;
    final sessionGeneration = key.generation;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final data = await Future.wait([
        portal.configuration(profile: requested),
        portal.pocketGuide(profile: requested),
        portal.mapData(profile: requested),
      ]);
      if (disposed ||
          requestId != _request ||
          sessionGeneration != portal.generation) {
        return;
      }
      final checkedAt = _now();
      final prepared = await compute(prepareUctContentRefresh, (
        startup: data[0],
        guide: data[1],
        geography: data[2],
        platform: defaultTargetPlatform,
        checkedAt: checkedAt,
      ));
      if (disposed ||
          requestId != _request ||
          sessionGeneration != portal.generation) {
        return;
      }
      _apply(prepared.snapshot);
      profile = requested;
      updatedAt = checkedAt;
      await preferences.setString('contentProfile', profile);
      await preferences.setString('uct-content:$profile', prepared.cache);
      _retry = null;
    } catch (_) {
      if (!disposed &&
          requestId == _request &&
          sessionGeneration == portal.generation) {
        final previous = _retry;
        final step = previous != null && previous.key == key
            ? (previous.step + 1).clamp(0, _retryDelays.length - 1)
            : 0;
        _retry = (key: key, step: step, after: _now().add(_retryDelays[step]));
        error = features.isEmpty
            ? 'UCT content is unavailable. Try refreshing when connected.'
            : 'UCT content didn’t refresh. The last published copy is still available.';
      }
    } finally {
      if (!disposed && requestId == _request) {
        loading = false;
        notifyListeners();
        final pending = _queuedProfile;
        _queuedProfile = null;
        if (pending != null) refresh(force: true, profileId: pending);
      }
    }
  }

  Future<void> setHidden(String id, bool hide) async {
    if (hide && feature(id)?.canHide == false) return;

    final values = hidden.toSet();
    if (hide) {
      values.add(id);
    } else {
      values.remove(id);
    }

    await preferences.setStringList('hiddenServices', values.toList());
    notifyListeners();
  }

  Future<void> reorder(List<String> ids) async {
    await preferences.setStringList('serviceOrder', ids);
    notifyListeners();
  }

  @override
  void dispose() {
    disposed = true;
    portal.removeListener(_sessionChanged);
    _request++;
    super.dispose();
  }
}
