import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../data/amathuba/amathuba_activity.dart';
import '../../data/amathuba/amathuba_exception.dart';
import '../../data/amathuba/amathuba_read_cache.dart';
import 'auth_request.dart';

export '../../data/amathuba/amathuba_activity.dart';
export '../../data/amathuba/amathuba_exception.dart';
export 'auth_request.dart';

class AmathubaClient {
  AmathubaClient({
    http.Client? httpClient,
    FlutterSecureStorage? storage,
    this._profileImageCache,
  }) : _http = httpClient ?? http.Client(),
       _storage = storage ?? const FlutterSecureStorage();

  static final instance = AmathubaClient();
  static const _activityFields = '''
    id dueDate completed
    source { name url organization { id name } }
  ''';
  static const query =
      '''query Activities(\$start: String!, \$end: String!) {
    activities(start: \$start, end: \$end) { $_activityFields }
  }''';

  static const _storageKey = 'amathuba.mobile.oauth.v1';

  static final _diskImageCache = CacheManager(
    Config(
      'amathubaProfilePhotos',
      stalePeriod: const Duration(hours: 2),
      maxNrOfCacheObjects: 64,
    ),
  );

  final http.Client _http;
  final FlutterSecureStorage _storage;
  final BaseCacheManager? _profileImageCache;

  final _readCache = AmathubaReadCache();
  late final _profileImageScope = AmathubaAuthRequest.randomValue();
  Future<Map<String, String>>? _versionRequest;

  int _sessionRevision = 0;
  String? _accessToken;
  String? _refreshToken;
  DateTime? _tokenExpiresAt;
  Future<void>? _tokenRefresh;

  bool get connected => _accessToken != null;

  int get sessionRevision => _sessionRevision;

  bool get _needsTokenRefresh {
    final expiresAt = _tokenExpiresAt;
    return expiresAt == null || DateTime.now().isAfter(expiresAt);
  }

  Future<void> restore() async {
    if (connected) return;
    final session = _sessionRevision;
    final value = await _storage.read(key: _storageKey);
    if (value == null || connected || session != _sessionRevision) return;

    try {
      final json = jsonDecode(value) as Map<String, dynamic>;
      _accessToken = json['access'] as String?;
      _refreshToken = json['refresh'] as String?;
      _tokenExpiresAt = DateTime.tryParse(json['expires'] as String? ?? '');
    } catch (_) {
      await disconnect();
    }
  }

  Future<void> _save() => _storage.write(
    key: _storageKey,
    value: jsonEncode({
      'access': _accessToken,
      'refresh': _refreshToken,
      'expires': _tokenExpiresAt?.toIso8601String(),
    }),
  );

  Future<void> signIn(AmathubaAuthRequest request, Uri callback) async {
    final code = request.codeFrom(callback);
    _sessionRevision++;
    _versionRequest = null;
    _tokenRefresh = null;
    _readCache.clear();
    await _token({
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': AmathubaAuthRequest.redirect,
      'code_verifier': request.verifier,
    });
  }

