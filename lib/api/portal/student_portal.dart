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
import '../transport/reading.dart';
import '../transport/request_log.dart';

export '../../data/portal/portal_exception.dart';

const portalOrigin = 'https://uct.ombiel.co.uk';
const studentProfileId = '13307';
const studentLoginUrl =
    '$portalOrigin/campusm/cmauth/login/11769?returnURL=%2Fcampusm%2Fhome%23select-profile%2F11769';

typedef _CalendarSource = ({String type, String label});

/// What Ridge knows about the UCT sign-in on this phone.
///
/// Only a clear answer ends a session: UCT names no student, asks to sign in
/// again (a redirect, 401 or 403), or the phone has no session cookie left to
/// ask with. A timeout, no network, a server error or a page where data should
/// be says nothing about it. AlertCheck.kt follows the same rule.
enum StudentSession {
  /// Nobody is signed in on this phone.
  visitor,

  /// UCT has confirmed who is signed in since Ridge started.
  active,

  /// Someone signed in here before, and UCT has not answered since Ridge
  /// started. What is saved for them may be shown, with its age. Nothing is
  /// fetched or sent for them.
  unconfirmed,

  /// UCT answered, and the session is over.
  ended,
}

/// Cookies stay in the platform WebView store. The exam calendar, the account
/// number and the first name are kept in secure storage until sign-out.
class StudentPortal extends ChangeNotifier {
  StudentPortal({
    http.Client? client,
    Future<String> Function()? cookieReader,
    Future<void> Function()? cookieClearer,
    Future<void> Function(String, List<String>)? cookieWriter,
    this._requestTimeout = const Duration(seconds: 25),
  }) : _client = client ?? keptBriefly(),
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

  /// UCT has confirmed the session. Everything personal that is fetched or sent
  /// needs this, whatever [session] says about saved data.
  bool authenticated = false;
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

  /// Who signed in here last. Outlives a restart, but not a sign-out.
  ({String id, String first})? _account;
  bool _ended = false;
  bool _asked = false;
  Future<void>? _recalling;
  bool _recalled = false;
  ({int generation, Future<bool> result})? _pendingRestore;

  StudentSession get session => authenticated
      ? StudentSession.active
      : _ended
      ? StudentSession.ended
      : _account != null
      ? StudentSession.unconfirmed
      : StudentSession.visitor;

  /// UCT was asked and did not answer. Right after a start the session is
  /// unconfirmed for a moment too, and that needs no words.
  bool get offline => session == StudentSession.unconfirmed && _asked;

  /// The account whose saved data may be on screen, in every state but
  /// [StudentSession.visitor]. For telling accounts apart, never for a request.
  String? get account => personId ?? _account?.id;

  /// For a greeting, also without a connection.
  String? get firstName {
    final first = _account?.first ?? '';
    return first.isEmpty ? displayName?.split(' ').first : first;
  }

  /// UCT's catalogue of services. [current] when UCT has just sent it in this
  /// session, and it does not come from the phone.
  void configureServices(Map<String, dynamic> config, {bool current = false}) {
    if (current) _catalogue = (generation: _generation, config: config);

    final integrations = config['integrations'];
    if (integrations is! Map) return;

    final grades = scalar(integrations['grades']);
    final outlook = scalar(integrations['outlook']);
    if (RegExp(r'^\d+$').hasMatch(grades)) gradesProductId = grades;
    if (RegExp(r'^\d+$').hasMatch(outlook)) outlookIntegrationProfile = outlook;
  }

  ({int generation, Map<String, dynamic> config})? _catalogue;

  List<StudentEvent> examEvents = [];
  DateTime? examsUpdated;

  /// What UCT moved, as `ExamChange` writes it down. Kept with the exams.
  List<Map<String, dynamic>> examChanges = const [];

  /// The sentence that this student agreed to on UCT's exam site, once and in
  /// Ridge. Signing out forgets it.
  String? examAgreement;

