import 'dart:convert';
import 'dart:typed_data';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:material_ui/material_ui.dart' show Color, Colors;

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart' show proseSpans, shortAddress;
import 'mail_colors.dart';
import 'mail_when.dart';

/// A sanitised message, sorted by how it wants to be read.
sealed class MailContent {
  const MailContent();

  /// Takes the document `PreparedMail.render` made, which is already free of
  /// scripts, forms and remote references.
  factory MailContent.of(String document) {
    // Pictures are megabytes of text. They step aside while the rest is read.
    final pictures = <String, String>{};
    final light = document.replaceAllMapped(_picture, (match) {
      final name = 'ridge-image-${pictures.length}';
      pictures[name] = match[0]!;
      return name;
    });
    final parsed = html.parse(light);
    final body = parsed.body!;
    final sheet = parsed.querySelectorAll('style').map((s) => s.text).join();
    final designed = _designed(body, sheet);
    final earlier = _cutHistory(body);
    if (designed) return MailDesign._(parsed, earlier, pictures);

    final tight = _tightParagraphs.hasMatch(sheet);
    final foot = _cutFoot(body);
    final earlierLine = earlier == null ? null : quotedLine(_lines(earlier));
    return MailLetter._(
      html: _tidy(body, tight, dates: true),
      foot: foot == null
          ? null
          : MailFoot(
              _tidy(foot.node, tight),
              signature: foot.signature,
              summary: _firstLine(_lines(foot.node)),
            ),
      earlier: earlier == null ? null : _tidy(earlier, tight),
      earlierLine: earlierLine,
      pictures: {
        for (final MapEntry(:key, :value) in pictures.entries)
          key: ?_bytes(value),
      },
    );
  }

  static final _picture = RegExp(
    r'data:image/[a-z0-9.+-]+;base64,[a-z0-9+/=\s]+',
    caseSensitive: false,
  );
}

/// Something a person typed. Ridge sets it in its own type for either
/// appearance, and it scrolls with the page.
class MailLetter extends MailContent {
  const MailLetter._({
    required this.html,
    required this.foot,
    required this.earlier,
    required this.earlierLine,
    required this.pictures,
  });

  final String html;
  final MailFoot? foot;

  /// The conversation quoted underneath, and its first line.
  final String? earlier;
  final String? earlierLine;
  final Map<String, Uint8List> pictures;
}

/// What stands under every message of the same person: a signature, small print
/// or both. Worth having, and not what the message says.
class MailFoot {
  const MailFoot(this.text, {required this.signature, this.summary});

  /// HTML in a [MailLetter], plain text otherwise.
  final String text;

  /// False when it is small print alone.
  final bool signature;

  /// Its first line, usually a name.
  final String? summary;

  String get title => signature ? 'Signature' : 'Small print';
}

/// A newsletter or notice with a layout of its own, left to a web view.
class MailDesign extends MailContent {
  const MailDesign._(this._document, this._earlier, this._pictures);

  final dom.Document _document;
  final dom.Element? _earlier;
  final Map<String, String> _pictures;

  /// The page for the web view, on [paper]. With [night] its colours are turned
  /// for the evening; without it they are the author's own.
  String page({required Color paper, RidgeColors? night}) {
    final document = _document.clone(true);
    if (_earlier case final earlier?) {
      // Folds without a script.
      document.body!.append(
        dom.Element.tag('details')
          ..append(dom.Element.tag('summary')..text = 'Earlier messages')
          ..append(earlier.clone(true)),
      );
    }
    if (night != null) _adapt(document, MailNight(night));
    _fit(document);
    document.head!.append(
      dom.Element.tag('style')
        ..text =
            'html{background:${mailCss(paper)}}'
            // Long links break inside their column instead of widening it.
            'td,th{word-break:break-word}'
            'img,table{max-width:100%!important}'
            '.ridge-fit{overflow-x:auto}'
            'details{margin-top:24px}'
            'summary{padding:12px 0;font-weight:600}',
    );
    return document.outerHtml.replaceAllMapped(
      RegExp(r'ridge-image-\d+'),
      (match) => _pictures[match[0]] ?? '',
    );
  }

