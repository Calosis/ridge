import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../data/mail/mail_models.dart';
import '../portal/student_portal.dart';

export '../../data/mail/mail_models.dart';

/// Graph mail client with an explicit mark-as-read action. CampusM cookies never leave the UCT host; the delegated
/// mail token is sent exclusively to the signed-in mailbox on Microsoft Graph.
class OutlookClient {
  OutlookClient({required this.portal, http.Client? client})
    : _client = client ?? http.Client(),
      _generation = portal.generation {
    portal.addListener(_sessionChanged);
  }

  final StudentPortal portal;
  final http.Client _client;
  String? _token;
  DateTime? _expires;
  bool _closed = false;
  int _generation;
  Future<String>? _resolvingToken;

  void _sessionChanged() {
    if (_generation != portal.generation) {
      _generation = portal.generation;
      _token = null;
      _expires = null;
      _resolvingToken = null;
    }
  }

  void useAuthorization(Map<String, dynamic> value) {
    if (!portal.authenticated || _closed) {
      throw const PortalException(
        'Sign in to UCT to view your mailbox.',
        requiresLogin: true,
      );
    }

    final token = value['access_token'];
    if (token is! String || token.isEmpty) throw const MailConnectionRequired();

    _token = token;
    final exp = int.tryParse('${value['expires_on'] ?? ''}');
    final duration = int.tryParse('${value['expires_in'] ?? ''}');
    _expires = exp != null
        ? DateTime.fromMillisecondsSinceEpoch(exp * 1000, isUtc: true)
        : DateTime.now().toUtc().add(Duration(seconds: duration ?? 300));
  }

  Future<String> _accessToken() async {
    if (_closed || !portal.authenticated) {
      throw const PortalException(
        'Sign in to UCT to view your mailbox.',
        requiresLogin: true,
      );
    }
    if (_token != null &&
        _expires != null &&
        _expires!.isAfter(
          DateTime.now().toUtc().add(const Duration(seconds: 60)),
        )) {
      return _token!;
    }
    if (_resolvingToken != null) return _resolvingToken!;

    late Future<String> pending;
    pending = _resolveToken().whenComplete(() {
      if (identical(_resolvingToken, pending)) _resolvingToken = null;
    });
    _resolvingToken = pending;
    return pending;
  }

  Future<String> _resolveToken() async {
    final generation = portal.generation;
    final value = await portal.outlookAuthorization();
    if (_closed || generation != portal.generation || !portal.authenticated) {
      throw const PortalException(
        'Your UCT account changed. Load your mailbox again.',
        requiresLogin: true,
      );
    }

    useAuthorization(value);
    return _token!;
  }

  static Uri graphUri(List<String> path, {Map<String, String>? query}) => Uri(
    scheme: 'https',
    host: 'graph.microsoft.com',
    pathSegments: ['v1.0', 'me', ...path],
    queryParameters: query,
  );

  static Uri checkedLink(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'graph.microsoft.com' ||
        uri.port != 443 ||
        uri.userInfo.isNotEmpty ||
        uri.fragment.isNotEmpty ||
        !(uri.path == '/v1.0/me' || uri.path.startsWith('/v1.0/me/')) ||
        uri.pathSegments.any((s) => s == '..' || s == '.')) {
      throw const PortalException(
        'Outlook returned an unrecognised mailbox link.',
      );
    }

