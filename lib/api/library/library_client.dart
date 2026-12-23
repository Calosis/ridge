import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../data/content_json.dart';
import '../../data/portal/student_models.dart';
import '../../data/services/library_models.dart';
import '../portal/student_portal.dart';
import '../transport/buffered_request.dart';
import '../transport/reading.dart';

export '../../data/services/library_models.dart';

class LibraryConnectionRequired extends PortalException {
  const LibraryConnectionRequired()
    : super(
        'Sign in to see your library account. You can search without it.',
        who: 'the library',
      );
}

/// Public catalogue data and the user's delegated library token have separate
/// lifetimes. UCT cookies are never forwarded to Primo or resource providers.
class LibraryClient {
  LibraryClient(
    this.portal, {
    required String baseUrl,
    required this.vid,
    this.productId = '2062',
    http.Client? client,
  }) : base = Uri.parse(baseUrl),
       _client = client ?? keptBriefly() {
    if (base.scheme != 'https' ||
        !base.host.endsWith('.exlibrisgroup.com') ||
        base.userInfo.isNotEmpty) {
      throw const FormatException('Invalid university library host');
    }
    portal.addListener(_session);
    _generation = portal.generation;
  }

  final StudentPortal portal;
  final Uri base;
  final String vid;
  final String productId;
  final http.Client _client;
  int _generation = 0;
  bool _disposed = false;
  String? _token;
  Future<void>? _connecting;
  final Map<String, String> _cookies = {};
  static const _timeout = Duration(seconds: 25);

  String get _cookieHeader => _cookies.values.join('; ');

  void _rememberCookies(http.BaseResponse response) {
    final header = response.headers['set-cookie'];
    if (header == null) return;

    for (final cookie in header.split(RegExp(r',(?=\s*[^;,=\s]+\s*=)'))) {
      final pair = cookie.split(';').first.trim(),
          separator = cookie.indexOf('=');
      if (separator > 0) _cookies[pair.substring(0, pair.indexOf('='))] = pair;
    }
  }

  Map<String, dynamic> _services = {};
  String scope = 'MyInst_and_CI';
  String tab = 'Everything';
  Map<String, String> scopes = {
    'MyInst_and_CI': 'Everything',
    'MyInstitution': 'UCT collections',
    'CentralIndex': 'Articles and more',
    'Course_Reserves': 'Course reserves',
  };

  void _session() {
    if (_generation != portal.generation) {
      _generation = portal.generation;
      _token = null;
      _connecting = null;
      _cookies.clear();
      _services = {};
    }
  }

  void dispose() {
    _disposed = true;
    portal.removeListener(_session);
    _token = null;
    _connecting = null;
    _cookies.clear();
    _client.close();
  }

  Future<void> configuration() async {
    final data = object(
      await _get(
        '/primaws/rest/pub/configuration/vid/${Uri.encodeComponent(vid)}',
      ),
    );
    final available = object(data['scopes-context-map']);
    if (available.isNotEmpty) {
      scopes = {
        for (final id in available.keys)
          id: scopes[id] ?? id.replaceAll('_', ' '),
      };
      if (!scopes.containsKey(scope)) scope = scopes.keys.first;
    }
    final tabs = object(data['primo-view'])['available-tabs'];
    if (tabs is List && tabs.isNotEmpty) tab = scalar(tabs.first);
  }