  void _adapt(dom.Document document, MailNight night) {
    for (final style in document.querySelectorAll('style')) {
      style.text = night.sheet(style.text);
    }
    for (final node in document.querySelectorAll('*')) {
      final style = node.attributes['style'];
      if (style != null) node.attributes['style'] = night.declarations(style);
      if (mailColor(node.attributes['bgcolor']) case final color?) {
        node.attributes['bgcolor'] = mailCss(night.background(color));
      }
      if (mailColor(node.attributes['color']) case final color?) {
        node.attributes['color'] = mailCss(night.text(color));
      }
      // Logos are drawn in dark ink on nothing, so they keep a piece of paper.
      // Spacers are only a few bytes, and must stay invisible.
      final picture = _pictures[node.attributes['src']];
      if (picture != null && picture.length > 2000 && _mayBeClear(picture)) {
        node.attributes['style'] =
            '${node.attributes['style'] ?? ''};'
            'background-color:${mailCss(Colors.white)}';
      }
    }
  }

  /// Newsletters are laid out 600 pixels wide. They get narrower with the
  /// screen instead of making the page scroll sideways. Whatever still does not
  /// fit scrolls inside its own box.
  static void _fit(dom.Document document) {
    String fluid(String css) => css
        .replaceAllMapped(_minWidth, (match) => '${match[1]}min-width:0')
        .replaceAllMapped(
          _width,
          (match) => '${match[1]}width:100%;max-width:${match[2]}px',
        );
    for (final style in document.querySelectorAll('style')) {
      style.text = fluid(style.text);
    }
    for (final node in document.querySelectorAll('*')) {
      final cell = const {'td', 'th', 'col'}.contains(node.localName);
      var style = fluid(node.attributes['style'] ?? '');
      final width = int.tryParse(node.attributes['width'] ?? '');
      if (width != null && width > 300) {
        // A cell follows its table.
        node.attributes.remove('width');
        if (!cell) style = 'width:100%;max-width:${width}px;$style';
      }
      if (style.isNotEmpty) node.attributes['style'] = style;
    }
    final body = document.body!;
    final fit = dom.Element.tag('div')..classes.add('ridge-fit');
    body.reparentChildren(fit);
    body.append(fit);
  }

  static final _minWidth = RegExp(
    r'(^|[;{\s])min-width\s*:\s*\d{3,}(?:\.\d+)?px',
    caseSensitive: false,
  );
  static final _width = RegExp(
    r'(^|[;{\s])width\s*:\s*((?:[3-9]\d\d|\d{4,})(?:\.\d+)?)px',
    caseSensitive: false,
  );

  static bool _mayBeClear(String picture) => RegExp(
    r'^data:image/(png|gif|webp)',
    caseSensitive: false,
  ).hasMatch(picture);
}

Uint8List? _bytes(String data) {
  try {
    return base64Decode(
      data.substring(data.indexOf(',') + 1).replaceAll(RegExp(r'\s'), ''),
    );
  } on FormatException {
    return null;
  }
}

String _plain(String text) => text.replaceAll('\u00a0', ' ').trim();

/// Whether the author laid the message out, or only wrote it.
bool _designed(dom.Element body, String sheet) {
  if (sheet.contains('@media') ||
      body.querySelector('table table') != null ||
      body.querySelectorAll('img').length > 6) {
    return true;
  }
  for (final node in body.querySelectorAll('*')) {
    final style = node.attributes['style'] ?? '';
    if (node.attributes.containsKey('background') || style.contains('url(')) {
      return true;
    }
    // A highlighted phrase is still a phrase.
    if (const {
      'span',
      'mark',
      'font',
      'p',
      'b',
      'strong',
      'a',
    }.contains(node.localName)) {
      continue;
    }
    final color = mailColor(
      node.attributes['bgcolor'] ?? _background.firstMatch(style)?[2],
    );
    if (color != null && color.a > .1 && color.computeLuminance() < .93) {
      return true;
    }
  }
  return false;
}

final _background = RegExp(
  r'background(-color)?\s*:([^;]*)',
  caseSensitive: false,
);

const _marks =
    '#divRplyFwdMsg, #x_divRplyFwdMsg, #appendonsend, #x_appendonsend, '
    '#mail-editor-reference-message-container, .gmail_quote, '
    '.gmail_quote_container, .yahoo_quoted, .moz-cite-prefix';