  static const _examCacheKey = 'uct.exam-timetable.v1';
  static const _examAgreementKey = 'uct.exam-agreement.v1';
  static const _accountKey = 'uct.account.v1';
  static const _storage = FlutterSecureStorage();

  /// Secure storage can fail, and on some phones it does not answer at all.
  /// Neither may hold up a start or a sign-in.
  static const _storagePatience = Duration(seconds: 2);

  static Future<String?> _read(String key) =>
      _storage.read(key: key).timeout(_storagePatience);

  Future<void> _writes = Future.value();

  /// Waits for [write], but not on storage that does not answer.
  static Future<void> _settled(Future<void> write) =>
      write.timeout(_storagePatience, onTimeout: () {});
  String? _examOwner;

  /// Remembers [sentence] for whoever is signed in.
  void agreeToExamRules(String sentence) {
    if (_disposed || !authenticated || _signingOut) return;

    examAgreement = sentence;
    if (personId case final owner?) {
      _examOwner = owner;
      _write(
        _examAgreementKey,
        jsonEncode({'owner': owner, 'sentence': sentence}),
      );
    }
    _notify();
  }

  void updateExams(
    List<StudentEvent> events, {
    List<Map<String, dynamic>> changes = const [],
  }) {
    if (_disposed || !authenticated || _signingOut) return;

    examEvents = List.unmodifiable(events);
    examChanges = List.unmodifiable(changes);
    examsUpdated = DateTime.now();
    final owner = personId;
    if (owner != null) {
      _examOwner = owner;
      final snapshot = jsonEncode({
        'owner': owner,
        'updated': examsUpdated!.toUtc().toIso8601String(),
        'events': events.map((event) => event.toJson()).toList(),
        if (changes.isNotEmpty) 'changes': changes,
      });
      _writeExamCache(snapshot);
    }
    _notify();
  }

  Future<void> _writeExamCache(String? snapshot) =>
      _write(_examCacheKey, snapshot);

  Future<void> _write(String key, String? value) {
    return _writes = _writes.then((_) async {
      try {
        if (value == null) {
          await _storage.delete(key: key);
        } else {
          await _storage.write(key: key, value: value);
        }
      } on Exception {
        // What is in memory still works if secure storage is unavailable.
      }
    });
  }

  Future<void> _writeAccount() {
    final account = _account;
    return _write(
      _accountKey,
      account == null
          ? null
          : jsonEncode({
              'id': account.id,
              'first': account.first,
              if (_ended) 'ended': true,
            }),
    );
  }

  /// Remembers who was signed in when Ridge last ran, so that a start without
  /// a network does not make a visitor of a student. Asks nobody.
  Future<void> recall() =>
      _recalling ??= _recall().whenComplete(() => _recalled = true);

  Future<void> _recall() async {
    final generation = _generation;
    ({String id, String first})? account;
    var ended = false;
    try {
      final saved = await _read(_accountKey);
      if (saved != null) {
        final data = jsonDecode(saved);
        if (data is Map && _isAccount(data['id'])) {
          account = (id: data['id'] as String, first: scalar(data['first']));
          ended = data['ended'] == true;
        }
      } else if (await _read(_examCacheKey) case final exams?) {
        // From a version that kept only the exams.
        final data = jsonDecode(exams);
        if (data is Map && _isAccount(data['owner'])) {
          account = (id: data['owner'] as String, first: '');
        }
      }
    } on Exception {
      return; // Nothing readable is the same as nobody.
    }
    if (account == null ||
        _disposed ||
        _signingOut ||
        _account != null ||
        generation != _generation) {
      return;
    }
    _account = account;
    _ended = ended;
    _notify();
  }

  static bool _isAccount(Object? id) =>
      id is String && (int.tryParse(id) ?? 0) > 0;

  /// Completes when the exams saved on this phone have been looked for.
  Future<void> get examsRestored => _examsRestored;
  Future<void> _examsRestored = Future.value();

  Future<void> _restoreExamCache(int generation) => _examsRestored =
      Future.wait([_readExamAgreement(generation), _readExamCache(generation)]);

