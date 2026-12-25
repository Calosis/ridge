import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../api/portal/student_portal.dart';
import '../bundled_campus_data.dart';
import '../content_json.dart';
import '../freshness.dart';
import 'uct_content_models.dart';
import 'uct_content_parser.dart';

export '../content_json.dart';
export 'uct_content_models.dart';
export 'uct_content_parser.dart' show publishedIntegrations;

typedef _RefreshRetry = ({int generation, int step, DateTime after});

/// Published configuration and content only. No account records, cookies or
/// delegated product tokens are cached.
///
/// UCT sends it only to people who are signed in: its app has no visit without
/// an account, and even "Guest" there registers with an e-mail address and a
/// password. Everyone else keeps the last copy on this phone, if there is one.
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

  /// How long this can be shown without a word about its age.
  static const goodFor = GoodFor.weeks;

  /// Why the last attempt brought nothing. For a student who asked for it, and
  /// for a page that has nothing to show. Not for a page that has: what is
  /// there is good for [goodFor].
  String? error;

  /// The same, for `RidgeTrouble` and `showRidgeTrouble`.
  Object? trouble;
  bool loading = false;
  bool disposed = false;
  int _request = 0;
  (int, StudentSession)? _session;
  bool _again = false;
  _RefreshRetry? _retry;

  static const _cacheKey = 'uct-content:$studentProfileId';
  static const _retryDelays = [
    Duration(minutes: 2),
    Duration(minutes: 4),
    Duration(minutes: 8),
    Duration(minutes: 15),
  ];

  /// UCT would refuse to send anything new: nobody is signed in. Asking again
  /// or a better connection does not change that.
  bool get needsAccount => switch (portal.session) {
    StudentSession.visitor || StudentSession.ended => true,
    StudentSession.active || StudentSession.unconfirmed => false,
  };

  void _sessionChanged() {
    final session = (portal.generation, portal.session);
    if (disposed || _session == session) return;

    _session = session;
    if (portal.authenticated) {
      // What the phone has may still be new enough. Only a question that
      // failed is worth asking again for a session that is confirmed.
      if (loading) {
        _again = true;
      } else {
        refresh(force: _retry != null);
      }
    } else {
      if (needsAccount) error = trouble = null;
      notifyListeners();
    }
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

  void _apply(UctContentSnapshot snapshot, {bool current = false}) {
    config = snapshot.config;
    features = snapshot.features;
    guides = snapshot.guides;
    maps = snapshot.maps;
    positions = snapshot.positions;
    portal.configureServices(config, current: current);
  }

  Future<void> load() async {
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
      final source = preferences.getString(_cacheKey);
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

  Future<void> refresh({bool force = false}) async {
    if (disposed) return;

    // Asked once more when it is known who is there.
    if (needsAccount) return;

    if (loading) {
      if (force) _again = true;
      return;
    }
    final sessionGeneration = portal.generation;
    if (!force) {
      final now = _now();
      final retry = _retry;
      if (retry != null &&
          retry.generation == sessionGeneration &&
          now.isBefore(retry.after)) {
        return;
      }
      if (updatedAt != null &&
          now.difference(updatedAt!) < const Duration(minutes: 15)) {
        return;
      }
    }

    final requestId = ++_request;
    loading = true;
    error = trouble = null;
    notifyListeners();
    try {
      // All at once only when a page is waiting for it. Ridge has enough else
      // to ask UCT right after a start.
      final data = features.isEmpty
          ? await Future.wait([
              portal.configuration(),
              portal.pocketGuide(),
              portal.mapData(),
            ])
          : [
              await portal.configuration(),
              await portal.pocketGuide(),
              await portal.mapData(),
            ];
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
      _apply(prepared.snapshot, current: true);
      updatedAt = checkedAt;
      await preferences.setString(_cacheKey, prepared.cache);
      _retry = null;
    } catch (reason) {
      if (!disposed &&
          requestId == _request &&
          sessionGeneration == portal.generation) {
        final previous = _retry;
        final step =
            previous != null && previous.generation == sessionGeneration
            ? (previous.step + 1).clamp(0, _retryDelays.length - 1)
            : 0;
        _retry = (
          generation: sessionGeneration,
          step: step,
          after: _now().add(_retryDelays[step]),
        );
        trouble = reason;
        error = troubleWords(reason);
      }
    } finally {
      if (!disposed && requestId == _request) {
        loading = false;
        notifyListeners();
        final again = _again;
        _again = false;
        if (again) refresh(force: _retry != null);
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
