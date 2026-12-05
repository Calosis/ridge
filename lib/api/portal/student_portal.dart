import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;

import '../../data/portal/portal_exception.dart';
import '../../data/portal/student_models.dart';
import '../transport/buffered_request.dart';

export '../../data/portal/portal_exception.dart';

const portalOrigin = 'https://uct.ombiel.co.uk';
const studentProfileId = '13307';
const studentLoginUrl =
    '$portalOrigin/campusm/cmauth/login/11769?returnURL=%2Fcampusm%2Fhome%23select-profile%2F11769';

typedef _CalendarSource = ({String type, String label});

/// Cookies stay in the platform WebView store. The exam calendar is cached in secure storage.
class StudentPortal extends ChangeNotifier {
  StudentPortal({
    http.Client? client,
    Future<String> Function()? cookieReader,
    Future<void> Function()? cookieClearer,
    Future<void> Function(String, List<String>)? cookieWriter,
    this._requestTimeout = const Duration(seconds: 25),
  }) : _client = client ?? http.Client(),
       _cookieReader = cookieReader == null
           ? ((path) async =>
                 await _channel.invokeMethod<String>('portalCookies', {
                   'path': path,
                 }) ??
                 '')
           : ((path) => cookieReader()),
       _cookieWriter =
           cookieWriter ??
           ((path, cookies) async {
             await _channel.invokeMethod<void>('storePortalCookies', {
               'path': path,
               'cookies': cookies,
             });
           }),
       _cookieClearer =
           cookieClearer ??
           (() async {
             await _channel.invokeMethod<void>('clearPortalSession');
           });

  static const _channel = MethodChannel('ridge/session');

  final http.Client _client;
  final Duration _requestTimeout;
  final Future<String> Function(String path) _cookieReader;
  final Future<void> Function() _cookieClearer;
  final Future<void> Function(String, List<String>) _cookieWriter;
  bool authenticated = false;
  bool checking = false;
  bool _signingOut = false;
  bool _disposed = false;
  String? displayName;
  String? personId;
  int _generation = 0;
  int? unreadAlerts;
  (int, int)? _pendingAlertsKey;
  Future<List<CampusAlert>>? _pendingAlerts;
  int _alertsRevision = 0;
  ({int generation, Future<List<_CalendarSource>> result})?
  _pendingCalendarDirectory;
  String gradesProductId = '24522';
  String outlookIntegrationProfile = '1301';

  void configureServices(Map<String, dynamic> config) {
    final integrations = config['integrations'];
    if (integrations is! Map) return;

    final grades = scalar(integrations['grades']);
    final outlook = scalar(integrations['outlook']);
    if (RegExp(r'^\d+$').hasMatch(grades)) gradesProductId = grades;
    if (RegExp(r'^\d+$').hasMatch(outlook)) outlookIntegrationProfile = outlook;
  }

  List<StudentEvent> examEvents = [];
  DateTime? examsUpdated;

  static const _examCacheKey = 'uct.exam-timetable.v1';
  static const _examStorage = FlutterSecureStorage();

  Future<void> _examCacheWrites = Future.value();
  String? _examOwner;

  void updateExams(List<StudentEvent> events) {
    if (_disposed || !authenticated || _signingOut) return;

    examEvents = List.unmodifiable(events);
    examsUpdated = DateTime.now();
    final owner = personId;
    if (owner != null) {
      _examOwner = owner;
      final snapshot = jsonEncode({
        'owner': owner,
        'updated': examsUpdated!.toUtc().toIso8601String(),
        'events': events.map((event) => event.toJson()).toList(),
      });
      _writeExamCache(snapshot);
    }
    _notify();
  }

  Future<void> _writeExamCache(String? snapshot) {
    return _examCacheWrites = _examCacheWrites.then((_) async {
      try {
        if (snapshot == null) {
          await _examStorage.delete(key: _examCacheKey);
        } else {
          await _examStorage.write(key: _examCacheKey, value: snapshot);
        }
      } on Exception {
        // The in-memory calendar still works if secure storage is unavailable.
      }
    });
  }

