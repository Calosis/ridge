import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

import 'mail_models.dart';

/// How a message being written relates to one that exists.
enum MailReplyKind {
  reply('createReply', 'reply'),
  replyAll('createReplyAll', 'replyAll'),
  forward('createForward', 'forward');

  const MailReplyKind(this.draftAction, this.sendAction);

  /// Graph actions on the original message.
  final String draftAction;
  final String sendAction;
}

/// Sizes Microsoft Graph accepts on `graph.microsoft.com`.
///
/// A bigger file needs an upload to a different Microsoft host, which Ridge
/// does not send mail to. Those go through Outlook web.
abstract final class MailLimits {
  /// "Under 3 MB" for one attachment, and small enough once encoded.
  static const file = 3000000;

  /// Together, when they are added to a draft one by one. Exchange accepts
  /// messages up to 35 MB once encoded, unless UCT has set another limit.
  static const draftFiles = 25000000;

  /// Together, when the whole message goes in one request.
  static const directFiles = 2700000;

  /// One request body.
  static const request = 4 * 1024 * 1024;
}

const _textId = 'msg-text';

/// What was typed, as mail that reads the same everywhere.
String mailTextToHtml(String text) {
  const escape = HtmlEscape(HtmlEscapeMode.element);
  final lines = text.replaceAll('\r\n', '\n').split('\n').map((line) {
    if (line.trim().isEmpty) return '<div><br></div>';
    final safe = escape
        .convert(line.replaceAll('\t', '    '))
        .replaceAll('  ', '&nbsp; ')
        .replaceFirst(RegExp('^ '), '&nbsp;');
    return '<div>$safe</div>';
  });
  return '<div id="$_textId">${lines.join()}</div>';
}

/// Puts what was typed above the quoted original, which stays as Outlook
/// wrote it, character for character.
String mailBody(String text, {String quoted = ''}) {
  final typed = mailTextToHtml(text);
  final body = RegExp(r'<body[^>]*>', caseSensitive: false).firstMatch(quoted);
  return body == null
      ? '<html><body>$typed$quoted</body></html>'
      : quoted.replaceRange(body.end, body.end, typed);
}

/// The original under an answer, for when Outlook does not write it for us.
String mailQuote(MailMessage message, {required String sent}) {
  const escape = HtmlEscape(HtmlEscapeMode.element);
  String people(List<MailPerson> list) => list
      .map((p) => p.name.isEmpty ? p.address : '${p.name} <${p.address}>')
      .join('; ');
  String line(String label, String value) =>
      value.isEmpty ? '' : '<b>$label:</b> ${escape.convert(value)}<br>';
  final header =
      '<hr><div id="divRplyFwdMsg">'
      '${line('From', people([?message.from]))}'
      '${line('Sent', sent)}'
      '${line('To', people(message.to ?? const []))}'
      '${line('Cc', people(message.cc ?? const []))}'
      '${line('Subject', message.subject)}</div><br>';
  final original = message.htmlBody;
  if (original == null) {
    return '<html><body>$header'
        '<div>${escape.convert(message.body).replaceAll('\n', '<br>')}</div>'
        '</body></html>';
  }
  final body = RegExp(
    r'<body[^>]*>',
    caseSensitive: false,
  ).firstMatch(original);
  return body == null
      ? '<html><body>$header$original</body></html>'
      : original.replaceRange(body.end, body.end, header);
}

/// Takes a saved draft apart again: the words to edit, and the quoted original
/// to leave alone. Null when it has formatting that plain text would lose, so
/// that it is finished in Outlook web instead.
({String text, String quoted})? openMailDraft(MailMessage draft) {
  final source = draft.htmlBody;
  if (source == null) return (text: draft.body.trimRight(), quoted: '');

  final document = html.parse(source);
  final typed = document.querySelector('#$_textId, #x_$_textId');
  if (typed != null) {
    if (!_plain(typed)) return null;
    final text = _text(typed);
    typed.remove();
    final left = document.body;
    final empty =
        left == null ||
        left.text.trim().isEmpty && left.querySelector('img,hr') == null;
    return (text: text, quoted: empty ? '' : document.outerHtml);
  }
  final body = document.body;
  if (body == null) return (text: '', quoted: '');
  if (!_plain(body) ||
      body.querySelector('#divRplyFwdMsg,#appendonsend') != null) {
    return null;
  }
  return (text: _text(body), quoted: '');
}

/// Only tags that mean nothing beyond a line of text.
bool _plain(dom.Element element) => element
    .querySelectorAll('*')
    .every(
      (e) => const {'div', 'p', 'br', 'span', 'o:p'}.contains(e.localName),
    );

