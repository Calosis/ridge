import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/mail/outlook_client.dart';
import 'package:ridge/api/portal/student_portal.dart';

http.Response mailJson(
  Object? value, [
  int status = 200,
  Map<String, String> headers = const {},
]) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json; charset=utf-8', ...headers},
);

/// A token that says what it allows, signed by nobody.
String mailToken(String? scopes, {int number = 1}) {
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return [
    part({'alg': 'none'}),
    part({'scp': ?scopes, 'n': number}),
    'synthetic',
  ].join('.');
}

const mailAll = 'Mail.ReadWrite Mail.Send User.Read';

Map<String, dynamic> mailPerson(String name, String address) => {
  'emailAddress': {'name': name, 'address': address},
};

/// A synthetic Outlook mailbox behind the real client, which remembers every
/// request that reached it.
class FakeMailbox {
  FakeMailbox({this.scopes = mailAll});

  /// Who UCT says is signed in.
  int person = 123;

  /// What the token says. Null for a token without the claim.
  String? scopes;

  /// Answers before the mailbox does, when it returns something.
  FutureOr<http.Response?> Function(http.Request request)? intercept;

  final requests = <http.Request>[];
  final waits = <Duration>[];
  final messages = <String, Map<String, dynamic>>{};
  final files = <String, List<Map<String, dynamic>>>{};
  final folders = <String, String>{
    'inbox': 'Inbox',
    'drafts': 'Drafts',
    'sentitems': 'Sent Items',
    'archive': 'Archive',
    'deleteditems': 'Deleted Items',
    'junkemail': 'Junk Email',
    'courses': 'Courses',
  };
  var now = DateTime.utc(2026, 10, 14, 8);
  int _ids = 0;
  int _tokens = 0;

  static String folderId(String name) => 'folder-$name';

  late final StudentPortal portal = StudentPortal(
    client: MockClient((request) async {
      if (request.url.path == '/campusm/sso/state') {
        return mailJson({
          'personID': person,
          'profileID': '13307',
          'authUserInfo': {'profileGroupId': '11769'},
          'firstname': 'Test',
        });
      }
      if (request.url.path == '/cmauth/oauth/token') {
        return mailJson({
          'access_token': mailToken(scopes, number: ++_tokens),
          'expires_in': 3600,
        });
      }
      return mailJson({});
    }),
    cookieReader: () async => 'uct=test',
    cookieClearer: () async {},
    cookieWriter: (_, _) async {},
  );

  late final OutlookClient client = OutlookClient(
    portal: portal,
    client: MockClient(_answer),
    now: () => now,
    pause: (wait) async {
      waits.add(wait);
      now = now.add(wait);
    },
  );

  /// Signs in and lets the client see its token.
  Future<OutlookClient> open() async {
    await portal.restore();
    await client.identity();
    requests.clear();
    return client;
  }

  Map<String, dynamic> add(
    String id, {
    String subject = 'Practical test venue',
    String folder = 'inbox',
    bool read = false,
    bool flagged = false,
    String name = 'Naledi Mokoena',
    String address = 'naledi@example.test',
    List<Map<String, dynamic>>? to,
    List<Map<String, dynamic>> cc = const [],
    List<Map<String, dynamic>> replyTo = const [],
    String body = '<html><head></head><body><p>See you at <b>14:00</b>.</p></body></html>',
    bool attachments = false,
    String conversation = 'talk-1',
    String at = '2026-10-13T09:00:00Z',
  }) => messages[id] = {
    'id': id,
    'subject': subject,
    'from': mailPerson(name, address),
    'toRecipients': to ?? [mailPerson('Test Student', 'student@example.test')],
    'ccRecipients': cc,
    'bccRecipients': <Object>[],
    'replyTo': replyTo,
    'receivedDateTime': at,
    'sentDateTime': at,
    'isRead': read,
    'isDraft': false,
    'flag': {'flagStatus': flagged ? 'flagged' : 'notFlagged'},
    'bodyPreview': 'See you at 14:00.',
    'body': {'contentType': 'html', 'content': body},
    'hasAttachments': attachments,
    'webLink': 'https://outlook.office.com/mail/id/$id',
    'conversationId': conversation,
    'parentFolderId': folderId(folder),
  };

  MailMessage message(String id) => MailMessage.fromJson(messages[id]!);

  List<Map<String, dynamic>> inFolder(String folder) => [
    for (final message in messages.values)
      if (message['parentFolderId'] == folderId(folder)) message,
  ];

  /// "PATCH /messages/a", for reading in an expectation.
  List<String> get calls => [for (final r in requests) call(r)];

  /// The requests that change something.
  List<String> get writes => [
    for (final r in requests)
      if (r.method != 'GET') call(r),
  ];

  static String call(http.Request request) =>
      '${request.method} ${request.url.path.replaceFirst('/v1.0/me', '')}';

  static Map<String, dynamic> body(http.Request request) =>
      jsonDecode(request.body) as Map<String, dynamic>;

  http.Request last(String call) =>
      requests.lastWhere((request) => FakeMailbox.call(request) == call);

  String _folder(String value) {
    for (final name in folders.keys) {
      if (value == name || value == folderId(name)) return name;
    }
    return '';
  }

  Map<String, dynamic> _folderJson(String name) {
    final inside = inFolder(name);
    return {
      'id': folderId(name),
      'displayName': folders[name],
      'unreadItemCount': inside.where((m) => m['isRead'] != true).length,
      'totalItemCount': inside.length,
      'childFolderCount': 0,
    };
  }