/// Moves the quoted conversation out of [body]. Null when there is none, or
/// when the message is nothing but a forwarded one.
dom.Element? _cutHistory(dom.Element body) {
  var mark = body.querySelector(_marks) ?? _typedHeader(body);
  if (mark == null) return null;

  // Outlook rules a line above the quote.
  while (mark!.previousElementSibling?.localName == 'hr') {
    mark = mark.previousElementSibling;
  }
  for (var up = mark.parent; up != null && up != body; up = up.parent) {
    // Cutting through a table would leave half of it on each side.
    if (const {
      'table',
      'tbody',
      'tr',
      'td',
      'ul',
      'ol',
    }.contains(up.localName)) {
      return null;
    }
  }
  final earlier = dom.Element.tag('div');
  dom.Node at = mark;
  var from = 0;
  while (at != body) {
    final parent = at.parentNode!;
    final rest = parent.nodes.skip(parent.nodes.indexOf(at) + from).toList();
    for (final node in rest) {
      node.remove();
      earlier.append(node);
    }
    from = 1;
    at = parent;
  }
  if (_plain(body.text).isEmpty && body.querySelector('img') == null) {
    earlier.reparentChildren(body);
    return null;
  }
  return _plain(earlier.text).isEmpty ? null : earlier;
}

/// "From: … Sent: … Subject: …" or "On Monday, someone wrote:".
dom.Element? _typedHeader(dom.Element body) {
  for (final node in body.querySelectorAll('div, p, blockquote')) {
    final text = _plain(node.text);
    if (node.localName == 'blockquote') {
      final before = node.previousElementSibling;
      if (before != null && _plain(before.text).endsWith('wrote:')) {
        return before;
      }
    } else if (text.startsWith('From:')) {
      final lines = StringBuffer(text);
      var next = node.nextElementSibling;
      for (var i = 0; i < 4 && next != null; i++) {
        lines.write(' ${next.text}');
        next = next.nextElementSibling;
      }
      if (_header.hasMatch('$lines')) return node;
    }
  }
  return null;
}

final _header = RegExp(r'^From:[\s\S]{1,400}?(Sent|Date):[\s\S]*?Subject:');

/// Where mail programs put a signature.
const _signatures =
    '#Signature, #x_Signature, #signature, .gmail_signature, .moz-signature';

/// How a legal notice starts. A warning, such as "This message came from
/// outside UCT", is not one: that has to be seen.
final _smallPrint = RegExp(
  r'^(?:disclaimer\b|confidentiality (?:notice|note)\b|'
  r'(?:this|the information (?:contained )?in this) '
  r'(?:e-?mail|message|communication|transmission)\b[\s\S]{0,260}?'
  r'(?:confidential|privileged|disclaimer|intended (?:only |solely )?for the '
  r'(?:use|addressee|(?:named |intended |sole )?(?:recipient|person|individual))))',
  caseSensitive: false,
);

/// Moves the signature and the small print out of [body]: only blocks that are
/// known for what they are, never what stands around them. Null when there are
/// none, or when nothing would be left of the message.
({dom.Element node, bool signature})? _cutFoot(dom.Element body) {
  const blocks = 'p, div, table';
  final signatures = [
    for (final node in body.querySelectorAll(_signatures))
      // A name alone belongs to the letter, and some mail programs let people
      // write the letter itself inside the signature.
      if (_plain(node.text).length case final length
          when length < 900 &&
              (length > 60 || node.querySelector('img') != null))
        node,
  ];
  final prints = [
    for (final node in body.querySelectorAll(blocks))
      if (_smallPrint.hasMatch(_plain(node.text)) &&
          !node
              .querySelectorAll(blocks)
              .any((inner) => _smallPrint.hasMatch(_plain(inner.text))))
        node,
  ];
  final parts = <dom.Element>[];
  for (final node in [...signatures, ...prints]) {
    if (!parts.any((part) => _inside(node, part))) parts.add(node);
  }
  final whole = _plain(body.text).length;
  final taken = parts.fold(0, (sum, part) => sum + _plain(part.text).length);
  if (parts.isEmpty || whole - taken < 2) return null;

  final foot = dom.Element.tag('div');
  for (final part in parts) {
    part.remove();
    foot.append(part);
  }
  return (node: foot, signature: signatures.isNotEmpty);
}

bool _inside(dom.Node node, dom.Node other) {
  for (dom.Node? up = node; up != null; up = up.parentNode) {
    if (up == other) return true;
  }
  return false;
}

/// The words of [root], line by line as they are shown.
String _lines(dom.Node root) {
  final text = StringBuffer();
  void read(dom.Node node) {
    if (node is dom.Text) {
      text.write(node.text.replaceAll(RegExp(r'\s+'), ' '));
    } else if (node is dom.Element) {
      final block = const {
        'p', 'div', 'table', 'tr', 'td', 'li', 'br', //
      }.contains(node.localName);
      if (block) text.write('\n');
      node.nodes.forEach(read);
      if (block) text.write('\n');
    }
  }

  read(root);
  return '$text';
}

