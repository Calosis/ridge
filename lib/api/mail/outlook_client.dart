import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io' show HttpDate, HttpException, SocketException;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:http/http.dart' as http;

import '../../data/mail/mail_access.dart';
import '../../data/mail/mail_errors.dart';
import '../../data/mail/mail_models.dart';
import '../../data/mail/mail_writing.dart';
import '../portal/student_portal.dart';
import '../transport/reach.dart';
import '../transport/reading.dart';

export '../../data/mail/mail_access.dart';
export '../../data/mail/mail_errors.dart';
export '../../data/mail/mail_models.dart';

/// Reads and changes the signed-in student's own mailbox on Microsoft Graph.
///
/// CampusM cookies never leave the UCT host. The delegated mail token goes only
/// to `graph.microsoft.com`, redirects are not followed, and nothing from a
/// message is logged or written to disk. Every change is one the student asked
/// for with a tap. Sending is never repeated by itself.
class OutlookClient {
  OutlookClient({
    required this.portal,
    http.Client? client,
    this._now = DateTime.now,
    this._pause = Future<void>.delayed,
  }) : _client = client ?? keptBriefly(),
       _generation = portal.generation {
    portal.addListener(_sessionChanged);
  }

  final StudentPortal portal;
  final http.Client _client;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _pause;
  String? _token;
  DateTime? _expires;
  bool _closed = false;
  int _generation;
  Future<String>? _resolvingToken;
  final _access = ValueNotifier(MailAccess.unknown);
  final _turns = _Turns(4);

  /// Outlook asked for no requests before this moment.
  DateTime? _busyUntil;

  /// Outlook gives a message a new id when it moves. The rest of the app keeps
  /// the first one it saw, and these translate.
  final _currentIds = <String, String>{};
  final _firstIds = <String, String>{};

  /// What may be offered. Unknown until a request needed a token.
  ValueListenable<MailAccess> get access => _access;

  void _sessionChanged() {
    if (_generation != portal.generation) {
      _generation = portal.generation;
      _token = null;
      _expires = null;
      _resolvingToken = null;
      _busyUntil = null;
      _currentIds.clear();
      _firstIds.clear();
      _access.value = MailAccess.unknown;
    }
  }

  /// Uses a connection the student has just made. What was refused before may
  /// be allowed now.
  void useAuthorization(Map<String, dynamic> value) =>
      _useAuthorization(value, refused: const {});

