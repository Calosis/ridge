import 'dart:typed_data';

import '../portal/student_models.dart' show plainText, portalDate;

/// Which messages of a folder to list.
///
/// Another filter is one more value here, plus its label on the page.
enum MailFilter {
  all(null),
  unread('isRead eq false'),
  flagged("flag/flagStatus eq 'flagged'"),
  attachments('hasAttachments eq true');

  const MailFilter(this.condition);

  /// The Graph `$filter` that selects these.
  final String? condition;

  bool matches(MailMessage message) => switch (this) {
    MailFilter.all => true,
    MailFilter.unread => !message.isRead,
    MailFilter.flagged => message.isFlagged,
    MailFilter.attachments => message.attachments,
  };
}

/// Folders Outlook gives a role, whatever they are called in the mailbox.
enum MailFolderKind {
  inbox('inbox'),
  sent('sentitems'),
  drafts('drafts'),
  archive('archive'),
  junk('junkemail'),
  deleted('deleteditems'),
  other('');

  const MailFolderKind(this.wellKnown);

  /// Graph accepts this in place of the folder's id.
  final String wellKnown;
}

/// Someone who sent or received mail.
class MailPerson {
  const MailPerson({this.name = '', required this.address});

  static MailPerson? fromJson(Object? value) {
    final email = value is Map ? value['emailAddress'] : null;
    if (email is! Map) return null;

    final address = email['address']?.toString().trim() ?? '';
    final name = email['name']?.toString().trim() ?? '';
    if (address.isEmpty && name.isEmpty) return null;
    return MailPerson(name: name == address ? '' : name, address: address);
  }

  /// Null when Graph left the field out, which is not the same as nobody.
  static List<MailPerson>? listFrom(Object? value) =>
      value is List ? [for (final item in value) ?fromJson(item)] : null;

  final String name;
  final String address;

  String get label => name.isNotEmpty ? name : address;

  /// Addresses are compared without regard to case, as Exchange does.
  String get key => address.toLowerCase();

  Map<String, dynamic> toJson() => {
    'emailAddress': {'address': address, if (name.isNotEmpty) 'name': name},
  };
}

class MailFolder {
  const MailFolder({
    required this.id,
    required this.name,
    this.unread = 0,
    this.total = 0,
    this.children = 0,
    this.depth = 0,
    this.kind = MailFolderKind.other,
  });

  factory MailFolder.fromJson(Map<String, dynamic> value) => MailFolder(
    id: value['id'] as String,
    name: value['displayName'] as String? ?? 'Mail folder',
    unread: (value['unreadItemCount'] as num?)?.toInt() ?? 0,
    total: (value['totalItemCount'] as num?)?.toInt() ?? 0,
    children: (value['childFolderCount'] as num?)?.toInt() ?? 0,
  );

  final String id;
  final String name;
  final int unread;
  final int total;

  /// How many folders are directly inside this one.
  final int children;

  /// How far it is nested. Only set by a folder tree.
  final int depth;

  /// [MailFolderKind.other] also while the role is not known.
  final MailFolderKind kind;

  MailFolder copyWith({
    int? unread,
    int? total,
    int? depth,
    MailFolderKind? kind,
  }) => MailFolder(
    id: id,
    name: name,
    unread: unread ?? this.unread,
    total: total ?? this.total,
    children: children,
    depth: depth ?? this.depth,
    kind: kind ?? this.kind,
  );
}