String? _firstLine(String lines) => lines
    .split('\n')
    .map(_plain)
    .where((line) => RegExp(r'\p{L}{2}', unicode: true).hasMatch(line))
    .firstOrNull;

/// How what is quoted starts, without marks and addresses: "Thandeka Ndlovu",
/// or "On Monday, Thandeka Ndlovu wrote:".
String? quotedLine(String lines) =>
    _firstLine(lines.replaceAll(RegExp(r'^\s*[-_>].*$', multiLine: true), ''))
        ?.replaceFirst('From:', '')
        .replaceAll(RegExp(r'\s*[<\[(][^\s>\])]*@[^\s>\])]*[>\])]'), '')
        .trim();

/// `P {margin: 0}`, which Outlook adds when paragraphs are single lines. A rule
/// for a class says nothing about the other paragraphs.
final _tightParagraphs = RegExp(
  r'(^|[\s,}])p\s*(,[^{}]*)?\{[^}]*margin(-top)?\s*:\s*0',
  caseSensitive: false,
);

/// Drops the fonts, sizes and spacing a mail program wrote, and keeps what a
/// person meant: emphasis, colour, highlights, lists, links and pictures.
String _tidy(dom.Element root, bool tight, {bool dates = false}) {
  for (final node in root.querySelectorAll('style, title')) {
    node.remove();
  }
  for (final image in root.querySelectorAll('img')) {
    final width = int.tryParse(image.attributes['width'] ?? '');
    final height = int.tryParse(image.attributes['height'] ?? '');
    if ((image.attributes['src'] ?? '').isEmpty ||
        width != null && width < 3 ||
        height != null && height < 3) {
      image.remove();
    }
  }
  for (final node in root.querySelectorAll('*')) {
    _restyle(node, tight);
  }
  _closeGaps(root);
  _trim(root);
  _mark(root, dates: dates);
  return root.innerHtml;
}

/// More dates than this is a timetable. With everything marked nothing is.
const _mostDates = 14;

/// Lets addresses and telephone numbers that were only typed lead somewhere,
/// and [dates] and times stand out.
void _mark(dom.Element root, {required bool dates}) {
  final texts = <({dom.Text node, bool dates})>[];
  void find(dom.Node node, bool dates) {
    if (node is dom.Text) {
      texts.add((node: node, dates: dates));
    } else if (node is dom.Element && node.localName == 'a') {
      // Only an address that shows where it leads. Any other words are the
      // author's, also when they pretend to be an address.
      final href = node.attributes['href'] ?? '';
      if (node.children.isEmpty &&
          href.startsWith('http') &&
          _plain(node.text) == href) {
        node.text = shortAddress(href);
      }
    } else if (node is dom.Element) {
      // These stand out already.
      final plain = !const {
        'b', 'strong', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'th', 'td', //
      }.contains(node.localName);
      for (final child in node.nodes.toList()) {
        find(child, dates && plain);
      }
    }
  }

  find(root, dates);
  final many =
      texts.fold(0, (sum, text) => sum + mailWhens(text.node.text).length) >
      _mostDates;
  for (final (:node, :dates) in texts) {
    final pieces = [
      for (final span in proseSpans(node.text))
        if (span.link case final link?)
          dom.Element.tag('a')
            ..attributes['href'] = '$link'
            ..text = span.text
        else if (dates && !many)
          ..._withDates(span.text)
        else
          dom.Text(span.text),
    ];
    if (pieces.every((piece) => piece is dom.Text)) continue;
    for (final piece in pieces) {
      node.parentNode!.insertBefore(piece, node);
    }
    node.remove();
  }
}

Iterable<dom.Node> _withDates(String text) sync* {
  var from = 0;
  for (final match in mailWhens(text)) {
    yield dom.Text(text.substring(from, match.start));
    yield dom.Element.tag('span')
      ..attributes['data-when'] = ''
      ..text = match[0]!;
    from = match.end;
  }
  yield dom.Text(text.substring(from));
}