  Future<void> _token(Map<String, String> fields) async {
    final session = _sessionRevision;
    final response = await _http
        .post(
          Uri.https('auth.brightspace.com', '/core/connect/token'),
          body: {'client_id': AmathubaAuthRequest.clientId, ...fields},
        )
        .timeout(const Duration(seconds: 30));
    if (session != _sessionRevision) {
      throw const AmathubaException(
        'Your Amathuba account changed. Please reconnect.',
        signInRequired: true,
      );
    }
    if (response.statusCode != 200) {
      if (response.statusCode == 400 || response.statusCode == 401) {
        await disconnect();
      }
      throw AmathubaException(
        'Amathuba could not renew the connection (${response.statusCode}). Please sign in again.',
        signInRequired: !connected,
      );
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final access = json['access_token'] as String?;
    final seconds = json['expires_in'] as num?;
    if (access == null || seconds == null) {
      throw const AmathubaException(
        'Amathuba returned an incomplete sign-in response.',
      );
    }

    _accessToken = access;
    _refreshToken = json['refresh_token'] as String? ?? _refreshToken;
    _tokenExpiresAt = DateTime.now().add(
      Duration(seconds: seconds.toInt() - 60),
    );
    await _save();
  }

  Future<void> _renew() async {
    if (_refreshToken == null) {
      await disconnect();
      throw const AmathubaException(
        'Please reconnect Amathuba.',
        signInRequired: true,
      );
    }

    final pending = _tokenRefresh ??= _token({
      'grant_type': 'refresh_token',
      'refresh_token': _refreshToken!,
    });
    try {
      await pending;
    } finally {
      if (identical(_tokenRefresh, pending)) _tokenRefresh = null;
    }
  }

  Future<void> disconnect() async {
    _sessionRevision++;
    _versionRequest = null;
    _tokenRefresh = null;
    _readCache.clear();
    _accessToken = null;
    _refreshToken = null;
    _tokenExpiresAt = null;
    await _storage.delete(key: _storageKey);
  }

  Future<List<AmathubaActivity>> activitySnapshot(DateTime now) async {
    final date = now.toUtc();
    String boundary(int days) =>
        date.add(Duration(days: days)).toIso8601String();
    // Keep Pulse's week-sized windows while sharing one HTTP round trip.
    final data = await graphql(
      '''query ActivitiesSnapshot(\$start: String!, \$middle: String!, \$now: String!, \$end: String!) {
        previous: activities(start: \$start, end: \$middle) { $_activityFields }
        recent: activities(start: \$middle, end: \$now) { $_activityFields }
        upcoming: activities(start: \$now, end: \$end) { $_activityFields }
      }''',
      {
        'start': boundary(-14),
        'middle': boundary(-7),
        'now': boundary(0),
        'end': boundary(7),
      },
      operationName: 'ActivitiesSnapshot',
    );
    return _mergeActivities(
      [
        'previous',
        'recent',
        'upcoming',
      ].map((key) => _parseActivities(data[key])),
    );
  }

  /// Reuse successful reads on navigation. A refresh bypasses the cache,
  /// but shares any network request already fetching the same resource.
  Future<T> learningRead<T extends Object>(
    (String, String?) key, {
    required bool preferCached,
    required Future<T> Function() fetch,
    Duration maxAge = const Duration(minutes: 5),
  }) async {
    final session = _sessionRevision;
    _checkSession(session);
    return _readCache.read(
      key,
      preferCached: preferCached,
      fetch: fetch,
      maxAge: maxAge,
      checkSession: () => _checkSession(session),
    );
  }

  Future<List<AmathubaActivity>> activities({
    DateTime? now,
    Future<List<AmathubaActivity>>? snapshot,
  }) {
    final date = (now ?? DateTime.now()).toUtc();
    return _activityRange(
      snapshot == null
          ? date.subtract(const Duration(days: 14))
          : date.add(const Duration(days: 7)),
      date.add(const Duration(days: 28)),
      snapshot: snapshot,
    );
  }

  Future<List<AmathubaActivity>> _activityRange(
    DateTime start,
    DateTime end, {
    Future<List<AmathubaActivity>>? snapshot,
  }) async {
    if (!connected) {
      throw const AmathubaException(
        'Connect Amathuba to see upcoming work.',
        signInRequired: true,
      );
    }

    final session = _sessionRevision;
    if (_needsTokenRefresh) {
      await _renew();
    }

    _checkSession(session);
    // Pulse reads week-sized ranges. Keep the expanded list on the same
    // boundaries as the snapshot so it can reuse those results.
    const week = Duration(days: 7);
    final pages = await Future.wait([
      ?snapshot,
      for (var from = start; from.isBefore(end); from = from.add(week))
        _window(from, from.add(week)),
    ]);
    _checkSession(session);
    return _mergeActivities(pages);
  }

  List<AmathubaActivity> _mergeActivities(
    Iterable<List<AmathubaActivity>> pages,
  ) {
    final unique = <String, AmathubaActivity>{};
    for (final page in pages) {
      for (final item in page) {
        unique[item.id] = item;
      }
    }
    return unique.values.toList()..sort(
      (a, b) =>
          (a.due ?? DateTime.utc(9999)).compareTo(b.due ?? DateTime.utc(9999)),
    );
  }

  Future<List<AmathubaActivity>> _window(DateTime start, DateTime end) async {
    final data = await graphql(query, {
      'start': start.toIso8601String(),
      'end': end.toIso8601String(),
    }, operationName: 'Activities');
    return _parseActivities(data['activities']);
  }

  List<AmathubaActivity> _parseActivities(Object? rows) {
    if (rows is! List) {
      throw const AmathubaException(
        'Amathuba returned an incomplete activities response.',
      );
    }

    return rows
        .map(
          (row) =>
              AmathubaActivity.fromJson(Map<String, dynamic>.from(row as Map)),
        )
        .toList();
  }

  /// Shared authenticated read transport for the native Pulse query surfaces.
  Future<Map<String, dynamic>> graphql(
    String query,
    Map<String, dynamic> variables, {
    required String operationName,
  }) async {
    if (!connected) {
      throw const AmathubaException(
        'Connect Amathuba first.',
        signInRequired: true,
      );
    }

    final session = _sessionRevision;
    if (_needsTokenRefresh) {
      await _renew();
    }

    _checkSession(session);
    final access = _accessToken;
    Future<http.Response> fetch() => _http
        .post(
          Uri.https('usergraph.api.brightspace.com', '/graphql'),
          headers: {
            'Authorization': 'Bearer $_accessToken',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'operationName': operationName,
            'query': query,
            'variables': variables,
          }),
        )
        .timeout(const Duration(seconds: 30));
    var response = await fetch();
    _checkSession(session);
    if (response.statusCode == 401) {
      if (access == _accessToken) await _renew();
      _checkSession(session);
      response = await fetch();
      _checkSession(session);
    }
    if (response.statusCode == 401) {
      await disconnect();
      throw const AmathubaException(
        'Your Amathuba connection expired. Please sign in again.',
        signInRequired: true,
      );
    }
    if (response.statusCode != 200) {
      throw AmathubaException(
        'Amathuba could not load this information (${response.statusCode}). Try again.',
      );
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    if ((json['errors'] as List?)?.isNotEmpty == true || json['data'] is! Map) {
      throw const AmathubaException(
        'Amathuba could not return this information. Try again.',
      );
    }

    return Map<String, dynamic>.from(json['data'] as Map);
  }

  /// Tenant REST API. Paths are constructed locally; credentials never follow
  /// redirects or URLs supplied by course content or API responses.
  Future<http.Response> _lmsRequest(
    String method,
    String path, {
    Object? body,
    int maxBytes = 50 * 1024 * 1024,
  }) async {
    if (!path.startsWith('/d2l/api/') ||
        path.contains('..') ||
        path.contains('#') ||
        path.contains('://')) {
      throw const AmathubaException('Invalid Amathuba API destination.');
    }
    if (!connected) {
      throw const AmathubaException(
        'Connect Amathuba first.',
        signInRequired: true,
      );
    }

    final session = _sessionRevision;
    if (_needsTokenRefresh) {
      await _renew();
    }

    final access = _accessToken;
    Future<http.Response> send() async {
      _checkSession(session);
      final request =
          http.Request(method, Uri.parse('https://amathuba.uct.ac.za$path'))
            ..followRedirects = false
            ..headers['Authorization'] = 'Bearer $_accessToken';
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      final response = await _http
          .send(request)
          .timeout(const Duration(seconds: 30));
      if ((response.contentLength ?? 0) > maxBytes) {
        await response.stream.listen((_) {}).cancel();
        throw const AmathubaException(
          'This file is too large to download in the app. Open Amathuba to download it.',
        );
      }

      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 30),
      )) {
        if (bytes.length + chunk.length > maxBytes) {
          throw const AmathubaException(
            'This file is too large to download in the app. Open Amathuba to download it.',
          );
        }
        bytes.add(chunk);
      }
      _checkSession(session);
      return http.Response.bytes(
        bytes.takeBytes(),
        response.statusCode,
        headers: response.headers,
      );
    }

    var response = await send();
    if (response.statusCode == 401) {
      if (access == _accessToken) await _renew();
      response = await send();
    }
    _checkSession(session);
    if (response.statusCode == 401) {
      await disconnect();
      throw const AmathubaException(
        'Your Amathuba connection expired. Please reconnect.',
        signInRequired: true,
        statusCode: 401,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AmathubaException(switch (response.statusCode) {
        403 =>
          response.body.toLowerCase().contains('insufficient scope')
              ? 'This Pulse connection does not have the permission needed for this action. Open Amathuba to continue.'
              : 'Amathuba hasn’t permitted this action for this connection or course. You can continue on the Amathuba website.',
        404 => 'This item or feature is unavailable in this course. Try refreshing or opening Amathuba.',
        409 => 'The group has changed or is full. Refresh the groups before trying again.',
        429 => 'Amathuba is busy. Wait a moment, then retry.',
        >= 300 && < 400 => 'Amathuba requires a web session for this action. Open Amathuba to continue.',
        _ =>
          'Amathuba could not complete the request (${response.statusCode}). Please retry.',
      }, statusCode: response.statusCode);
    }

    return response;
  }

  void _checkSession(int session) {
    if (session != _sessionRevision || !connected) {
      throw const AmathubaException(
        'Your Amathuba account changed. Reopen this screen.',
        signInRequired: true,
      );
    }
  }

  Future<dynamic> lms(
    String method,
    String path, {
    Object? body,
    int? expectedSession,
  }) async {
    if (expectedSession != null && expectedSession != _sessionRevision) {
      throw const AmathubaException(
        'Your Amathuba account changed. Reopen this screen.',
        signInRequired: true,
      );
    }

    final response = await _lmsRequest(method, path, body: body);
    if (response.body.trim().isEmpty) return null;

    try {
      return jsonDecode(response.body);
    } on FormatException {
      throw const AmathubaException(
        'Amathuba returned an unreadable response. Open Amathuba or retry.',
      );
    }
  }

  Future<Map<String, String>> _loadVersions() async {
    const path = '/d2l/api/versions/';
    final session = _sessionRevision;
    final request = http.Request('GET', Uri.https('amathuba.uct.ac.za', path))
      ..followRedirects = false;
    final response = await _http
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 30));
    final rows = switch (response.statusCode) {
      200 => jsonDecode(response.body),
      401 || 403 => await lms('GET', path, expectedSession: session),
      _ => null,
    };
    if (rows is! List) {
      throw const AmathubaException('Amathuba API versions could not load.');
    }

    final result = <String, String>{};
    for (final row in rows.whereType<Map>()) {
      final code = row['ProductCode'];
      if (code != 'le' && code != 'lp') continue;
      final maximum = code == 'le' ? 95 : 64;
      final minimum = code == 'le' ? 82 : 49;
      final supported = row['SupportedVersions'];
      if (supported is! List) continue;
      final minors =
          supported
              .whereType<String>()
              .map((v) => RegExp(r'^1\.(\d+)$').firstMatch(v))
              .whereType<RegExpMatch>()
              .map((m) => int.parse(m.group(1)!))
              .where((v) => v >= minimum && v <= maximum)
              .toList()
            ..sort();
      if (minors.isNotEmpty) result[code as String] = '1.${minors.last}';
    }
    return result;
  }

  Future<Map<String, String>> _supportedVersions() async {
    final pending = _versionRequest ??= _loadVersions();
    try {
      return await pending;
    } catch (_) {
      if (identical(_versionRequest, pending)) _versionRequest = null;
      rethrow;
    }
  }

  Future<void> prefetchVersions() async {
    if (!connected) return;

    try {
      await _supportedVersions();
    } on Exception {
      // Course tools surface discovery errors and can retry.
    }
  }

  Future<String> lmsPath(
    String product,
    String suffix, {
    int? minimumMinor,
  }) async {
    final session = _sessionRevision;
    _checkSession(session);
    final versions = await _supportedVersions();
    _checkSession(session);
    final version = versions[product];
    if (version == null ||
        (minimumMinor != null &&
            int.parse(version.split('.').last) < minimumMinor)) {
      throw const AmathubaException(
        'This Amathuba server does not support this feature in the app yet. Open Amathuba to continue.',
      );
    }

    return '/d2l/api/$product/$version/$suffix';
  }

  Future<({Uint8List bytes, String contentType})> downloadLearningFile(
    String path,
  ) async {
    final response = await _lmsRequest('GET', path);
    final type = response.headers['content-type'] ?? 'application/octet-stream';
    if (type.toLowerCase().contains('text/html')) {
      throw const AmathubaException(
        'Amathuba returned a web page instead of a file. Open Amathuba to download it.',
      );
    }

    return (bytes: response.bodyBytes, contentType: type);
  }

  Future<Uint8List?> profilePhoto(String userId) async {
    if (!RegExp(r'^[1-9][0-9]*$').hasMatch(userId)) return null;

    final session = _sessionRevision;
    final result = await learningRead<({Uint8List? bytes})>(
      ('profile-photo', userId),
      preferCached: true,
      fetch: () async {
        final cacheKey = '$_profileImageScope.$session.$userId';
        try {
          final cached = await (_profileImageCache ?? _diskImageCache)
              .getFileFromCache(cacheKey);
          if (cached != null && cached.validTill.isAfter(DateTime.now())) {
            return (bytes: await cached.file.readAsBytes());
          }
        } on Exception {
          // A temporary cache failure should not block the photo request.
        }
        _checkSession(session);
        final path = await lmsPath('lp', 'profile/user/$userId/image?size=128');
        _checkSession(session);
        final http.Response response;
        try {
          response = await _lmsRequest('GET', path, maxBytes: 1024 * 1024);
        } on AmathubaException catch (error) {
          if (error.statusCode == 403 || error.statusCode == 404) {
            return (bytes: null);
          }
          rethrow;
        }
        final type = response.headers['content-type']
            ?.split(';')
            .first
            .trim()
            .toLowerCase();
        final bytes = response.bodyBytes;
        if (type?.startsWith('image/') != true || bytes.isEmpty) {
          return (bytes: null);
        }
        try {
          await (_profileImageCache ?? _diskImageCache).putFile(
            cacheKey,
            bytes,
            maxAge: const Duration(hours: 1),
          );
        } on Exception {
          // The fetched image is still usable in memory.
        }
        return (bytes: bytes);
      },
    );
    return result.bytes;
  }
}
