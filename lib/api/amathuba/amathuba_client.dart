import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../data/amathuba/amathuba_activity.dart';
import '../../data/amathuba/amathuba_exception.dart';
import '../../data/amathuba/amathuba_read_cache.dart';
import '../../data/amathuba/course_address.dart';
import '../transport/public_file_reader.dart';
import '../transport/reading.dart';
import '../transport/request_log.dart';
import 'amathuba_web_files.dart';
import 'auth_request.dart';
import 'course_files.dart';
import 'page_trail.dart';
import 'request_time.dart';
import 'told_read.dart';

export '../../data/amathuba/amathuba_activity.dart';
export '../../data/amathuba/amathuba_exception.dart';
export '../../data/amathuba/org_unit.dart';
export 'auth_request.dart';

/// The work around [asOf], once it is here.
typedef WorkSnapshot = ({
  DateTime asOf,

  /// Up to a week after [asOf].
  Future<List<AmathubaActivity>> items,

  /// The week after that. Null when Amathuba left it out, or gave a part of it,
  /// which says nothing about [items].
  Future<List<AmathubaActivity>?> later,
});

class AmathubaClient {
  AmathubaClient({
    http.Client? httpClient,
    FlutterSecureStorage? storage,
    this._profileImageCache,
    this._publicFiles,
    this._webFiles,
    this._removeWebSignIn = removeAmathubaWebSignIn,
  }) : _http = httpClient ?? keptBetweenTaps(),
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
  final PublicFileReader? _publicFiles;
  final AmathubaWebFiles Function()? _webFiles;
  final Future<bool> Function() _removeWebSignIn;

  /// Whether the browser's sign-in to Amathuba can only be the one this
  /// account was connected with.
  bool _webSignInIsOurs = true;

  /// The pictures and files in the texts of the student's courses.
  late final courseFiles = CourseFiles(
    send: _courseFile,
    public: _publicFiles,
    web: _webFiles,
    webAllowed: () => connected && _webSignInIsOurs,
  );

  /// Where the pages of the student's course list are.
  final coursePages = PageTrail();

  final _readCache = AmathubaReadCache();
  WorkSnapshot? _work;
  bool _workComing = false;