  Future<dynamic> _get(
    String path, {
    Map<String, String>? query,
    String? token,
    Map<String, dynamic>? body,
  }) async {
    final epoch = portal.generation;
    if (_disposed) throw const LibraryConnectionRequired();
    final uri = base
        .resolve(path)
        .replace(queryParameters: {'vid': vid, 'lang': 'en', ...?query});
    if (uri.origin != base.origin) {
      throw const PortalException.of(
        Trouble.noAnswer,
        who: 'the library',
        detail: 'Leads to another host',
      );
    }

    final response = await sendBufferedRequest(
      _client,
      body == null ? 'GET' : 'POST',
      uri,
      timeout: _timeout,
      configure: (request) {
        request.headers.addAll({
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
          if (token != null && _cookies.isNotEmpty) 'Cookie': _cookieHeader,
        });
        if (body != null) {
          request.headers['Content-Type'] = 'application/json';
          request.body = jsonEncode(body);
        }
      },
    );
    if (_disposed || epoch != portal.generation) {
      throw const PortalException.of(Trouble.superseded, who: 'the library');
    }
    if (token != null) _rememberCookies(response);
    if (response.statusCode == 401 || response.statusCode == 403) {
      if (token != null && token == _token) _token = null;
      throw const LibraryConnectionRequired();
    }
    if (response.statusCode != 200) {
      throw PortalException.of(
        response.statusCode == 429 ? Trouble.busy : Trouble.noAnswer,
        who: 'the library',
        detail: 'Status ${response.statusCode}',
      );
    }

    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw const PortalException.of(
        Trouble.noAnswer,
        who: 'the library',
        detail: 'Not JSON',
      );
    }
  }

  Future<LibrarySearch> search(
    String text, {
    int offset = 0,
    String field = 'any',
    String sort = 'rank',
    String type = '',
    String? searchScope,
  }) async {
    if (!{'any', 'title', 'creator', 'sub', 'isbn', 'issn'}.contains(field)) {
      throw const PortalException.of(
        Trouble.noAnswer,
        who: 'the library',
        detail: 'Unknown search field',
      );
    }

    final query = text.replaceAll(RegExp(r'[,;]'), ' ').trim();
    if (query.isEmpty) return const LibrarySearch([], 0);

    final data = object(
      await _get(
        '/primaws/rest/pub/pnxs',
        query: {
          'q': '$field,contains,$query',
          'offset': '$offset',
          'limit': '20',
          'sort': sort,
          'scope': searchScope ?? scope,
          'tab': tab,
          if (type.isNotEmpty) 'qInclude': 'facet_rtype,exact,$type',
          'rtaLinks': 'true',
        },
      ),
    );
    if (data['docs'] is! List) {
      throw const PortalException.of(
        Trouble.noAnswer,
        who: 'the library',
        detail: 'No list of records',
      );
    }

    return LibrarySearch(
      records(data['docs']).map(LibraryRecord.fromJson).toList(),
      int.tryParse(scalar(object(data['info'])['total'])) ?? 0,
    );
  }

  Future<void> connect() {
    if (_disposed || !portal.authenticated) {
      return Future.error(
        const PortalException(
          'Sign in with UCT to see your library account.',
          requiresLogin: true,
        ),
      );
    }

    final existing = _connecting;
    if (existing != null) return existing;

    final epoch = portal.generation;
    late final Future<void> pending;
    pending = _connect(epoch).whenComplete(() {
      if (identical(_connecting, pending)) _connecting = null;
    });
    return _connecting = pending;
  }

  Future<void> _connect(int epoch) async {
    final authorization = await portal.productJson(
      '/cmauth/almaprimo/token',
      query: {'productInstanceId': productId},
      secondary: true,
    );
    _checkConnection(epoch);
    final delegated = scalar(authorization['token']);
    if (delegated.isEmpty) throw const LibraryConnectionRequired();

    var uri = base
        .resolve('/primaws/suprimaLogin')
        .replace(
          queryParameters: {
            'vid': vid,
            'campusm': 'true',
            'openembeddedbrowser': 'false',
            'target-url': base
                .resolve('/discovery/search')
                .replace(queryParameters: {'vid': vid})
                .toString(),
            'jwt': delegated,
          },
        );
    String? token;
    for (var i = 0; i < 5; i++) {
      if (uri.origin != base.origin) throw const LibraryConnectionRequired();
      final response = await sendBufferedRequest(
        _client,
        'GET',
        uri,
        timeout: _timeout,
        configure: (request) {
          if (_cookies.isNotEmpty) request.headers['Cookie'] = _cookieHeader;
        },
      );
      final location = response.headers['location'];
      _checkConnection(epoch);
      _rememberCookies(response);
      if (location == null) break;
      uri = uri.resolve(location);
      token = uri.queryParameters['jwt'];
      if (token != null && token.isNotEmpty) break;
      final loginId = uri.queryParameters['loginId'];
      if (loginId != null && loginId.isNotEmpty) {
        final cache = base
            .resolve(
              '/primaws/rest/pub/loginJwtCache/${Uri.encodeComponent(loginId)}',
            )
            .replace(queryParameters: {'vid': vid});
        final result = await sendBufferedRequest(
          _client,
          'GET',
          cache,
          timeout: _timeout,
          configure: (request) {
            if (_cookies.isNotEmpty) request.headers['Cookie'] = _cookieHeader;
          },
        );
        _checkConnection(epoch);
        _rememberCookies(result);
        if (result.statusCode != 200) throw const LibraryConnectionRequired();
        token = result.body.trim();
        if (token.startsWith('"')) {
          try {
            token = jsonDecode(token) as String;
          } catch (_) {
            throw const LibraryConnectionRequired();
          }
        }
        break;
      }
    }
    _checkConnection(epoch);
    if (token == null || token.isEmpty) throw const LibraryConnectionRequired();

    final services = object(
      await _get('/primaws/rest/priv/myaccount', token: token),
    );
    _checkConnection(epoch);
    _token = token;
    _services = services;
  }

  void _checkConnection(int epoch) {
    if (_disposed || epoch != portal.generation || !portal.authenticated) {
      throw const LibraryConnectionRequired();
    }
  }

  Future<Map<String, dynamic>> _accountRequest(
    String service,
    String fallback, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final epoch = portal.generation;
    if (_token == null || _connecting != null) await connect();
    _checkConnection(epoch);
    final token = _token;
    if (token == null) throw const LibraryConnectionRequired();

    final path = scalar(object(_services[service])['path']);
    return object(
      await _get(
        path.isEmpty ? '/primaws/rest/priv/myaccount/$fallback' : path,
        token: token,
        query: query,
        body: body,
      ),
    );
  }

  Future<Map<String, dynamic>> account(
    String area, {
    int offset = 1,
    bool history = false,
  }) async {
    if (!{'loans', 'requests', 'fines', 'blocks_messages'}.contains(area)) {
      throw const PortalException.of(
        Trouble.noAnswer,
        who: 'the library',
        detail: 'Unknown part of the account',
      );
    }
    final data = await _accountRequest(
      area,
      area,
      query: area == 'loans'
          ? {
              'offset': '$offset',
              'bulk': '20',
              'type': history ? 'history' : 'active',
            }
          : null,
    );
    return data['data'] is Map ? object(data['data']) : data;
  }

  Future<Map<String, dynamic>> renew(String id) async {
    final data = await _accountRequest(
      'renew_loan',
      'renew_loans',
      body: {'id': id},
    );
    return data['data'] is Map ? object(data['data']) : data;
  }

  Future<Map<String, dynamic>> renewAll() async {
    final data = await _accountRequest(
      'renew_all_loans',
      'renew_all_loans',
      body: {'lang': 'en'},
    );
    return data['data'] is Map ? object(data['data']) : data;
  }

  Future<Map<String, dynamic>> cancelRequest(String id, String type) =>
      _accountRequest(
        'cancel_requests',
        'cancel_requests',
        body: {'request_id': id, 'request_type': type},
      );
}