  Future<http.Response> _answer(http.Request request) async {
    requests.add(request);
    if (await intercept?.call(request) case final response?) return response;
    return handle(request);
  }

  /// What a well-behaved mailbox answers.
  http.Response handle(http.Request request) {
    final path = request.url.pathSegments.skip(2).toList();
    final missing = mailJson({
      'error': {'code': 'ErrorItemNotFound'},
    }, 404);
    switch ((request.method, path)) {
      case ('GET', []):
        return mailJson({
          'displayName': 'Test Student',
          'mail': 'student@example.test',
        });
      case ('GET', ['mailFolders']):
        return mailJson({
          'value': [for (final name in folders.keys) _folderJson(name)],
        });
      case ('GET', ['mailFolders', final id]):
        final name = _folder(id);
        return name.isEmpty ? missing : mailJson(_folderJson(name));
      case ('GET', ['mailFolders', final id, 'messages']):
        return mailJson({'value': inFolder(_folder(id))});
      case ('GET', ['messages']):
        return mailJson({'value': messages.values.toList()});
      case ('GET', ['messages', final id]):
        final message = messages[id];
        return message == null ? missing : mailJson(message);
      case ('GET', ['messages', final id, 'attachments']):
        return mailJson({'value': files[id] ?? const <Object>[]});
      case ('PATCH', ['messages', final id]):
        final message = messages[id];
        if (message == null) return missing;
        message.addAll(body(request));
        return mailJson(message);
      case ('POST', ['messages']):
        return mailJson(_draft(body(request)), 201);
      case ('POST', ['messages', final id, 'move']):
        final message = messages.remove(id);
        final folder = _folder(body(request)['destinationId'] as String);
        if (message == null || folder.isEmpty) return missing;
        return mailJson(_store(message, folder), 201);
      case (
        'POST',
        [
          'messages',
          final id,
          'createReply' || 'createReplyAll' || 'createForward',
        ],
      ):
        final original = messages[id];
        if (original == null) return missing;
        final draft = _draft({
          'subject': original['subject'],
          'body': {
            'contentType': 'html',
            'content':
                '<html><head><meta charset="utf-8"></head><body dir="ltr"><hr>'
                '<div id="divRplyFwdMsg">From: ${original['from']['emailAddress']['name']}</div>'
                '<blockquote>${original['subject']}, as Outlook  quotes it</blockquote>'
                '</body></html>',
          },
        });
        if (path.last == 'createForward') {
          files[draft['id'] as String] = [
            for (final file in files[id] ?? const <Map<String, dynamic>>[])
              {...file, 'id': 'copy-${file['id']}'},
          ];
          draft['hasAttachments'] = original['hasAttachments'];
        }
        return mailJson(draft, 201);
      case ('POST', ['messages', final id, 'attachments']):
        if (!messages.containsKey(id)) return missing;
        final sent = body(request);
        final file = {
          '@odata.type': '#microsoft.graph.fileAttachment',
          'id': 'file-${++_ids}',
          'name': sent['name'],
          'contentType': sent['contentType'],
          'size': base64Decode(sent['contentBytes'] as String).length,
          'isInline': false,
        };
        (files[id] ??= []).add(file);
        return mailJson(file, 201);
      case ('DELETE', ['messages', final id, 'attachments', final file]):
        files[id]?.removeWhere((f) => f['id'] == file);
        return http.Response('', 204);
      case ('POST', ['messages', final id, 'send']):
        final message = messages.remove(id);
        if (message == null) return missing;
        _store({...message, 'isDraft': false}, 'sentitems');
        return http.Response('', 202);
      case ('POST', ['sendMail']):
        _store({
          ..._draft(body(request)['message'] as Map<String, dynamic>),
          'isDraft': false,
        }, 'sentitems');
        return http.Response('', 202);
      case ('POST', ['messages', _, 'reply' || 'replyAll' || 'forward']):
        return http.Response('', 202);
    }
    throw StateError('Nobody asked for ${request.method} ${request.url.path}');
  }

  Map<String, dynamic> _store(Map<String, dynamic> message, String folder) {
    final id = '$folder-${++_ids}';
    return messages[id] = {
      ...message,
      'id': id,
      'parentFolderId': folderId(folder),
    };
  }

  Map<String, dynamic> _draft(Map<String, dynamic> content) {
    final id = 'draft-${++_ids}';
    return messages[id] = {
      'toRecipients': <Object>[],
      'ccRecipients': <Object>[],
      'bccRecipients': <Object>[],
      ...content,
      'id': id,
      'isDraft': true,
      'isRead': true,
      'hasAttachments': false,
      'webLink': 'https://outlook.office.com/mail/id/$id',
      'parentFolderId': folderId('drafts'),
    };
  }

  void close() {
    client.close();
    portal.dispose();
  }
}

/// Stands in for the phone's file picker.
class FakeFilePicker extends FilePickerPlatform {
  FakeFilePicker([this.files = const []]);

  List<PlatformFile> files;
  int cleared = 0;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => files;

  @override
  Future<bool?> clearTemporaryFiles() async {
    cleared++;
    return true;
  }
}

final class FakeFile extends PlatformFile {
  FakeFile(this.name, this.size);

  @override
  final String name;
  final int size;
  bool read = false;

  @override
  Uri get uri => Uri.file('/tmp/$name');

  @override
  Never get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => size;

  @override
  Future<int?> length() async => size;

  @override
  Future<Uint8List> readAsBytes() async {
    read = true;
    return Uint8List(size);
  }

  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(Uint8List(size));
}
