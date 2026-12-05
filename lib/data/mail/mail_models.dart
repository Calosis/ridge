import 'dart:typed_data';

import '../portal/student_models.dart' show plainText, portalDate;

enum MailFilter { all, unread, flagged }

class MailFolder {
  const MailFolder({
    required this.id,
    required this.name,
    this.unread = 0,
    this.total = 0,
  });

  factory MailFolder.fromJson(Map<String, dynamic> value) => MailFolder(
    id: value['id'] as String,
    name: value['displayName'] as String? ?? 'Mail folder',
    unread: (value['unreadItemCount'] as num?)?.toInt() ?? 0,
    total: (value['totalItemCount'] as num?)?.toInt() ?? 0,
  );

  final String id;
  final String name;
  final int unread;
  final int total;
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
      webLink = value['webLink'] as String? ?? '';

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

  bool get downloadable => isFile || type == '#microsoft.graph.itemAttachment';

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