  /// The session in which Amathuba refused to tell two weeks at once.
  int? _oneWeekOnly;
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
      _webSignInIsOurs = json['web'] != false;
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
      'web': _webSignInIsOurs,
    }),
  );

  /// Call it before Amathuba's sign-in page opens. Whoever signs in there does
  /// not find somebody else's sign-in, and Ridge does not use one.
  Future<void> forgetWebSignIn() async {
    courseFiles.closeWeb();
    _webSignInIsOurs = await _removeWebSignIn();
  }

  Future<void> signIn(AmathubaAuthRequest request, Uri callback) async {
    final code = request.codeFrom(callback);
    _sessionRevision++;
    _forgetReads();
    await _token({
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': AmathubaAuthRequest.redirect,
      'code_verifier': request.verifier,
    });
  }

  Future<void> _token(Map<String, String> fields) async {
    final session = _sessionRevision;
    final time = RequestTime('sign-in')..asked();
    final http.Response response;
    try {
      response = await _http
          .post(
            Uri.https('auth.brightspace.com', '/core/connect/token'),
            body: {'client_id': AmathubaAuthRequest.clientId, ...fields},
          )
          .timeout(const Duration(seconds: 30));
    } catch (error) {
      time.failed(error);
      rethrow;
    }
    time
      ..began()
      ..ended(response.statusCode, response.bodyBytes.length);
    if (session != _sessionRevision) {
      throw const AmathubaException.of(
        Trouble.superseded,
        signInRequired: true,
      );
    }
    if (response.statusCode != 200) {
      if (response.statusCode == 400 || response.statusCode == 401) {
        await disconnect();
      }
      throw AmathubaException.of(
        connected ? Trouble.noAnswer : Trouble.signIn,
        detail: 'Renewing the sign-in: ${response.statusCode}',
      );
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final access = json['access_token'] as String?;
    final seconds = json['expires_in'] as num?;
    if (access == null || seconds == null) {
      throw const AmathubaException.of(
        Trouble.noAnswer,
        detail: 'Incomplete sign-in',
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
      throw const AmathubaException.of(Trouble.signIn);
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
    _forgetReads();
    _accessToken = null;
    _refreshToken = null;
    _tokenExpiresAt = null;
    try {
      await _storage.delete(key: _storageKey);
    } finally {
      await forgetWebSignIn();
    }
  }

  void _forgetReads() {
    _versionRequest = null;
    _tokenRefresh = null;
    _work = null;
    _readCache.clear();
    coursePages.forget();
    courseFiles.forget();
  }

  /// The work from two weeks before [now] until a week after it, and apart
  /// from it that of the week which follows.
  ///
  /// The notices and the Amathuba tab want it at the same moment, when Ridge
  /// starts and when it comes back. Whoever comes second gets the answer that
  /// is on its way, with the moment it is about, or one that is not older than
  /// [recent].
  WorkSnapshot workSnapshot(DateTime now, {Duration recent = Duration.zero}) {
    if (_work case final known? when connected) {
      final age = now.difference(known.asOf);
      if (_workComing || !age.isNegative && age < recent) return known;
    }
    final loaded = _loadWork(now);
    final work = _work = (
      asOf: now,
      items: loaded.then((work) => work.items),
      // Whoever wants it asks for the items too, and hears of trouble there.
      later: loaded.then((work) => work.later)..ignore(),
    );
    bool current() => identical(_work?.items, work.items);
    _workComing = true;
    work.items.then(
      (_) {
        if (current()) _workComing = false;
      },
      onError: (_) {
        if (current()) _work = null;
      },
    );
    return work;
  }

  Future<List<AmathubaActivity>> activitySnapshot(DateTime now) =>
      workSnapshot(now).items;

  Future<({List<AmathubaActivity> items, List<AmathubaActivity>? later})>
  _loadWork(DateTime now) async {
    final session = _sessionRevision;
    if (_oneWeekOnly != session) {
      try {
        return await _askForWork(now, later: true);
      } on AmathubaException catch (error) {
        final status = error.statusCode ?? 0;
        // GraphQL can also turn down a query as a whole in an answer of 200.
        final refused =
            !error.signInRequired &&
            // Too slow (408) or too often (429) says nothing about the query,
            // and is no reason to ask again at once.
            !const {408, 429}.contains(status) &&
            (status == 200 || status >= 400 && status < 500);
        if (!refused || session != _sessionRevision) rethrow;

        // The deadlines of this week must never depend on those of the next.
        _oneWeekOnly = session;
      }
    }
    return _askForWork(now, later: false);
  }

  Future<({List<AmathubaActivity> items, List<AmathubaActivity>? later})>
  _askForWork(DateTime now, {required bool later}) async {
    final date = now.toUtc();
    String boundary(int days) =>
        date.add(Duration(days: days)).toIso8601String();
    final (variable, window) = later
        ? (
            ', \$later: String!',
            'later: activities(start: \$end, end: \$later) { $_activityFields }',
          )
        : ('', '');
    // Keep Pulse's week-sized windows while sharing one HTTP round trip.
    final data = await graphql(
      '''query ActivitiesSnapshot(\$start: String!, \$middle: String!, \$now: String!, \$end: String!$variable) {
        previous: activities(start: \$start, end: \$middle) { $_activityFields }
        recent: activities(start: \$middle, end: \$now) { $_activityFields }
        upcoming: activities(start: \$now, end: \$end) { $_activityFields }
        $window
      }''',
      {
        'start': boundary(-14),
        'middle': boundary(-7),
        'now': boundary(0),
        'end': boundary(7),
        if (later) 'later': boundary(14),
      },
      operationName: 'ActivitiesSnapshot',
      spare: const {'later'},
    );
    List<AmathubaActivity>? second;
    try {
      if (later) second = _parseActivities(data['later']);
    } catch (_) {
      // Half a week is not a week. What is due sooner came all the same.
    }
    logAnswer('deadlines', switch ((later, second)) {
      (false, _) => 'one week, because two were refused',
      // plain: only the log says this
      (true, null) => 'one week, the second was not in the answer',
      (true, _) => 'two weeks',
    });
    return (
      items: _mergeActivities(
        [
          'previous',
          'recent',
          'upcoming',
        ].map((key) => _parseActivities(data[key])),
      ),
      later: second,
    );
  }

  /// Reuse successful reads on navigation. A refresh bypasses the cache,
  /// but shares any network request already fetching the same resource.
  Future<T> learningRead<T extends Object>(
    (String, String?) key, {
    required bool preferCached,
    required Future<T> Function() fetch,
    Duration maxAge = const Duration(minutes: 5),
    bool refusalStays = false,
  }) async {
    final session = _sessionRevision;
    try {
      _checkSession(session);
      return await _readCache.read(
        key,
        preferCached: preferCached,
        fetch: fetch,
        maxAge: maxAge,
        refusalStays: refusalStays,
        checkSession: () => _checkSession(session),
      );
    } catch (error) {
      // Also what fails before anything is sent, which no request can show.
      logAnswer('reading ${key.$1}', causeForLog(error));
      rethrow;
    }
  }

  /// What was read under [key] is not true any more.
  void forgetRead((String, String?) key) => _readCache.forget(key);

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
        'Sign in to Amathuba to see your work.',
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
      throw const AmathubaException.of(
        Trouble.noAnswer,
        detail: 'No list of activities',
      );
    }

    return rows
        .map(
          (row) =>
              AmathubaActivity.fromJson(Map<String, dynamic>.from(row as Map)),
        )
        .toList();
  }

  /// Asks again when the connection breaks off, within one deadline.
  static Future<T> _reading<T>(
    RequestTime time,
    Future<T> Function() read,
  ) async {
    var late = false;
    try {
      return await readAgain(() {
        time.asked();
        return read();
      }, stopped: () => late).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          late = true;
          throw TimeoutException('Amathuba', const Duration(seconds: 30));
        },
      );
    } catch (error) {
      time.failed(error);
      rethrow;
    }
  }

  /// The whole answer, within the same deadline.
  Future<http.Response> _readWhole(
    RequestTime time,
    http.Request Function() request,
  ) async {
    final response = await _reading(time, () async {
      final answer = await _http.send(request());
      time.began();
      return http.Response.fromStream(answer);
    });
    time.ended(response.statusCode, response.bodyBytes.length);
    return response;
  }

  /// Shared authenticated read transport for the native Pulse query surfaces.
  /// What is named in [spare] is left out when it brings an error, and
  /// everything else in the answer still counts.
  Future<Map<String, dynamic>> graphql(
    String query,
    Map<String, dynamic> variables, {
    required String operationName,
    Set<String> spare = const {},
  }) async {
    if (!connected) {
      throw const AmathubaException(
        'Sign in to Amathuba to see this.',
        signInRequired: true,
      );
    }

    final session = _sessionRevision;
    if (_needsTokenRefresh) {
      await _renew();
    }

    _checkSession(session);
    final access = _accessToken;
    // Every query here only reads, whatever the method is called.
    Future<http.Response> fetch() => _readWhole(
      RequestTime(operationName),
      () =>
          http.Request(
              'POST',
              Uri.https('usergraph.api.brightspace.com', '/graphql'),
            )
            ..headers.addAll({
              'Authorization': 'Bearer $_accessToken',
              'Content-Type': 'application/json',
            })
            ..body = jsonEncode({
              'operationName': operationName,
              'query': query,
              'variables': variables,
            }),
    );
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
      throw const AmathubaException.of(Trouble.signIn);
    }
    if (response.statusCode != 200) {
      throw AmathubaException.of(
        response.statusCode == 429 ? Trouble.busy : Trouble.noAnswer,
        statusCode: response.statusCode,
        detail: '$operationName: ${response.statusCode}',
      );
    }

    final decoding = Stopwatch()..start();
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    logAnswer('decoding $operationName', '${decoding.elapsedMilliseconds}ms');
    final failed = {
      for (final error in json['errors'] as List? ?? const [])
        // An error without a path is about all of it.
        if (error case {'path': [final String field, ...]}) field else null,
    };
    if (!spare.containsAll(failed) || json['data'] is! Map) {
      throw AmathubaException.of(
        Trouble.noAnswer,
        // Only when the query as a whole was turned down.
        statusCode: failed.contains(null) ? response.statusCode : null,
        detail: '$operationName: errors',
      );
    }

    return Map<String, dynamic>.from(json['data'] as Map)
      ..removeWhere((field, _) => failed.contains(field));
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
      throw const AmathubaException.of(
        Trouble.noAnswer,
        detail: 'Not an address of Amathuba',
      );
    }
    if (!connected) {
      throw const AmathubaException(
        'Sign in to Amathuba to see this.',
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
      Future<http.StreamedResponse> ask() {
        final request =
            http.Request(method, Uri.parse('https://amathuba.uct.ac.za$path'))
              ..followRedirects = false
              ..headers['Authorization'] = 'Bearer $_accessToken';
        if (body != null) {
          request.headers['Content-Type'] = 'application/json';
          request.body = jsonEncode(body);
        }
        return _http.send(request);
      }

      final time = RequestTime.of(path);
      final http.StreamedResponse response;
      if (method == 'GET') {
        response = await _reading(time, ask);
      } else {
        time.asked();
        response = await ask().timeout(const Duration(seconds: 30));
      }
      time.began();
      if ((response.contentLength ?? 0) > maxBytes) {
        await response.stream.listen((_) {}).cancel();
        throw const AmathubaException(
          'This file is too big for Ridge. Open it in Amathuba instead.',
        );
      }

      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 30),
      )) {
        if (bytes.length + chunk.length > maxBytes) {
          throw const AmathubaException(
            'This file is too big for Ridge. Open it in Amathuba instead.',
          );
        }
        bytes.add(chunk);
      }
      time.ended(response.statusCode, bytes.length);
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
      throw const AmathubaException.of(Trouble.signIn, statusCode: 401);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final status = response.statusCode;
      throw AmathubaException.of(
        switch (status) {
          403 || >= 300 && < 400 => Trouble.notAllowed,
          404 => Trouble.gone,
          429 => Trouble.busy,
          409 => Trouble.other,
          _ => Trouble.noAnswer,
        },
        message: switch (status) {
          404 => 'Amathuba doesn’t have this in your course. Open Amathuba to check.',
          409 => 'This group has just changed, or it is full. Refresh the groups, then try again.',
          _ => null,
        },
        statusCode: status,
        detail: '$method $status',
      );
    }

    return response;
  }

  /// One address out of a course, exactly as it is. Whoever asks follows where
  /// it leads, and looks at each address first. A refusal here says something
  /// about that address and does not end the sign-in.
  Future<http.StreamedResponse> _courseFile(Uri address) async {
    if (!CourseAddress.allows(address)) {
      throw const AmathubaException.of(
        Trouble.notAllowed,
        detail: 'Not an address of Amathuba',
      );
    }
    if (!connected) {
      throw const AmathubaException(
        'Sign in to Amathuba to see this.',
        signInRequired: true,
      );
    }

    final session = _sessionRevision;
    if (_needsTokenRefresh) await _renew();
    Future<http.StreamedResponse> send() {
      _checkSession(session);
      return _reading(
        RequestTime('course file'),
        () => _http.send(
          http.Request('GET', address)
            ..followRedirects = false
            ..headers['Authorization'] = 'Bearer $_accessToken',
        ),
      );
    }

    final access = _accessToken;
    var response = await send();
    if (response.statusCode == 401 && address.path.startsWith('/d2l/api/')) {
      await response.stream.listen((_) {}).cancel();
      if (access == _accessToken) await _renew();
      response = await send();
    }
    _checkSession(session);
    return response;
  }

  void _checkSession(int session) {
    if (session != _sessionRevision || !connected) {
      throw AmathubaException.of(
        connected ? Trouble.superseded : Trouble.signIn,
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
      throw const AmathubaException.of(
        Trouble.superseded,
        signInRequired: true,
      );
    }

    final response = await _lmsRequest(method, path, body: body);
    if (response.body.trim().isEmpty) return null;

    try {
      return jsonDecode(response.body);
    } on FormatException {
      throw const AmathubaException.of(Trouble.noAnswer, detail: 'Not JSON');
    }
  }

  Future<Map<String, String>> _loadVersions() async {
    const path = '/d2l/api/versions/';
    final session = _sessionRevision;
    final response = await _readWhole(
      RequestTime.of(path),
      () =>
          http.Request('GET', Uri.https('amathuba.uct.ac.za', path))
            ..followRedirects = false,
    );
    final rows = switch (response.statusCode) {
      200 => jsonDecode(response.body),
      401 || 403 => await lms('GET', path, expectedSession: session),
      _ => null,
    };
    if (rows is! List) {
      throw AmathubaException.of(
        Trouble.noAnswer,
        detail: 'Versions: ${response.statusCode}',
      );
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
    assert(
      RegExp(r'^(\d+|users|profile)/').hasMatch(suffix),
      'Amathuba knows a course by its number (OrgUnit), not by the graph’s id',
    );
    final session = _sessionRevision;
    _checkSession(session);
    final versions = await _supportedVersions();
    _checkSession(session);
    final version = versions[product];
    if (version == null ||
        (minimumMinor != null &&
            int.parse(version.split('.').last) < minimumMinor)) {
      throw const AmathubaException(
        'Ridge can’t show this part of Amathuba yet. Open Amathuba to see it.',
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
        'Ridge can’t open this file. Open it in Amathuba instead.',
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