  Future<void> _readExamAgreement(int generation) async {
    if (examAgreement != null) return;

    try {
      await _settled(_writes);
      final saved = await _read(_examAgreementKey);
      if (saved == null ||
          _disposed ||
          _signingOut ||
          generation != _generation ||
          examAgreement != null) {
        return;
      }
      final data = jsonDecode(saved);
      if (data is! Map || data['owner'] is! String) return;
      if (account case final account? when data['owner'] != account) {
        await _write(_examAgreementKey, null);
        return;
      }
      if (data['sentence'] case final String sentence) {
        _examOwner ??= data['owner'] as String;
        examAgreement = sentence;
      }
    } on Exception {
      // Then Ridge asks once more.
    }
  }

  Future<void> _readExamCache(int generation) async {
    if (examsUpdated != null) return;

    try {
      await _settled(_writes);
      final snapshot = await _read(_examCacheKey);
      if (snapshot == null ||
          _disposed ||
          _signingOut ||
          generation != _generation ||
          examsUpdated != null) {
        return;
      }
      final data = jsonDecode(snapshot);
      if (data is! Map || data['owner'] is! String) return;
      if (account case final account? when data['owner'] != account) {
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
      examChanges = List.unmodifiable(
        objectList(data['changes'] ?? const [], 'cached exam changes'),
      );
      examsUpdated = updated;
      _notify();
    } on Exception {
      // A missing or unreadable cache is equivalent to a first sync.
    }
  }

  void _clearExams() {
    examEvents = [];
    examChanges = const [];
    examAgreement = null;
    examsUpdated = null;
    _examOwner = null;
  }

  int get generation => _generation;

  void _notify() {
    if (!_disposed) super.notifyListeners();
  }

  static const _refusals = {301, 302, 303, 307, 308, 401, 403};

  static bool _saysSignedOut(Object? value) =>
      value is Map &&
      (value['noSSOSession'] == true || value['authGuardFailure'] == true);

  /// Whether a good status carries a refusal. They are short, so a page of data
  /// is not read twice.
  static bool _refusesInJson(
    http.Response response,
    bool Function(Object? value) refuses,
  ) {
    if (response.statusCode != 200 || response.bodyBytes.length > 16 * 1024) {
      return false;
    }
    try {
      return refuses(jsonDecode(utf8.decode(response.bodyBytes)));
    } on FormatException {
      return false;
    }
  }

  /// One question with [cookies]. With [generation], only while that account is
  /// still the one in use.
  Future<http.Response> _send(
    Uri uri,
    String cookies, {
    required Map<String, String>? form,
    required Map<String, dynamic>? jsonBody,
    required bool htmlPage,
    required int? generation,
  }) async {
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
              'Referer': '$portalOrigin${uri.path}',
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
      throw const PortalException.of(Trouble.noAnswer, detail: 'Timeout');
    } on Exception {
      // Also a network that answers in UCT's place, as a Wi-Fi sign-in page
      // does. Its certificate is not UCT's.
      throw const PortalException.of(Trouble.offline);
    }
    if (generation != null && generation != _generation) {
      throw const PortalException.of(Trouble.superseded, requiresLogin: true);
    }
    return response;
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
    bool Function(Object? value) refuses = _saysSignedOut,
  }) async {
    if (_disposed) {
      throw const PortalException.of(
        Trouble.superseded,
        requiresLogin: true,
        detail: 'Closed',
      );
    }
    if (!path.startsWith('/') ||
        path.startsWith('//') ||
        path.contains('://')) {
      throw const PortalException.of(
        Trouble.noAnswer,
        detail: 'Invalid service address',
      );
    }
    if (requireSession && session == StudentSession.unconfirmed) {
      throw const PortalException.of(Trouble.offline);
    }
    if (requireSession && !authenticated) {
      throw session == StudentSession.visitor
          ? const PortalException(
              'Sign in with UCT to see this.',
              requiresLogin: true,
            )
          : const PortalException.of(Trouble.signIn);
    }

    final generationAtStart = _generation;
    final asked = Stopwatch()..start();
    final cookies = await _cookieReader(path);
    if (asked.elapsedMilliseconds > 8) logStep('cookies', took: asked.elapsed);
    if (requireCookies && cookies.isEmpty) {
      if (!_signingOut && generationAtStart == _generation) _expire();
      throw const PortalException.of(Trouble.signIn);
    }
    if (requireSession && generationAtStart != _generation) {
      throw const PortalException.of(Trouble.superseded, requiresLogin: true);
    }
    final uri = Uri.parse(portalOrigin)
        .replace(path: path, queryParameters: query);
    Future<http.Response> ask(String cookies) => _send(
      uri,
      cookies,
      form: form,
      jsonBody: jsonBody,
      htmlPage: htmlPage,
      generation: requireSession ? generationAtStart : null,
    );
    var response = await ask(cookies);
    if (form == null &&
        jsonBody == null &&
        (_refusals.contains(response.statusCode) ||
            _refusesInJson(response, refuses))) {
      // Another answer may have renewed the session while this was on its way.
      // Then UCT refused the old one, which says nothing about the new one.
      final renewed = await _cookieReader(path);
      if (renewed.isNotEmpty &&
          renewed != cookies &&
          !_signingOut &&
          generationAtStart == _generation) {
        response = await ask(renewed);
      }
    }

    final setCookie = response.headers['set-cookie'];
    if (setCookie != null && generationAtStart == _generation && !_signingOut) {
      final cookies = setCookie
          .split(RegExp(r',(?=\s*[^;,=\s]+\s*=)'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      try {
        if (cookies.isNotEmpty) await _cookieWriter(path, cookies);
      } on PlatformException {
        // The answer is here, whether the phone keeps the cookies or not.
      } on MissingPluginException {
        // As above.
      }
    }
    if (_refusals.contains(response.statusCode)) {
      if (!primaryAuthentication) throw const MailConnectionRequired();
      if (generationAtStart == _generation) _expire();
      throw const PortalException.of(Trouble.signIn);
    }
    if (response.statusCode != 200) {
      throw PortalException.of(
        Trouble.noAnswer,
        detail: 'Status ${response.statusCode}',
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
    bool Function(Object? value) refuses = _saysSignedOut,
  }) async {
    final generation = _generation;
    final response = await _request(
      path,
      query: query,
      form: form,
      requireSession: requireSession,
      requireCookies: requireCookies,
      refuses: refuses,
    );
    dynamic value;
    try {
      value = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException catch (error) {
      logAnswer(path.split('/').take(3).join('/'), error);
      throw const PortalException.of(
        Trouble.noAnswer,
        detail: 'The UCT service returned an unexpected response',
      );
    }
    if (_saysSignedOut(value)) {
      if (generation == _generation) _expire();
      throw const PortalException.of(Trouble.signIn);
    }
    if (value is Map &&
        (value['type'] == 'E' ||
            (value['errorMsg'] != null &&
                value['errorMsg'] != false &&
                value['errorMsg'] != ''))) {
      logAnswer(path.split('/').take(3).join('/'), 'error reply');
      throw const PortalException.of(
        Trouble.noAnswer,
        detail: 'UCT could not load this service. Please retry or check the official portal',
      );
    }

    return value;
  }

  /// Asks UCT whether the session is still good. Everyone who asks at the same
  /// time gets the same answer. False says only that nothing was confirmed;
  /// [session] says why.
  Future<bool> restore() {
    if (_disposed || _signingOut) return Future.value(false);
    if (_pendingRestore case final pending?
        when pending.generation == _generation) {
      return pending.result;
    }

    late final Future<bool> result;
    result = _restore().whenComplete(() {
      if (identical(_pendingRestore?.result, result)) _pendingRestore = null;
    });
    _pendingRestore = (generation: _generation, result: result);
    return result;
  }

  Future<bool> _restore() async {
    final generationAtStart = _generation;
    try {
      if (!_recalled) await recall();
      if (_signingOut || generationAtStart != _generation) return false;
      final value = await _json(
        '/campusm/sso/state',
        requireSession: false,
        requireCookies: true,
        refuses: (value) =>
            _saysSignedOut(value) || value is Map && !_namesStudent(value),
      );
      if (_signingOut || generationAtStart != _generation) return false;
      if (value is! Map) {
        _expire(over: false);
        return false;
      }
      if (!_namesStudent(value)) {
        _expire();
        return false;
      }
      final id = '${value['personID']}';
      final changed = personId != id || !authenticated;
      final account = (id: id, first: scalar(value['firstname']));
      if (account != _account || _ended) {
        _account = account;
        _ended = false;
        _writeAccount();
      }
      personId = id;
      displayName = [
        value['firstname'],
        value['surname'],
      ].whereType<String>().where((s) => s.isNotEmpty).join(' ');
      authenticated = true;
      if (changed) {
        if (_examOwner != id) {
          if (_examOwner != null) {
            _writeExamCache(null);
            _write(_examAgreementKey, null);
          }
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
      if (!authenticated && !_signingOut && generationAtStart == _generation) {
        if (!_asked) {
          _asked = true;
          if (offline) _notify();
        }
        await _restoreExamCache(generationAtStart);
      }
    }
  }

  /// Whether UCT's answer about the session is about a student or member of
  /// staff, and not a guest, another profile or nobody.
  static bool _namesStudent(Map<dynamic, dynamic> value) {
    final id = int.tryParse('${value['personID']}') ?? 0;
    final auth = value['authUserInfo'];
    final studentGroup =
        auth is Map && auth['profileGroupId']?.toString() == '11769';
    return id > 0 &&
        value['profileID']?.toString() == studentProfileId &&
        const {null, false, ''}.contains(value['anonUser']) &&
        (studentGroup || auth is! Map || auth.isEmpty);
  }

  /// Takes the confirmation back. [over] when UCT said that the session is, and
  /// not when its answer made no sense.
  void _expire({bool over = true}) {
    final before = session;
    if (over && before != StudentSession.visitor && !_ended) {
      _ended = true;
      if (_account != null) _writeAccount();
    }
    if (authenticated) {
      authenticated = false;
      displayName = null;
      personId = null;
      unreadAlerts = null;
      _generation++;
      // This was an answer to a question, also when it says nothing.
      _asked = true;
    }
    if (session != before) _notify();
  }

  /// The last sign-out could not remove UCT's cookies. Its sign-in page would
  /// let anybody in again without a password.
  bool get cookiesLeft => _cookiesLeft;
  bool _cookiesLeft = false;

  Future<void> signOut() async {
    if (_signingOut) return;

    _signingOut = true;
    _cookiesLeft = true;
    // UCT is told too, if it can be reached by now.
    final known = authenticated || session == StudentSession.unconfirmed;
    _clearExams();
    _forgetSession();
    _notify();
    _writeExamCache(null);
    _write(_examAgreementKey, null);
    final cleared = _writeAccount();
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
        if (known) {
          await _request('/campusm/signout', requireSession: false);
        }
      } catch (_) {
        /* Clear local cookies even if the server is unavailable. */
      }
      await _cookieClearer();
      _cookiesLeft = false;
    } finally {
      await _settled(cleared);
      _forgetSession();
      _signingOut = false;
      _notify();
    }
  }

  void _forgetSession() {
    authenticated = false;
    displayName = null;
    personId = null;
    unreadAlerts = null;
    _account = null;
    _ended = false;
    _generation++;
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
    logStep(
      'content ${address.path.split('/').elementAtOrNull(2)}'
      '${response.headers.containsKey('etag') ? ', etag' : ''}'
      '${response.headers.containsKey('last-modified') ? ', dated' : ''}',
      size: bytes.length,
    );
    return bytes.length >= 64 * 1024
        ? compute(_decodeContentJson, bytes)
        : _decodeContentJson(bytes);
  }

  static Map<String, dynamic> _decodeContentJson(List<int> bytes) {
    final value = jsonDecode(utf8.decode(bytes));
    if (value is! Map || value['noSSOSession'] == true) {
      throw const PortalException.of(Trouble.signIn, requiresLogin: false);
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
    if (_saysSignedOut(value)) {
      throw const PortalException.of(Trouble.signIn, requiresLogin: false);
    }
    if (value is Map && (value['type'] == 'E' || value['success'] == false)) {
      throw const PortalException.of(
        Trouble.noAnswer,
        detail: 'UCT could not complete this request. Please retry',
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
      throw const PortalException.of(
        Trouble.noAnswer,
        detail: 'UCT returned an unexpected service response',
      );
    }

    return Map<String, dynamic>.from(value);
  }

  String contentProfile(String profile) {
    if (!RegExp(r'^\d+$').hasMatch(profile)) {
      throw const PortalException.of(
        Trouble.noAnswer,
        detail: 'Invalid profile',
      );
    }

    return profile;
  }

  Future<Map<String, dynamic>> configuration() =>
      contentJson('/campusm/startupmep/$studentProfileId');

  Future<Map<String, dynamic>> pocketGuide() =>
      contentJson('/campusm/pg/$studentProfileId');

  Future<Map<String, dynamic>> mapData() =>
      contentJson('/campusm/mapsdata/$studentProfileId');

  Future<Map<String, dynamic>> livePositions(String service) {
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(service)) {
      throw const PortalException.of(
        Trouble.noAnswer,
        detail: 'Invalid location service',
      );
    }

    return contentJson('/campusm/map-rt-positions/$service');
  }

  Future<List<({String title, String url, String description})>> news(
    String url, {
    String? menuCode,
  }) async {
    if (Uri.tryParse(url)?.scheme != 'https') {
      throw const PortalException.of(
        Trouble.noAnswer,
        detail: 'Invalid news feed',
      );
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
      throw const PortalException.of(
        Trouble.noAnswer,
        detail: 'UCT did not return news items',
      );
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
    // The catalogue is the biggest answer UCT has, and Ridge reads it anyway
    // while it is open. Its address for the fees is good for this session.
    if (_catalogue case (:final generation, :final config)
        when generation == _generation) {
      try {
        return await _feesFrom(config);
      } on PortalException catch (error) {
        if (error.requiresLogin ||
            error.trouble != Trouble.noAnswer ||
            error.detail == 'Timeout') {
          rethrow;
        }
        // It may have moved since.
        _catalogue = null;
      }
    }
    return _feesFrom(await _json('/campusm/startupmep/$studentProfileId'));
  }

  Future<dynamic> _feesFrom(Object? metadata) async {
    if (metadata is! Map) {
      throw const PortalException.of(
        Trouble.noAnswer,
        detail: 'UCT did not return fee service configuration',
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
      throw const PortalException.of(
        Trouble.noAnswer,
        detail: 'UCT did not provide a recognised fee service address',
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
      throw const PortalException.of(
        Trouble.noAnswer,
        detail: 'The fee service returned an invalid address',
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
      throw const PortalException.of(
        Trouble.noAnswer,
        detail: 'UCT did not return calendar information',
      );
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
        throw const PortalException.of(
          Trouble.noAnswer,
          detail: 'UCT returned an invalid calendar type',
        );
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
      throw const PortalException.of(Trouble.superseded, requiresLogin: true);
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
            throw const PortalException.of(
              Trouble.noAnswer,
              detail: 'Calendar data was not returned',
            );
          }
          for (final raw in objectList(feed['events'], 'timetable events')) {
            final event = StudentEvent.fromJson(raw, calendar: calendar.label);
            final eventStart = event.start;
            if (eventStart == null) {
              errors.add(
                'UCT gave no time for something in ${calendar.label}.',
              );
            } else if (!eventStart.isBefore(start) &&
                eventStart.isBefore(end)) {
              events.add(event);
            }
          }
        } on PortalException catch (error) {
          if (error.requiresLogin) rethrow;
          errors.add('Couldn’t load ${calendar.label}.');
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