const _blocks = {
  'div', 'p', 'tr', 'li', 'blockquote', 'pre', 'table', 'ul', 'ol', 'hr', //
  'h1', 'h2', 'h3', 'h4', 'h5', 'h6',
};

String _text(dom.Element root) {
  final lines = <String>[];
  var line = StringBuffer();
  var open = false;
  void end() {
    if (open) lines.add('$line');
    line = StringBuffer();
    open = false;
  }

  void walk(dom.Node node) {
    if (node is dom.Text) {
      final text = node.text.replaceAll(RegExp(r'[ \t\r\n]+'), ' ');
      if (text.trim().isEmpty && !open && !text.contains('\u00a0')) return;
      line.write(text);
      open = true;
    } else if (node is dom.Element) {
      if (node.localName == 'br') {
        open = true;
        end();
        return;
      }
      final block = _blocks.contains(node.localName);
      if (block) end();
      node.nodes.forEach(walk);
      if (block) end();
    }
  }

  root.nodes.forEach(walk);
  end();
  return lines
      .map((l) => l.replaceAll('\u00a0', ' ').trimRight())
      .join('\n')
      .trimRight();
}

final _prefix = RegExp(
  r'^\s*(re|fw|fwd|antw|aw|sv)\s*:\s*',
  caseSensitive: false,
);

/// "Re:" or "Fw:" once, however often it has been answered before.
String mailReplySubject(String subject, MailReplyKind kind) {
  final wanted = kind == MailReplyKind.forward ? 'Fw' : 'Re';
  final found = _prefix.firstMatch(subject);
  final word = found?[1]?.toLowerCase() ?? '';
  final same = kind == MailReplyKind.forward
      ? word.startsWith('fw')
      : word == 're';
  return same ? subject.trim() : '$wanted: ${subject.trim()}'.trim();
}

/// Whether the words promise a file. English and Afrikaans.
bool mentionsAttachment(String text) => RegExp(
  r'\b(attach(ed|ments?|ing)?|aangeheg\w*|aanhangsels?|bygevoeg\w*)\b',
  caseSensitive: false,
).hasMatch(text);

/// Opens Outlook web's own editor with what is known already. When the text is
/// too long for an address it is left out, and [complete] says so.
({Uri uri, bool complete}) outlookComposeLink({
  Iterable<MailPerson> to = const [],
  Iterable<MailPerson> cc = const [],
  Iterable<MailPerson> bcc = const [],
  String subject = '',
  String body = '',
}) {
  Uri link(String body) {
    final query = {
      'to': to.map((p) => p.address).join(';'),
      'cc': cc.map((p) => p.address).join(';'),
      'bcc': bcc.map((p) => p.address).join(';'),
      'subject': subject,
      'body': body,
    }..removeWhere((_, value) => value.isEmpty);
    return Uri(
      scheme: 'https',
      host: 'outlook.office.com',
      path: '/mail/deeplink/compose',
      // Outlook shows a "+" as it is, so spaces have to be %20.
      query: query.isEmpty
          ? null
          : query.entries
                .map((e) => '${e.key}=${Uri.encodeComponent(e.value)}')
                .join('&'),
    );
  }

  final whole = link(body);
  return whole.toString().length <= 6000
      ? (uri: whole, complete: true)
      : (uri: link(''), complete: false);
}

/// The words of a piece of mail, line by line.
String htmlToText(String source) {
  final body = html.parse(source).body;
  if (body == null) return '';
  for (final hidden in body.querySelectorAll('style,script,title')) {
    hidden.remove();
  }
  // Outlook writes one paragraph per line. Everybody else means a gap.
  if (body.querySelector('.MsoNormal') == null) {
    for (final paragraph in body.querySelectorAll('p')) {
      paragraph.append(dom.Element.tag('br'));
      paragraph.append(dom.Element.tag('br'));
    }
  }
  return _text(body).replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

/// The type of a file by its ending, for the files students send most.
String mailContentType(String name) {
  final dot = name.lastIndexOf('.');
  return switch (dot < 0 ? '' : name.substring(dot + 1).toLowerCase()) {
    'pdf' => 'application/pdf',
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'gif' => 'image/gif',
    'webp' => 'image/webp',
    'heic' => 'image/heic',
    'txt' => 'text/plain',
    'csv' => 'text/csv',
    'zip' => 'application/zip',
    'doc' => 'application/msword',
    'docx' =>
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls' => 'application/vnd.ms-excel',
    'xlsx' =>
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt' => 'application/vnd.ms-powerpoint',
    'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'mp3' => 'audio/mpeg',
    'm4a' => 'audio/mp4',
    'mp4' => 'video/mp4',
    _ => 'application/octet-stream',
  };
}