void _restyle(dom.Element node, bool tight) {
  final style = <String, String>{
    for (final part in (node.attributes['style'] ?? '').split(';'))
      if (part.indexOf(':') case final colon when colon > 0)
        part.substring(0, colon).trim().toLowerCase(): part
            .substring(colon + 1)
            .trim()
            .toLowerCase(),
  };
  // Word draws its bullets with a symbol font.
  if ((style['font-family'] ?? '').contains('symbol') &&
      _plain(node.text) == '·') {
    node.text = '• ';
  }
  final kept = <String>[
    if (style['font-weight'] case final weight?
        when weight.startsWith('bold') || (int.tryParse(weight) ?? 0) >= 600)
      'font-weight:bold',
    if (style['font-style'] == 'italic') 'font-style:italic',
    if (style['text-align'] case final align?
        when align == 'center' || align == 'right')
      'text-align:$align',
    for (final line in ['underline', 'line-through'])
      if ('${style['text-decoration']} ${style['text-decoration-line']}'
          .contains(line))
        'text-decoration:$line',
  ];
  if (node.localName == 'p') {
    final close =
        tight ||
        (node.attributes['class'] ?? '').contains('MsoNormal') ||
        (style['margin'] ?? style['margin-top'] ?? '').startsWith('0');
    kept.add('margin:0${close ? '' : ' 0 0.9em'}');
  }
  final color = mailColor(style['color'] ?? node.attributes['color']);
  final mark = node.localName == 'p' || node.localName == 'div'
      ? null
      : mailColor(style['background'] ?? style['background-color']);
  final keep = {
    'href',
    'colspan',
    'rowspan',
    'dir',
    'alt',
    if (node.localName == 'img') ...['src', 'width'],
  };
  node.attributes.removeWhere((name, _) => !keep.contains(name));
  if (kept.isNotEmpty) node.attributes['style'] = kept.join(';');
  if (color != null && !mailNeutral(color)) {
    node.attributes['data-color'] = mailCss(color);
  }
  if (mark != null && mark.a > .1 && !mailNeutral(mark)) {
    node.attributes['data-mark'] = mailCss(mark);
  }
}

bool _blank(dom.Node node) =>
    node is dom.Text && _plain(node.text).isEmpty ||
    node is dom.Comment ||
    node is dom.Element &&
        const {
          'p',
          'div',
          'span',
          'br',
          'b',
          'i',
          'font',
        }.contains(node.localName) &&
        _plain(node.text).isEmpty &&
        node.querySelector('img, table, hr') == null;

/// One empty line is a pause. Four are a mail program.
void _closeGaps(dom.Element parent) {
  var empty = 0;
  for (final node in parent.nodes.toList()) {
    if (!_blank(node)) {
      empty = 0;
      if (node is dom.Element) _closeGaps(node);
    } else if (node is dom.Element) {
      empty++;
      if (empty > (node.localName == 'br' ? 2 : 1)) node.remove();
    }
  }
}

void _trim(dom.Element parent) {
  for (final end in [true, false]) {
    while (parent.nodes.isNotEmpty) {
      final node = end ? parent.nodes.last : parent.nodes.first;
      final rule = node is dom.Element && node.localName == 'hr';
      if (!rule && !_blank(node)) {
        if (node is dom.Element && node.localName == 'div') _trim(node);
        break;
      }
      node.remove();
    }
  }
}

/// Where the quoted conversation starts in a plain-text message.
({String text, String? earlier}) splitPlainMail(String text) {
  final match = _plainMark.firstMatch(text);
  if (match == null) return (text: text, earlier: null);
  final fresh = text.substring(0, match.start).trimRight();
  if (fresh.isEmpty) return (text: text, earlier: null);
  return (text: fresh, earlier: text.substring(match.start).trim());
}

/// The signature under "-- " and the small print of a plain-text message.
({String text, MailFoot? foot}) splitPlainFoot(String text) {
  var words = text;
  final foot = <String>[];
  final dashes = RegExp(r'^-- ?$', multiLine: true).allMatches(text).lastOrNull;
  final signature =
      dashes != null && text.substring(0, dashes.start).trim().isNotEmpty;
  if (signature) {
    words = text.substring(0, dashes.start);
    foot.add(text.substring(dashes.end).trim());
  }
  final parts = words.split(RegExp(r'\n\s*\n'));
  bool small(String part) => _smallPrint.hasMatch(part.trim());
  if (parts.any(small) && !parts.every((p) => p.trim().isEmpty || small(p))) {
    foot.addAll(parts.where(small));
    words = parts.where((part) => !small(part)).join('\n\n');
  }
  final rest = foot.join('\n\n').trim();
  return (
    text: words.trimRight(),
    foot: rest.isEmpty
        ? null
        : MailFoot(rest, signature: signature, summary: _firstLine(rest)),
  );
}

final _plainMark = RegExp(
  r'^(-{2,} ?Original Message ?-{2,}|'
  r'_{10,}\s*\n\s*From:|'
  r'From: .+\n(.*\n){0,3}?(Sent|Date): |'
  r'On .{6,120}(\n.{0,80})? wrote:\s*$|'
  r'>.*\n>)',
  multiLine: true,
);