    return uri;
  }

  Future<Map<String, dynamic>> _get(
    Uri address, {
    bool markRead = false,
    bool html = false,
  }) async {
    final response = await _request(address, markRead: markRead, html: html);
    try {
      final value = jsonDecode(utf8.decode(response.bodyBytes));
      if (value is Map<String, dynamic>) return value;
    } on FormatException {
      /* Mail contents are never logged. */
    }
    throw const PortalException('Outlook returned an unexpected response.');
  }

  Future<http.Response> _request(
    Uri address, {
    bool retried = false,
    bool markRead = false,
    bool html = false,
    bool binary = false,
    Map<String, dynamic>? changes,
    int maxBytes = 16 * 1024 * 1024,
  }) async {
    final uri = checkedLink(address.toString());
    final generation = portal.generation;
    final token = await _accessToken();
    if (_closed || generation != portal.generation || !portal.authenticated) {
      throw const PortalException(
        'Your UCT account changed.',
        requiresLogin: true,
      );
    }

    final request = http.Request(
      markRead || changes != null ? 'PATCH' : 'GET',
      uri,
    )..followRedirects = false;
    request.headers.addAll({
      'Authorization': 'Bearer $token',
      'Accept': binary ? '*/*' : 'application/json',
      'Prefer': 'outlook.body-content-type="${html ? 'html' : 'text'}"',
    });
    if (markRead || changes != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(changes ?? {'isRead': true});
    }
    late http.Response response;
    try {
      response = await (() async => _boundedResponse(
        await _client.send(request),
        maxBytes,
      ))().timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw const PortalException(
        'Outlook took too long to respond. Please retry.',
      );
    } on http.ClientException {
      throw const PortalException(
        'Could not connect to Outlook. Please check your connection.',
      );
    }
    if (_closed || generation != portal.generation || !portal.authenticated) {
      throw const PortalException(
        'Your UCT account changed. Load your mailbox again.',
        requiresLogin: true,
      );
    }
    if (response.statusCode == 401) {
      if (_token == token) {
        _token = null;
        _expires = null;
      }
      if (!retried) {
        return _request(
          uri,
          retried: true,
          markRead: markRead,
          html: html,
          binary: binary,
          changes: changes,
          maxBytes: maxBytes,
        );
      }
      throw const MailConnectionRequired(
        'Your Outlook connection has expired. Reconnect with your UCT Microsoft account.',
      );
    }
    if (response.statusCode == 403) {
      throw const MailConnectionRequired(
        'Microsoft has not allowed mailbox access for this connection. Reconnect Outlook, or use Outlook web.',
      );
    }
    if (response.statusCode == 429) {
      throw const PortalException(
        'Outlook is busy. Wait a moment before refreshing.',
      );
    }
    if (response.statusCode != 200) {
      throw const PortalException(
        'Outlook could not load this mailbox. Please retry or use Outlook web.',
      );
    }

    return response;
  }

  static Future<http.Response> _boundedResponse(
    http.StreamedResponse response,
    int limit,
  ) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (builder.length + chunk.length > limit) {
        throw const PortalException(
          'This file is too large for the in-app reader. Open Outlook web to download it.',
        );
      }
      builder.add(chunk);
    }
    return http.Response.bytes(
      builder.takeBytes(),
      response.statusCode,
      headers: response.headers,
    );
  }

  Future<MailboxIdentity> identity() async => MailboxIdentity.fromJson(
    await _get(
      graphUri([], query: {r'$select': 'displayName,mail,userPrincipalName'}),
    ),
  );

  Future<List<MailFolder>> folders() async {
    final folders = <MailFolder>[];
    final visited = <String>{};
    Uri? next = graphUri(
      ['mailFolders'],
      query: {
        r'$top': '100',
        r'$select': 'id,displayName,unreadItemCount,totalItemCount',
      },
    );
    while (next != null) {
      if (visited.length >= 20 || !visited.add(next.toString())) {
        throw const PortalException(
          'The Outlook folder list could not be completed. Use All mail or Outlook web.',
        );
      }
      final value = await _get(next);
      final rows = _items(value);
      folders.addAll(rows.map(MailFolder.fromJson));
      next = value['@odata.nextLink'] is String
          ? checkedLink(value['@odata.nextLink'] as String)
          : null;
    }
    return folders;
  }

  static List<Map<String, dynamic>> _items(Map<String, dynamic> value) {
    final rows = value['value'];
    if (rows is! List || rows.any((r) => r is! Map)) {
      throw const PortalException(
        'Outlook returned an unexpected message list.',
      );
    }

    return rows.map((r) => Map<String, dynamic>.from(r as Map)).toList();
  }

  Future<MailPage> messages({
    String? folder = 'inbox',
    String search = '',
    String? nextLink,
    MailFilter filter = MailFilter.all,
  }) async {
    final query = <String, String>{
      r'$top': '25',
      r'$select': 'id,subject,from,sender,receivedDateTime,isRead,bodyPreview,hasAttachments,webLink,flag',
    };
    final term = search.trim();
    if (term.isEmpty) {
      query[r'$orderby'] = 'receivedDateTime desc';
      if (filter != MailFilter.all) {
        final condition = filter == MailFilter.unread
            ? 'isRead eq false'
            : "flag/flagStatus eq 'flagged'";
        query[r'$filter'] =
            'receivedDateTime ge 1900-01-01T00:00:00Z and $condition';
      }
    } else {
      query[r'$search'] =
          '"${term.replaceAll('\\', '\\\\').replaceAll('"', '\\"')}"';
    }
    final uri = nextLink != null
        ? checkedLink(nextLink)
        : graphUri(
            folder == null ? ['messages'] : ['mailFolders', folder, 'messages'],
            query: query,
          );
    final value = await _get(uri);
    final next = value['@odata.nextLink'];
    if (next != null && next is! String) {
      throw const PortalException('Outlook returned an invalid next page.');
    }
    if (next is String) checkedLink(next);
    return MailPage(
      _items(value)
          .map(MailMessage.fromJson)
          .where(
            (m) =>
                term.isEmpty ||
                switch (filter) {
                  MailFilter.all => true,
                  MailFilter.unread => !m.isRead,
                  MailFilter.flagged => m.isFlagged,
                },
          )
          .toList(),
      next as String?,
    );
  }

  Future<MailMessage> message(String id) async {
    if (id.isEmpty || id == '.' || id == '..') {
      throw const PortalException('This message could not be opened.');
    }

    return MailMessage.fromJson(
      await _get(
        graphUri(
          ['messages', id],
          query: {
            r'$select': 'id,subject,from,sender,receivedDateTime,isRead,bodyPreview,body,hasAttachments,webLink,flag',
          },
        ),
        html: true,
      ),
    );
  }

  Future<List<MailAttachment>> attachmentsFor(String messageId) async {
    final rows = <MailAttachment>[];
    Uri? next = graphUri(
      ['messages', messageId, 'attachments'],
      query: {r'$select': 'id,name,contentType,size,isInline', r'$top': '100'},
    );
    final visited = <String>{};
    while (next != null) {
      if (visited.length >= 20 || !visited.add(next.toString())) {
        throw const PortalException(
          'The attachment list could not be completed. Retry or use Outlook web.',
        );
      }
      final value = await _get(next);
      rows.addAll(_items(value).map(MailAttachment.fromJson));
      next = value['@odata.nextLink'] is String
          ? checkedLink(value['@odata.nextLink'] as String)
          : null;
    }
    return rows;
  }

  Future<InlineMailImage> inlineImage(
    String messageId,
    MailAttachment attachment,
  ) async {
    if (!attachment.isFile ||
        !attachment.isInline ||
        attachment.size > 5 * 1024 * 1024) {
      throw const PortalException('Inline image could not be loaded.');
    }

    final value = await _get(
      graphUri(['messages', messageId, 'attachments', attachment.id]),
    );
    final data = value['contentBytes'];
    if (data is! String) {
      throw const PortalException('Inline image could not be loaded.');
    }

    try {
      return InlineMailImage(
        value['contentId']?.toString() ?? '',
        attachment.contentType,
        base64Decode(data),
      );
    } on FormatException {
      throw const PortalException('Inline image could not be loaded.');
    }
  }

  Future<Uint8List> attachmentBytes(
    String messageId,
    MailAttachment attachment,
  ) async {
    if (!attachment.downloadable) {
      throw const PortalException(
        'Open Outlook web to access this cloud attachment.',
      );
    }
    if (attachment.size > 50 * 1024 * 1024) {
      throw const PortalException(
        'Open Outlook web to download attachments larger than 50 MB.',
      );
    }

    final response = await _request(
      graphUri([
        'messages',
        messageId,
        'attachments',
        attachment.id,
        r'$value',
      ]),
      binary: true,
      maxBytes: 50 * 1024 * 1024,
    );
    return response.bodyBytes;
  }

  Future<void> markRead(String id) async {
    if (id.isEmpty || id == '.' || id == '..') {
      throw const PortalException('This message could not be updated.');
    }

    await _get(graphUri(['messages', id]), markRead: true);
  }

  Future<void> setFlagged(String id, bool flagged) async {
    if (id.isEmpty || id == '.' || id == '..') {
      throw const PortalException('This message could not be updated.');
    }

    await _request(
      graphUri(['messages', id]),
      changes: {
        'flag': {'flagStatus': flagged ? 'flagged' : 'notFlagged'},
      },
    );
  }

  void close() {
    if (_closed) return;

    _closed = true;
    _token = null;
    _expires = null;
    portal.removeListener(_sessionChanged);
    _client.close();
  }
}