  void _useAuthorization(
    Map<String, dynamic> value, {
    required Set<MailPermission> refused,
  }) {
    if (!portal.authenticated || _closed) {
      throw const PortalException(
        'Sign in with UCT to see your mail.',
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
    _access.value = MailAccess(
      scopes: MailAccess.ofToken(token).scopes,
      refused: refused,
    );
  }

  Future<String> _accessToken() async {
    if (_closed || !portal.authenticated) {
      throw const PortalException(
        'Sign in with UCT to see your mail.',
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
      throw const PortalException.of(
        Trouble.superseded,
        who: 'Outlook',
        requiresLogin: true,
      );
    }

    _useAuthorization(value, refused: _access.value.refused);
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
      throw const PortalException.of(
        Trouble.noAnswer,
        who: 'Outlook',
        detail: 'A link that leads out of the mailbox',
      );
    }

    return uri;
  }

  Future<Map<String, dynamic>> _get(
    Uri address, {
    bool html = false,
    bool item = false,
  }) async => _object(await _request('GET', address, html: html, item: item));

  static Map<String, dynamic> _object(http.Response response) {
    try {
      final value = jsonDecode(utf8.decode(response.bodyBytes));
      if (value is Map<String, dynamic>) return value;
    } on FormatException {
      /* Mail contents are never logged. */
    }
    throw const PortalException.of(
      Trouble.noAnswer,
      who: 'Outlook',
      detail: 'Not a JSON object',
    );
  }

  /// The one way out to Microsoft.
  ///
  /// [needs] is the permission a change relies on. [once] is for sending: the
  /// request leaves at most one time, and anything but a clear answer becomes
  /// [MailOutcomeUnknown]. [item] means the address names one message, so a 404
  /// says that it has gone. [quotes] asks for campus time where Outlook writes
  /// when the original was sent, which is UTC otherwise.
  Future<http.Response> _request(
    String method,
    Uri address, {
    Object? body,
    bool html = false,
    bool binary = false,
    bool item = false,
    bool once = false,
    bool quotes = false,
    Set<int> accept = const {200},
    MailPermission? needs,
    int maxBytes = 16 * 1024 * 1024,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    final uri = checkedLink(address.toString());
    final payload = body == null ? null : utf8.encode(jsonEncode(body));
    if (payload != null && payload.length > MailLimits.request) {
      throw const PortalException(
        'This is too big to send from Ridge. Send it in Outlook instead.',
        who: 'Outlook',
      );
    }
    final generation = portal.generation;
    void sameAccount() {
      if (_closed || generation != portal.generation || !portal.authenticated) {
        throw const PortalException.of(
          Trouble.superseded,
          who: 'Outlook',
          requiresLogin: true,
        );
      }
    }

    var refreshed = false;
    for (var tries = 0; ; tries++) {
      await _whenFree();
      final (token, response) = await _turns.run(() async {
        // Waiting for a turn can take a while, so the account is checked last.
        final token = await _accessToken();
        sameAccount();
        final request = http.Request(method, uri)..followRedirects = false;
        request.headers.addAll({
          'Authorization': 'Bearer $token',
          'Accept': binary ? '*/*' : 'application/json',
          'Prefer':
              'outlook.body-content-type="${html ? 'html' : 'text'}"'
              '${quotes ? ', outlook.timezone="South Africa Standard Time"' : ''}',
          if (payload != null || quotes) 'Content-Type': 'application/json',
        });
        if (payload != null) request.bodyBytes = payload;
        return (
          token,
          await _answer(
            request,
            once: once,
            accept: accept,
            maxBytes: maxBytes,
            timeout: timeout,
          ),
        );
      });
      final status = response.statusCode;
      if (once) {
        // What became of it does not depend on who is signed in by now.
        if (accept.contains(status)) return response;
        if (status >= 500 || status == 408 || status < 400) {
          throw const MailOutcomeUnknown();
        }
      }
      sameAccount();
      if (accept.contains(status)) return response;

      if (status == 401) {
        if (_token == token) {
          _token = null;
          _expires = null;
        }
        // Nothing was done with a request that was not let in.
        if (!refreshed) {
          refreshed = true;
          continue;
        }
        throw const MailConnectionRequired(
          'Your Outlook sign-in ended. Sign in again to see your mail.',
        );
      }
      if (status == 403) {
        if (needs != null) {
          _access.value = _access.value.refuse(needs);
          throw MailNotAllowed(needs);
        }
        throw const MailConnectionRequired(
          'Outlook doesn’t let Ridge see this mailbox. Sign in again, or open '
          'Outlook.',
        );
      }
      if (status == 429 || status == 503) {
        final wait = _retryAfter(response.headers['retry-after']);
        if (status == 429 || wait != null) {
          _busyUntil = _now().add(wait ?? const Duration(seconds: 5));
          if (!once && wait != null && wait <= _patience && tries < 3) continue;
          throw MailBusy(wait);
        }
      }
      if (status == 404 && (item || needs != null)) throw const MailGone();
      if (needs != null) {
        throw PortalException(_refusal(response, once), who: 'Outlook');
      }
      throw PortalException.of(
        Trouble.noAnswer,
        who: 'Outlook',
        detail: 'Status $status',
      );
    }
  }

  Future<http.Response> _answer(
    http.Request request, {
    required bool once,
    required Set<int> accept,
    required int maxBytes,
    required Duration timeout,
  }) async {
    var late = false;
    try {
      return await (() async {
        // What only reads is asked again when the connection breaks off.
        final response = request.method == 'GET'
            ? await readAgain(
                () => _client.send(_copy(request)),
                stopped: () => _closed || late,
              )
            : await _client.send(request);
        Reach.instance.answered(request.url.host, response.statusCode);
        if (once && accept.contains(response.statusCode)) {
          // It has been sent. Losing the rest of the reply changes nothing.
          response.stream.drain<void>().ignore();
          return http.Response.bytes(const [], response.statusCode);
        }
        return _boundedResponse(
          response,
          maxBytes,
          partial: request.method != 'GET',
        );
      })().timeout(timeout);
    } on TimeoutException catch (error) {
      late = true;
      Reach.instance.failed(request.url.host, error);
      if (once) throw const MailOutcomeUnknown();
      if (request.method != 'GET') throw const MailNoAnswer();
      throw const PortalException.of(
        Trouble.noAnswer,
        who: 'Outlook',
        detail: 'Timeout',
      );
    } on http.ClientException catch (error) {
      Reach.instance.failed(request.url.host, error);
      if (once && !_neverLeft(error)) throw const MailOutcomeUnknown();
      throw const PortalException.of(Trouble.offline, who: 'Outlook');
    } on HttpException {
      if (once) throw const MailOutcomeUnknown();
      throw const PortalException.of(Trouble.offline, who: 'Outlook');
    }
  }

  /// A request can be sent only once.
  static http.Request _copy(http.Request request) =>
      http.Request(request.method, request.url)
        ..followRedirects = false
        ..headers.addAll(request.headers);

  /// The connection was never made, so nothing can have been sent.
  static bool _neverLeft(http.ClientException error) =>
      error is SocketException &&
      RegExp(
        'failed host lookup|connection refused|network is unreachable|no route to host',
        caseSensitive: false,
      ).hasMatch(
        '${error.message} ${(error as SocketException).osError ?? ''}',
      );

  static String _refusal(http.Response response, bool sending) {
    var code = '';
    try {
      final value = jsonDecode(utf8.decode(response.bodyBytes));
      final error = value is Map ? value['error'] : null;
      if (error is Map) code = error['code']?.toString() ?? '';
    } on FormatException {
      /* Only the status is known. */
    }
    if (code == 'ErrorInvalidRecipients') {
      return 'Outlook doesn’t know one of these addresses. Check them, then try again.';
    }
    if (response.statusCode == 413 || code == 'ErrorMessageSizeExceeded') {
      return 'This is too big for your mailbox. Take a file off, then try again.';
    }
    return sending
        ? 'Not sent. Outlook didn’t accept this message.'
        : 'Not saved. Outlook didn’t accept that change.';
  }

  /// How long a request may wait by itself before the student is told.
  static const _patience = Duration(seconds: 10);

  Future<void> _whenFree() async {
    final until = _busyUntil;
    if (until == null) return;
    final wait = until.difference(_now());
    if (wait <= Duration.zero) {
      _busyUntil = null;
    } else if (wait > _patience) {
      throw MailBusy(wait);
    } else {
      await _pause(wait);
    }
  }

  Duration? _retryAfter(String? value) {
    if (value == null) return null;
    final seconds = int.tryParse(value.trim());
    if (seconds != null) return Duration(seconds: seconds.clamp(0, 86400));
    try {
      final wait = HttpDate.parse(value).difference(_now());
      return wait.isNegative ? Duration.zero : wait;
    } on HttpException {
      return null;
    } on FormatException {
      return null;
    }
  }

  static Future<http.Response> _boundedResponse(
    http.StreamedResponse response,
    int limit, {
    bool partial = false,
  }) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (builder.length + chunk.length > limit) {
        // The change was made. Its description does not have to be complete.
        if (partial) break;
        throw const PortalException(
          'This file is too big for Ridge. Open it in Outlook instead.',
          who: 'Outlook',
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

  /// The id Outlook uses now for a message the app knows as [id].
  String _id(String id, [String failure = 'Couldn’t change this message.']) {
    if (id.isEmpty || id == '.' || id == '..') throw PortalException(failure);
    return _currentIds[id] ?? id;
  }

  MailMessage _message(Map<String, dynamic> value) => MailMessage.fromJson({
    ...value,
    'id': ?_firstIds[value['id']] ?? value['id'],
  });

  Future<MailboxIdentity> identity() async => MailboxIdentity.fromJson(
    await _get(
      graphUri([], query: {r'$select': 'displayName,mail,userPrincipalName'}),
    ),
  );

  static const _folderFields =
      'id,displayName,unreadItemCount,totalItemCount,childFolderCount';

  Future<List<MailFolder>> folders() => _folderList(['mailFolders']);

  /// How many messages in the inbox are unread, or null when Outlook does not
  /// say.
  Future<int?> unreadInInbox() async {
    final value = await _get(
      graphUri(
        ['mailFolders', MailFolderKind.inbox.wellKnown],
        query: {r'$select': 'unreadItemCount'},
      ),
    );
    return switch (value['unreadItemCount']) {
      final num unread when unread >= 0 => unread.toInt(),
      _ => null,
    };
  }

  Future<List<MailFolder>> _folderList(List<String> path) async {
    final folders = <MailFolder>[];
    final visited = <String>{};
    Uri? next = graphUri(
      path,
      query: {r'$top': '100', r'$select': _folderFields},
    );
    while (next != null) {
      if (visited.length >= 20 || !visited.add(next.toString())) {
        throw const PortalException.of(
          Trouble.noAnswer,
          who: 'Outlook',
          detail: 'The folder list does not end',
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

  /// Every folder with the ones inside it, each after its parent.
  ///
  /// For choosing where to move something. It asks once per folder that has
  /// others inside, so it is not for every refresh.
  Future<List<MailFolder>> folderTree() async {
    var requests = 0;
    Future<List<MailFolder>> inside(List<MailFolder> level, int depth) async {
      final tree = <MailFolder>[];
      for (final folder in level) {
        tree.add(folder.copyWith(depth: depth));
        if (folder.children == 0 || depth >= 4 || requests >= 30) continue;
        requests++;
        tree.addAll(
          await inside(
            await _folderList(['mailFolders', folder.id, 'childFolders']),
            depth + 1,
          ),
        );
      }
      return tree;
    }

    return inside(await folders(), 0);
  }

  /// The id of the folder with this role, or null when there is none.
  Future<String?> folderId(MailFolderKind kind) async {
    if (kind == MailFolderKind.other) return null;
    try {
      final value = await _get(
        graphUri(['mailFolders', kind.wellKnown], query: {r'$select': 'id'}),
        item: true,
      );
      return value['id'] is String ? value['id'] as String : null;
    } on MailGone {
      return null;
    }
  }

  static List<Map<String, dynamic>> _items(Map<String, dynamic> value) {
    final rows = value['value'];
    if (rows is! List || rows.any((r) => r is! Map)) {
      throw const PortalException.of(
        Trouble.noAnswer,
        who: 'Outlook',
        detail: 'Not a list of items',
      );
    }

    return rows.map((r) => Map<String, dynamic>.from(r as Map)).toList();
  }

  static const _rowFields =
      'id,subject,from,sender,toRecipients,receivedDateTime,sentDateTime,isRead,isDraft,bodyPreview,hasAttachments,webLink,flag,conversationId,parentFolderId';
  static const _messageFields = '$_rowFields,ccRecipients,replyTo,body';

  Future<MailPage> messages({
    String? folder = 'inbox',
    String search = '',
    String? nextLink,
    MailFilter filter = MailFilter.all,
  }) async {
    final query = <String, String>{r'$top': '25', r'$select': _rowFields};
    final term = search.trim();
    if (term.isEmpty) {
      query[r'$orderby'] = 'receivedDateTime desc';
      if (filter.condition case final condition?) {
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
      throw const PortalException.of(
        Trouble.noAnswer,
        who: 'Outlook',
        detail: 'Next link is not text',
      );
    }
    if (next is String) checkedLink(next);
    return MailPage(
      _items(value)
          .map(_message)
          // Graph does not combine a search with a filter.
          .where((m) => term.isEmpty || filter.matches(m))
          .toList(),
      next as String?,
    );
  }

  Future<MailMessage> message(String id) async {
    final current = _id(id, 'Couldn’t open this message.');
    return _message(
      await _get(
        graphUri(
          ['messages', current],
          query: {r'$select': '$_messageFields,bccRecipients'},
        ),
        html: true,
        item: true,
      ),
    );
  }

  /// The messages of one conversation, oldest first, wherever they are now.
  Future<List<MailMessage>> conversation(String conversationId) async {
    if (conversationId.isEmpty) return const [];

    final value = await _get(
      graphUri(
        ['messages'],
        query: {
          r'$top': '50',
          r'$select': _messageFields,
          // Sorted here: with $orderby Graph calls this filter inefficient.
          r'$filter':
              "conversationId eq '${conversationId.replaceAll("'", "''")}'",
        },
      ),
      html: true,
    );
    final messages = _items(value)
        .map(_message)
        .where((message) => !message.isDraft)
        .toList();
    DateTime at(MailMessage message) =>
        message.sent ??
        message.received ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return messages..sort((a, b) => at(a).compareTo(at(b)));
  }

  /// The newest messages in Sent Items, to see whether one has left.
  Future<List<MailMessage>> sentItems() async => _items(
    await _get(
      graphUri(
        ['mailFolders', MailFolderKind.sent.wellKnown, 'messages'],
        query: {
          r'$top': '15',
          r'$select': _rowFields,
          r'$orderby': 'sentDateTime desc',
        },
      ),
    ),
  ).map(_message).toList();

  Future<List<MailAttachment>> attachmentsFor(String messageId) async {
    final rows = <MailAttachment>[];
    Uri? next = graphUri(
      [
        'messages',
        _id(messageId, 'Couldn’t open this message.'),
        'attachments',
      ],
      query: {r'$select': 'id,name,contentType,size,isInline', r'$top': '100'},
    );
    final visited = <String>{};
    while (next != null) {
      if (visited.length >= 20 || !visited.add(next.toString())) {
        throw const PortalException.of(
          Trouble.noAnswer,
          who: 'Outlook',
          detail: 'The attachment list does not end',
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
      throw const PortalException('Couldn’t load this picture.');
    }

    final value = await _get(
      graphUri(['messages', _id(messageId), 'attachments', attachment.id]),
    );
    final data = value['contentBytes'];
    if (data is! String) {
      throw const PortalException('Couldn’t load this picture.');
    }

    try {
      return InlineMailImage(
        value['contentId']?.toString() ?? '',
        attachment.contentType,
        base64Decode(data),
      );
    } on FormatException {
      throw const PortalException('Couldn’t load this picture.');
    }
  }

  Future<Uint8List> attachmentBytes(
    String messageId,
    MailAttachment attachment,
  ) async {
    if (attachment.size > MailAttachment.maxBytes) {
      throw const PortalException(
        'This file is too big for Ridge. Open it in Outlook instead.',
        who: 'Outlook',
      );
    }
    if (!attachment.downloadable) {
      throw const PortalException(
        'This file is kept online, not in the message. Open it in Outlook.',
        who: 'Outlook',
      );
    }

    final response = await _request(
      'GET',
      graphUri([
        'messages',
        _id(messageId),
        'attachments',
        attachment.id,
        r'$value',
      ]),
      binary: true,
      maxBytes: MailAttachment.maxBytes,
    );
    return response.bodyBytes;
  }

  Future<void> _change(String id, Map<String, dynamic> changes) => _request(
    'PATCH',
    graphUri(['messages', _id(id)]),
    body: changes,
    needs: MailPermission.readWrite,
  );

  Future<void> setRead(String id, bool read) => _change(id, {'isRead': read});

  Future<void> setFlagged(String id, bool flagged) => _change(id, {
    'flag': {'flagStatus': flagged ? 'flagged' : 'notFlagged'},
  });

  /// Moves a message to a folder id or a [MailFolderKind.wellKnown] name.
  ///
  /// Returns the id of the folder it is in now. Deleting is a move to Deleted
  /// Items: Ridge has no request that removes a message for good.
  Future<String> move(String id, String folder) async {
    if (folder.isEmpty) {
      throw const PortalException('Choose a folder first.');
    }

    final response = await _request(
      'POST',
      graphUri(['messages', _id(id), 'move']),
      body: {'destinationId': folder},
      needs: MailPermission.readWrite,
      accept: const {201, 200},
    );
    try {
      final value = _object(response);
      final moved = value['id'];
      if (moved is String && moved.isNotEmpty) {
        _firstIds.remove(_currentIds[id]);
        _currentIds[id] = moved;
        _firstIds[moved] = id;
      }
      if (value['parentFolderId'] case final String now when now.isNotEmpty) {
        return now;
      }
    } on PortalException {
      /* It moved. A refresh finds it under its new id. */
    }
    return folder;
  }

  Future<String> delete(String id) =>
      move(id, MailFolderKind.deleted.wellKnown);

  /// Saves a new message in Drafts.
  Future<MailMessage> createDraft(Map<String, dynamic> message) async =>
      _message(
        _object(
          await _request(
            'POST',
            graphUri(['messages']),
            body: message,
            html: true,
            needs: MailPermission.readWrite,
            accept: const {201, 200},
          ),
        ),
      );

  /// Has Outlook start an answer in Drafts, with the original quoted in it.
  Future<MailMessage> createReply(String id, MailReplyKind kind) async =>
      _message(
        _object(
          await _request(
            'POST',
            graphUri(['messages', _id(id), kind.draftAction]),
            html: true,
            quotes: true,
            needs: MailPermission.readWrite,
            accept: const {201, 200},
          ),
        ),
      );

  Future<void> updateDraft(String id, Map<String, dynamic> message) =>
      _change(id, message);

  static Map<String, dynamic> fileJson(
    String name,
    String contentType,
    Uint8List bytes,
  ) => {
    '@odata.type': '#microsoft.graph.fileAttachment',
    'name': name,
    'contentType': contentType,
    'contentBytes': base64Encode(bytes),
  };

  /// Adds one file to a draft. See [MailLimits.file].
  Future<MailAttachment> attach(
    String draftId,
    String name,
    String contentType,
    Uint8List bytes,
  ) async => MailAttachment.fromJson(
    _object(
      await _request(
        'POST',
        graphUri(['messages', _id(draftId), 'attachments']),
        body: fileJson(name, contentType, bytes),
        needs: MailPermission.readWrite,
        accept: const {201, 200},
        timeout: const Duration(minutes: 3),
      ),
    ),
  );

  /// Takes a file off a draft.
  Future<void> detach(String draftId, String attachmentId) => _request(
    'DELETE',
    graphUri([
      'messages',
      _id(draftId),
      'attachments',
      _id(attachmentId, 'Couldn’t take this file off.'),
    ]),
    needs: MailPermission.readWrite,
    accept: const {204, 200},
  );

  /// Sends a saved draft. Asks Outlook exactly once.
  Future<void> sendDraft(String id) => _request(
    'POST',
    graphUri(['messages', _id(id), 'send']),
    needs: MailPermission.send,
    accept: const {202},
    once: true,
    timeout: const Duration(seconds: 60),
  );

  /// Sends a message that was never saved. Asks Outlook exactly once.
  Future<void> sendMail(Map<String, dynamic> message) => _request(
    'POST',
    graphUri(['sendMail']),
    body: {'message': message},
    needs: MailPermission.send,
    accept: const {202},
    once: true,
    timeout: const Duration(minutes: 3),
  );

  /// Answers without a saved draft, in the same conversation. Asks Outlook
  /// exactly once.
  Future<void> sendReply(
    String id,
    MailReplyKind kind,
    Map<String, dynamic> message,
  ) => _request(
    'POST',
    graphUri(['messages', _id(id), kind.sendAction]),
    body: {'message': message},
    needs: MailPermission.send,
    accept: const {202},
    once: true,
    timeout: const Duration(minutes: 3),
  );

  void close() {
    if (_closed) return;

    _closed = true;
    _token = null;
    _expires = null;
    portal.removeListener(_sessionChanged);
    _client.close();
  }
}

/// Outlook allows four requests at a time for one mailbox. The others wait.
class _Turns {
  _Turns(this._free);

  int _free;
  final _waiting = Queue<Completer<void>>();

  Future<T> run<T>(Future<T> Function() work) async {
    if (_free > 0) {
      _free--;
    } else {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    try {
      return await work();
    } finally {
      if (_waiting.isEmpty) {
        _free++;
      } else {
        _waiting.removeFirst().complete();
      }
    }
  }
}