class MailMessage {
  MailMessage.fromJson(Map<String, dynamic> value)
    : id = value['id'] as String,
      subject = value['subject'] as String? ?? '',
      preview = value['bodyPreview'] as String? ?? '',
      senderName = _sender(value, 'name'),
      senderAddress = _sender(value, 'address'),
      received = portalDate(value['receivedDateTime']),
      isRead = value['isRead'] == true,
      isFlagged = (value['flag'] as Map?)?['flagStatus'] == 'flagged',
      attachments = value['hasAttachments'] == true,
      body = _body(value['body']),
      htmlBody =
          (value['body'] as Map?)?['contentType']?.toString().toLowerCase() ==
              'html'
          ? (value['body'] as Map)['content']?.toString()
          : null,
      webLink = value['webLink'] as String? ?? '',
      to = MailPerson.listFrom(value['toRecipients']),
      cc = MailPerson.listFrom(value['ccRecipients']),
      bcc = MailPerson.listFrom(value['bccRecipients']),
      replyTo = MailPerson.listFrom(value['replyTo']),
      conversationId = value['conversationId'] as String? ?? '',
      folderId = value['parentFolderId'] as String? ?? '',
      isDraft = value['isDraft'] == true,
      sent = portalDate(value['sentDateTime']);

  static String _body(dynamic body) {
    if (body is! Map) return '';

    return body['contentType']?.toString().toLowerCase() == 'html'
        ? plainText(body['content'])
        : body['content']?.toString() ?? '';
  }

  static String _sender(Map<String, dynamic> value, String key) {
    final sender = value['from'] ?? value['sender'];
    return sender is Map && sender['emailAddress'] is Map
        ? sender['emailAddress'][key]?.toString() ?? ''
        : '';
  }

  final String id;
  final String subject;
  final String preview;
  final String senderName;
  final String senderAddress;
  final String body;
  final String webLink;
  final String? htmlBody;
  final DateTime? received;
  bool isRead;
  bool isFlagged;
  final bool attachments;

  /// Null when Graph did not say, for example in an older cached row.
  final List<MailPerson>? to;
  final List<MailPerson>? cc;
  final List<MailPerson>? bcc;

  /// Where the writer wants answers to go, when that is not their own address.
  final List<MailPerson>? replyTo;
  final String conversationId;

  /// The folder it was in when it was fetched, as Graph identifies it.
  final String folderId;
  final bool isDraft;
  final DateTime? sent;

  MailPerson? get from => senderAddress.isEmpty
      ? null
      : MailPerson(
          name: senderName == senderAddress ? '' : senderName,
          address: senderAddress,
        );

  String get sender => senderName.isNotEmpty
      ? senderName
      : senderAddress.isNotEmpty
      ? senderAddress
      : 'Unknown sender';
}

class MailPage {
  const MailPage(this.messages, this.nextLink);

  final List<MailMessage> messages;
  final String? nextLink;
}

class MailboxIdentity {
  const MailboxIdentity(this.name, this.address);

  factory MailboxIdentity.fromJson(Map<String, dynamic> value) =>
      MailboxIdentity(
        plainText(value['displayName']),
        plainText(value['mail'] ?? value['userPrincipalName']),
      );

  final String name;
  final String address;
}

class MailAttachment {
  MailAttachment.fromJson(Map<String, dynamic> value)
    : id = value['id'] as String,
      name = value['name'] as String? ?? 'attachment',
      contentType =
          value['contentType'] as String? ?? 'application/octet-stream',
      size = (value['size'] as num?)?.toInt() ?? 0,
      isInline = value['isInline'] == true,
      type =
          value['@odata.type'] as String? ?? '#microsoft.graph.fileAttachment';

  final String id;
  final String name;
  final String contentType;
  final String type;
  final int size;
  final bool isInline;

  bool get isFile => type == '#microsoft.graph.fileAttachment';

  /// The most Ridge keeps in memory for one file.
  static const maxBytes = 50 * 1024 * 1024;

  /// Whether Ridge can fetch it. Otherwise it is kept online or too big, and
  /// Outlook has it.
  bool get downloadable =>
      size <= maxBytes && (isFile || type == '#microsoft.graph.itemAttachment');

  String get downloadName =>
      type == '#microsoft.graph.itemAttachment' && !name.contains('.')
      ? '$name.eml'
      : name;
}

class InlineMailImage {
  const InlineMailImage(this.contentId, this.contentType, this.bytes);

  final String contentId;
  final String contentType;
  final Uint8List bytes;
}