  Future<void> _restoreExamCache(int generation) async {
    if (examsUpdated != null) return;

    try {
      await _examCacheWrites;
      final snapshot = await _examStorage.read(key: _examCacheKey);
      if (snapshot == null ||
          _disposed ||
          _signingOut ||
          generation != _generation ||
          examsUpdated != null) {
        return;
      }
      final data = jsonDecode(snapshot);
      if (data is! Map || data['owner'] is! String) return;
      if (personId != null && data['owner'] != personId) {
        await _writeExamCache(null);
        return;
      }
      final updated = portalDate(data['updated']);
      if (updated == null) return;
      final events = objectList(data['events'], 'cached exams')
          .map(
            (event) => StudentEvent.fromJson(event, calendar: 'Examinations'),
          )
          .toList();
      if (events.any((event) => event.start == null)) return;
      _examOwner = data['owner'] as String;
      examEvents = List.unmodifiable(events);
      examsUpdated = updated;
      _notify();
    } on Exception {
      // A missing or unreadable cache is equivalent to a first sync.
    }
  }

  void _clearExams() {
    examEvents = [];
    examsUpdated = null;
    _examOwner = null;
  }

  int get generation => _generation;

  void _notify() {
    if (!_disposed) super.notifyListeners();
  }

  Future<http.Response> _request(
    String path, {
    Map<String, String>? query,
    Map<String, String>? form,
    Map<String, dynamic>? jsonBody,
    bool requireSession = true,
    bool requireCookies = false,
    bool htmlPage = false,
    bool primaryAuthentication = true,
  }) async {
    if (_disposed) {
      throw const PortalException(
        'This session has closed.',
        requiresLogin: true,
      );
    }
    if (!path.startsWith('/') ||
        path.startsWith('//') ||
        path.contains('://')) {
      throw const PortalException('Invalid service address.');
    }
    if (requireSession && !authenticated) {
      throw const PortalException(
        'Sign in with your UCT account to continue.',
        requiresLogin: true,
      );
    }

    final generationAtStart = _generation;
    final cookies = await _cookieReader(path);
    if (requireCookies && cookies.isEmpty) {
      if (!_signingOut && generationAtStart == _generation) _expire();
      throw const PortalException(
        'Sign in with your UCT account to continue.',
        requiresLogin: true,
      );
    }
    final uri = Uri.parse(portalOrigin)
        .replace(path: path, queryParameters: query);
    late http.Response response;
    try {
      response = await sendBufferedRequest(
        _client,
        form == null && jsonBody == null ? 'GET' : 'POST',
        uri,
        timeout: _requestTimeout,
        configure: (request) {
          request.headers.addAll({
            'User-Agent':
                'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
                '(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36',
            'Accept': htmlPage ? 'text/html' : 'application/json',
            if (!htmlPage) 'X-Requested-With': 'XMLHttpRequest',
            if (cookies.isNotEmpty) 'Cookie': cookies,
          });
          if (form != null) {
            request.headers.addAll({
              'Origin': portalOrigin,
              'Referer': '$portalOrigin$path',
            });
            request.bodyFields = form;
          }
          if (jsonBody != null) {
            request.headers.addAll({
              'Content-Type': 'application/json',
              'Origin': portalOrigin,
              'Referer': '$portalOrigin/campusm/home',
            });
            request.body = jsonEncode(jsonBody);
          }
        },
      );
    } on TimeoutException {
      throw const PortalException(
        'UCT took too long to respond. Please retry.',
      );
    } on http.ClientException {
      throw const PortalException(
        'Could not connect to UCT. Check your connection and retry.',
      );
    }
    if (requireSession && generationAtStart != _generation) {
      throw const PortalException(
        'The account changed. Please load this page again.',
        requiresLogin: true,
      );
    }

    final setCookie = response.headers['set-cookie'];
    if (setCookie != null && generationAtStart == _generation && !_signingOut) {
      final cookies = setCookie
          .split(RegExp(r',(?=\s*[^;,=\s]+\s*=)'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (cookies.isNotEmpty) await _cookieWriter(path, cookies);
    }
    if ([301, 302, 303, 307, 308, 401, 403].contains(response.statusCode)) {
      if (!primaryAuthentication) throw const MailConnectionRequired();
      _expire();
      throw const PortalException(
        'Your UCT session has expired. Please sign in again.',
        requiresLogin: true,
      );
    }
    if (response.statusCode != 200) {
      throw const PortalException(
        'The UCT service could not be reached. Please try again.',
      );
    }

    return response;
  }

  Future<dynamic> _json(
    String path, {
    Map<String, String>? query,
    Map<String, String>? form,
    bool requireSession = true,
    bool requireCookies = false,
  }) async {
    final response = await _request(
      path,
      query: query,
      form: form,
      requireSession: requireSession,
      requireCookies: requireCookies,
    );
    dynamic value;
    try {
      value = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const PortalException(
        'The UCT service returned an unexpected response.',
      );
    }
    if (value is Map &&
        (value['noSSOSession'] == true || value['authGuardFailure'] == true)) {
      _expire();
      throw const PortalException(
        'Please sign in to UCT again.',
        requiresLogin: true,
      );
    }
    if (value is Map &&
        (value['type'] == 'E' ||
            (value['errorMsg'] != null &&
                value['errorMsg'] != false &&
                value['errorMsg'] != ''))) {
      throw const PortalException(
        'UCT could not load this service. Please retry or check the official portal.',
      );
    }

    return value;
  }

  Future<bool> restore() async {
    if (_disposed) return false;
    if (_signingOut) return false;
    if (checking) return authenticated;

    final generationAtStart = _generation;
    checking = true;
    try {
      final value = await _json(
        '/campusm/sso/state',
        requireSession: false,
        requireCookies: true,
      );
      if (_signingOut || generationAtStart != _generation) return false;
      if (value is! Map) {
        _expire();
        return false;
      }
      final id = value['personID']?.toString();
      final profile = value['profileID']?.toString();
      final auth = value['authUserInfo'];
      final studentGroup =
          auth is Map && auth['profileGroupId']?.toString() == '11769';
      if (id == null ||
          int.tryParse(id) == null ||
          int.parse(id) <= 0 ||
          profile != studentProfileId ||
          (value['anonUser'] != null &&
              value['anonUser'] != false &&
              value['anonUser'] != '') ||
          (!studentGroup && auth is Map && auth.isNotEmpty)) {
        _expire();
        return false;
      }
      final changed = personId != id || !authenticated;
      personId = id;
      displayName = [
        value['firstname'],
        value['surname'],
      ].whereType<String>().where((s) => s.isNotEmpty).join(' ');
      authenticated = true;
      if (changed) {
        if (_examOwner != id) {
          if (_examOwner != null) _writeExamCache(null);
          _clearExams();
        }
        _generation++;
        final generation = _generation;
        _notify();
        await _restoreExamCache(generation);
        return authenticated && generation == _generation;
      }
      return true;
    } on PortalException {
      return false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    } finally {
      checking = false;
      if (!authenticated && !_signingOut && generationAtStart == _generation) {
        await _restoreExamCache(generationAtStart);
      }
    }
  }

  void _expire() {
    if (authenticated) {
      authenticated = false;
      displayName = null;
      personId = null;
      unreadAlerts = null;
      _generation++;
      _notify();
    }
  }

  Future<void> signOut() async {
    if (_signingOut) return;

    _signingOut = true;
    final wasAuthenticated = authenticated;
    _clearExams();
    _expire();
    _generation++;
    if (!wasAuthenticated) _notify();
    final clearExamCache = _writeExamCache(null);
    try {
      try {
        await _channel.invokeMethod<bool>('setAlertNotifications', {
          'enabled': false,
        });
      } on MissingPluginException {
        /* No Android notification job exists on this platform. */
      } on PlatformException {
        /* Clearing the platform session also cancels the job. */
      }
      try {
        if (wasAuthenticated) {
          await _request('/campusm/signout', requireSession: false);
        }
      } catch (_) {
        /* Clear local cookies even if the server is unavailable. */
      }
      await _cookieClearer();
    } finally {
      await clearExamCache;
      authenticated = false;
      displayName = null;
      personId = null;
      unreadAlerts = null;
      _generation++;
      _signingOut = false;
      _notify();
    }
  }

  /// UCT's configured Outlook OAuth connection. Never persist or log this reply.
  Future<Map<String, dynamic>> outlookAuthorization() async {
    final response = await _request(
      '/cmauth/oauth/token',
      query: {'integrationProfileId': outlookIntegrationProfile},
      primaryAuthentication: false,
    );
    dynamic value;
    try {
      value = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const MailConnectionRequired();
    }
    if (value is! Map ||
        value['access_token'] is! String ||
        (value['access_token'] as String).isEmpty) {
      throw const MailConnectionRequired();
    }

    return Map<String, dynamic>.from(value);
  }

  Future<Map<String, dynamic>> contentJson(String path) async {
    final address = Uri.parse(path);
    final response = await _request(
      address.path,
      query: address.queryParameters.isEmpty ? null : address.queryParameters,
      requireSession: false,
      primaryAuthentication: false,
    );
    final bytes = response.bodyBytes;
    return bytes.length >= 64 * 1024
        ? compute(_decodeContentJson, bytes)
        : _decodeContentJson(bytes);
  }

  static Map<String, dynamic> _decodeContentJson(List<int> bytes) {
    final value = jsonDecode(utf8.decode(bytes));
    if (value is! Map || value['noSSOSession'] == true) {
      throw const PortalException('Sign in to refresh UCT content.');
    }

    return Map<String, dynamic>.from(value);
  }

  Future<dynamic> productValue(
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    bool secondary = false,
  }) async {
    final response = await _request(
      path,
      query: query,
      jsonBody: body,
      primaryAuthentication: !secondary,
    );
    final value = jsonDecode(utf8.decode(response.bodyBytes));
    if (value is Map &&
        (value['noSSOSession'] == true || value['authGuardFailure'] == true)) {
      throw const PortalException(
        'Reconnect your UCT account to load this service.',
      );
    }
    if (value is Map && (value['type'] == 'E' || value['success'] == false)) {
      throw const PortalException(
        'UCT could not complete this request. Please retry.',
      );
    }

    return value;
  }

  Future<Map<String, dynamic>> productJson(
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    bool secondary = false,
  }) async {
    final value = await productValue(
      path,
      query: query,
      body: body,
      secondary: secondary,
    );
    if (value is! Map) {
      throw const PortalException(
        'UCT returned an unexpected service response.',
      );
    }

    return Map<String, dynamic>.from(value);
  }

  String contentProfile(String profile) {
    if (!RegExp(r'^\d+$').hasMatch(profile)) {
      throw const PortalException('Invalid profile.');
    }

    return profile;
  }

  Future<Map<String, dynamic>> configuration({
    String profile = studentProfileId,
  }) => contentJson('/campusm/startupmep/${contentProfile(profile)}');

  Future<Map<String, dynamic>> pocketGuide({
    String profile = studentProfileId,
  }) => contentJson('/campusm/pg/${contentProfile(profile)}');

  Future<Map<String, dynamic>> mapData({String profile = studentProfileId}) =>
      contentJson('/campusm/mapsdata/${contentProfile(profile)}');

  Future<Map<String, dynamic>> livePositions(String service) {
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(service)) {
      throw const PortalException('Invalid location service.');
    }

    return contentJson('/campusm/map-rt-positions/$service');
  }

  Future<List<({String title, String url, String description})>> news(
    String url, {
    String? menuCode,
  }) async {
    if (Uri.tryParse(url)?.scheme != 'https') {
      throw const PortalException('Invalid news feed.');
    }

    final value = await contentJson(
      Uri(
        path: '/campusm/rss/feed',
        queryParameters: {
          'url': url,
          if (menuCode != null) 'menuCode': contentProfile(menuCode),
        },
      ).toString(),
    );
    final rows = value['items'];
    if (rows is! List) {
      throw const PortalException('UCT did not return news items.');
    }

    return rows
        .whereType<Map>()
        .map(
          (n) => (
            title: plainText(n['title'] ?? n['desc']),
            url: scalar(n['link'] ?? n['url']),
            description: plainText(n['description'] ?? n['summary']),
          ),
        )
        .where((n) => Uri.tryParse(n.url)?.scheme == 'https')
        .toList();
  }

  Future<Map<String, dynamic>> terms() async {
    final day = uctTime(DateTime.now()).toIso8601String().substring(0, 10);
    return Map<String, dynamic>.from(
      await _json(
        '/cmrest/productIntegration/283/grades/getTerms',
        query: {'productInstanceID': gradesProductId, 'start': day, 'end': day},
      ) as Map,
    );
  }

  Future<Map<String, dynamic>> grades(String term) async =>
      Map<String, dynamic>.from(
        await _json(
          '/cmrest/productIntegration/283/grades/getGrades',
          query: {'productInstanceID': gradesProductId, 'termId': term},
        ) as Map,
      );

  Future<List<CampusAlert>> alerts() {
    final key = (_generation, _alertsRevision);
    final pending = _pendingAlerts;
    if (pending != null && _pendingAlertsKey == key) return pending;

    _pendingAlertsKey = key;
    return _pendingAlerts = _fetchAlerts(key).whenComplete(() {
      if (_pendingAlertsKey == key) {
        _pendingAlerts = null;
        _pendingAlertsKey = null;
      }
    });
  }

  Future<List<CampusAlert>> _fetchAlerts((int, int) key) async {
    final result = parseAlerts(
      await _json('/campusm/alerts/$studentProfileId'),
    );
    if (key == (_generation, _alertsRevision)) {
      final unread = result.where((alert) => !alert.read).length;
      if (unreadAlerts != unread) {
        unreadAlerts = unread;
        _notify();
      }
    }
    return result;
  }

  Future<void> deleteAlert(String code) => _changeAlert({'delete[]': code});

  Future<void> markAlertRead(String code) => _changeAlert({'read[]': code});

  Future<void> _changeAlert(Map<String, String> form) async {
    await _json('/campusm/alerts/$studentProfileId', form: form);
    // A read started before the write may still contain the old alert state.
    _alertsRevision++;
  }

  Future<dynamic> fees() async {
    final metadata = await _json('/campusm/startupmep/$studentProfileId');
    if (metadata is! Map) {
      throw const PortalException(
        'UCT did not return fee service configuration.',
      );
    }

    final toolbars = objectList(
      metadata['aekToolbars'],
      'service configuration',
    );
    final feeToolbar = toolbars
        .where((t) => t['code'] == 'AEK71132')
        .firstOrNull;
    final items = feeToolbar == null
        ? <Map<String, dynamic>>[]
        : objectList(feeToolbar['items'], 'fee service');
    final screen = items.firstOrNull?['webUIMDCode'];
    final components = objectList(
      metadata['webUIComponents'],
      'service screens',
    );
    final component = components
        .where((c) => c['menuRefCode'] == screen)
        .firstOrNull;
    final address = Uri.tryParse(scalar(component?['path']));
    if (address == null ||
        address.path.isEmpty ||
        (address.hasAuthority &&
            (address.host != 'uct.ombiel.co.uk' ||
                address.scheme != 'https'))) {
      throw const PortalException(
        'UCT did not provide a recognised fee service address.',
      );
    }

    final path = address.path;
    final page = await _request(
      path,
      query: address.queryParameters.isEmpty ? null : address.queryParameters,
      htmlPage: true,
    );
    final doc = html.parse(utf8.decode(page.bodyBytes));
    final csrf = doc.body?.attributes['data-t'];
    final location = Uri.tryParse(
      doc.body?.attributes['data-location'] ?? path,
    );
    if (location == null ||
        (location.hasAuthority &&
            (location.host != 'uct.ombiel.co.uk' ||
                location.scheme != 'https'))) {
      throw const PortalException(
        'The fee service returned an invalid address.',
      );
    }

    final actionPath = location.path.replaceFirst(
      '/campusm/sso/required',
      '/campusm/sso',
    );
    return _json(
      actionPath,
      form: {
        '_ombl_is_ajax': 'yes',
        '_action': 'getPeopleSoftService',
        if (csrf != null && csrf.isNotEmpty) 'ombl_t': csrf,
      },
    );
  }

  Future<List<_CalendarSource>> _calendarDirectory(int generation) {
    final existing = _pendingCalendarDirectory;
    if (existing != null && existing.generation == generation) {
      return existing.result;
    }

    late final Future<List<_CalendarSource>> pending;
    pending = _loadCalendarDirectory().whenComplete(() {
      if (identical(_pendingCalendarDirectory?.result, pending)) {
        _pendingCalendarDirectory = null;
      }
    });
    _pendingCalendarDirectory = (generation: generation, result: pending);
    return pending;
  }

  Future<List<_CalendarSource>> _loadCalendarDirectory() async {
    final views = await _json('/campusm/sso/calendars/CAL');
    if (views is! Map) {
      throw const PortalException('UCT did not return calendar information.');
    }

    final sources = <_CalendarSource>[];
    for (final calendar in objectList(views['calendars'], 'calendars')) {
      final type = scalar(calendar['calType']);
      if (type.isEmpty ||
          type.length > 200 ||
          type.contains('/') ||
          type.contains(String.fromCharCode(92)) ||
          type == '..' ||
          type.contains(RegExp(r'[\x00-\x1f]'))) {
        throw const PortalException('UCT returned an invalid calendar type.');
      }
      sources.add((
        type: type,
        label: plainText(calendar['description'] ?? calendar['desc'] ?? type),
      ));
    }
    return sources;
  }

  void _checkCalendarSession(int generation) {
    if (_disposed || _generation != generation || !authenticated) {
      throw const PortalException(
        'The account changed. Please load this page again.',
        requiresLogin: true,
      );
    }
  }

  Future<CalendarFeed> timetable(DateTime start, DateTime end) async {
    final generation = _generation;
    final calendars = await _calendarDirectory(generation);
    _checkCalendarSession(generation);

    final query = {
      'start': start.toUtc().toIso8601String(),
      'end': end.toUtc().toIso8601String(),
    };
    final events = <StudentEvent>[];
    final errors = <String>[];
    await Future.wait(
      calendars.map((calendar) async {
        try {
          final feed = await _json(
            '/campusm/sso/cal2/${calendar.type}',
            query: query,
          );
          if (feed is! Map) {
            throw const PortalException('Calendar data was not returned.');
          }
          for (final raw in objectList(feed['events'], 'timetable events')) {
            final event = StudentEvent.fromJson(raw, calendar: calendar.label);
            final eventStart = event.start;
            if (eventStart == null) {
              errors.add(
                'An event in ${calendar.label} has no usable start time.',
              );
            } else if (!eventStart.isBefore(start) &&
                eventStart.isBefore(end)) {
              events.add(event);
            }
          }
        } on PortalException catch (error) {
          if (error.requiresLogin) rethrow;
          errors.add('Could not load ${calendar.label}.');
        }
      }),
    );
    _checkCalendarSession(generation);
    events.sort((first, second) => first.start!.compareTo(second.start!));
    return CalendarFeed(
      events: events,
      errors: errors,
      calendars: calendars.map((calendar) => calendar.label).toList(),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _client.close();
    super.dispose();
  }
}
