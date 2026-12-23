import 'package:flutter/foundation.dart';
import 'package:html/dom.dart';

/// Text of a page is data. It is never run, never rendered as markup, and this
/// long at most.
const _longestText = 20000;

const _ownLine = {
  'address', 'article', 'aside', 'blockquote', 'br', 'caption', 'dd', 'div', //
  'dl', 'dt', 'figcaption', 'figure', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', //
  'hr', 'li', 'main', 'ol', 'p', 'pre', 'section', 'table', 'tbody', 'td', //
  'tfoot', 'th', 'thead', 'tr', 'ul',
};

/// What [node] says, on one line. Words in separate blocks stay separate.
String plain(Node node) {
  final text = StringBuffer();
  void add(Node node) {
    if (text.length > _longestText) return;
    if (node is Text) {
      text.write(node.text);
    } else {
      final block = node is Element && _ownLine.contains(node.localName);
      if (block) text.write(' ');
      node.nodes.forEach(add);
      if (block) text.write(' ');
    }
  }

  add(node);
  return _cut(tidy(text.toString()), _longestText);
}

String _cut(String text, int length) {
  if (text.length <= length) return text;
  // Not through the middle of an emoji or another pair of code units.
  final split = (text.codeUnitAt(length - 1) & 0xfc00) == 0xd800;
  return text.substring(0, split ? length - 1 : length).trimRight();
}

/// One space between words, and only characters that belong to the text.
String tidy(String text) => clean(text).replaceAll(RegExp(r'\s+'), ' ').trim();

/// Without control characters, and without the invisible ones that turn the
/// direction of the text around them or hide in the middle of a word.
String clean(String text) => text.replaceAll(
  RegExp(
    r'[\u0000-\u0008\u000e-\u001f\u007f\u00ad\u200b-\u200f\u202a-\u202e\u2060-\u2069\ufeff]',
  ),
  '',
);

/// Where a link on an official page leads, if Ridge may open it: https, a
/// phone number or an e-mail address. UCT's own http links become https.
Uri? safeLink(String? href, Uri base) {
  final text = href?.trim() ?? '';
  if (text.isEmpty || text.length > 2000) return null;

  final Uri link;
  try {
    link = base.resolve(text);
  } on FormatException {
    return null;
  }
  switch (link.scheme) {
    case 'https':
      return link.host.isEmpty || link.userInfo.isNotEmpty ? null : link;
    case 'http':
      final uct = link.host == 'uct.ac.za' || link.host.endsWith('.uct.ac.za');
      return !uct || link.userInfo.isNotEmpty || link.hasPort
          ? null
          : link.replace(scheme: 'https');
    case 'tel':
      final number = Uri.decodeComponent(link.path)
          .replaceAll(RegExp(r'[\s().-]'), '');
      return RegExp(r'^\+?\d{3,15}$').hasMatch(number)
          ? Uri(scheme: 'tel', path: number)
          : null;
    case 'mailto':
      // Only the address: a page does not get to write the message.
      final address = Uri.decodeComponent(link.path).trim();
      return RegExp(r'^[^\s@,;?&]+@[^\s@,;?&]+\.[^\s@,;?&]+$').hasMatch(address)
          ? Uri(scheme: 'mailto', path: address)
          : null;
    default:
      return null;
  }
}

/// The part of a uct.ac.za or lib.uct.ac.za page that somebody wrote, without
/// menus and footer. Contacts and hours are often in its `aside.node__aside`.
///
/// Throws a [FormatException] when the page has no such part.
Element uctPage(Document document) {
  final article =
      document.querySelector('article.node--view-mode-full') ??
      document.querySelector('#block-blip-uct-mainpagecontent') ??
      document.querySelector('main .region-content') ??
      document.querySelector('.region-content');
  if (article == null) {
    throw const FormatException('No main content on this page');
  }
  // "Was this page helpful?", and the state of an accordion as a word.
  for (final extra in article.querySelectorAll(
    '.rw-paragraph--feedback-form--wrapper, .rw-paragraph--feedback-form, '
    '.field--name-field-toggle-open-closed',
  )) {
    extra.remove();
  }
  return article;
}

/// A piece of text, and what it is on the page. A line break is a "\n" in it.
@immutable
class LiveSpan {
  const LiveSpan(this.text, {this.link, this.strong = false});

  final String text;
  final Uri? link;
  final bool strong;

  @override
  bool operator ==(Object other) =>
      other is LiveSpan &&
      other.text == text &&
      other.link == link &&
      other.strong == strong;

  @override
  int get hashCode => Object.hash(text, link, strong);

  @override
  String toString() => link == null ? text : '$text <$link>';
}

String _joined(List<LiveSpan> spans) => spans.map((span) => span.text).join();

@immutable
sealed class LiveBlock {
  const LiveBlock();

  String get text;
}

final class LiveText extends LiveBlock {
  const LiveText(this.spans, {this.notice = false});

  final List<LiveSpan> spans;

  /// The page sets this apart as a warning or an announcement.
  final bool notice;

  @override
  String get text => _joined(spans);
}

final class LiveList extends LiveBlock {
  const LiveList(this.items, {this.numbered = false});

  final List<LiveItem> items;
  final bool numbered;

  @override
  String get text => items.map((item) => item.text).join('\n');
}

@immutable
class LiveItem {
  const LiveItem(this.spans, {this.nested});

  final List<LiveSpan> spans;

  /// The list inside this item.
  final LiveList? nested;

  String get text =>
      [_joined(spans), ?nested?.text].where((t) => t.isNotEmpty).join('\n');
}

final class LiveTable extends LiveBlock {
  const LiveTable(this.rows);

  /// Cells as text. A cell that spans columns or rows is repeated, so that a
  /// column means the same in every row.
  final List<List<String>> rows;

  @override
  String get text => rows.map((row) => row.join(' ')).join('\n');
}

/// A heading and what stands under it, up to the next heading.
@immutable
class LiveSection {
  const LiveSection({
    required this.heading,
    required this.level,
    required this.blocks,
  });

  /// Empty for what comes before the first heading.
  final String heading;

  /// 1 to 6 as on the page, one more than the heading above it for a question
  /// or a bold line, and 0 without a heading.
  final int level;
  final List<LiveBlock> blocks;

  String get text => blocks.map((block) => block.text).join('\n');
}

/// Reads [root] from top to bottom.
///
/// The question of an accordion counts as a heading. With [boldHeadings], so
/// does a short line that is bold from start to end.
List<LiveSection> sections(
  Element root,
  Uri base, {
  bool boldHeadings = false,
}) {
  final reader = _Reader(base, boldHeadings: boldHeadings)..read(root);
  return reader.finish();
}

class _Reader {
  _Reader(this.base, {this.boldHeadings = false});

  final Uri base;
  final bool boldHeadings;
  final _sections = <LiveSection>[];
  final _line = <LiveSpan>[];
  String _heading = '';
  int _level = 0;

  /// Of the last heading that was marked as one.
  int _marked = 1;
  List<LiveBlock> _blocks = [];

  static final _headingTag = RegExp(r'^h[1-6]$');

  List<LiveSection> finish() {
    _start('', 0);
    return _sections;
  }

  void _start(String heading, int level) {
    _endLine();
    if (_heading.isNotEmpty || _blocks.isNotEmpty) {
      _sections.add(
        LiveSection(heading: _heading, level: _level, blocks: _blocks),
      );
    }
    _heading = heading;
    _level = level;
    _blocks = [];
  }

  void _endLine({bool notice = false}) {
    final spans = _tidied(_line);
    _line.clear();
    if (spans.isEmpty) return;

    final text = _joined(spans);
    if (boldHeadings &&
        !notice &&
        text.length <= 80 &&
        !text.contains('\n') &&
        spans.every((span) => span.strong)) {
      _start(text.replaceFirst(RegExp(r':$'), ''), _marked + 1);
    } else {
      _blocks.add(LiveText(spans, notice: notice));
    }
  }

  void read(Node node, {Uri? link, bool strong = false, bool notice = false}) {
    if (node is Text) {
      _line.add(LiveSpan(node.text, link: link, strong: strong));
      return;
    }
    if (node is! Element || _hidden(node)) return;

    final name = node.localName ?? '';
    final question = node.classes.contains('uct-accordion__question');
    if (question || _headingTag.hasMatch(name)) {
      final heading = plain(node);
      if (heading.isEmpty) return;
      if (!question) _marked = int.parse(name[1]);
      _start(heading, question ? _marked + 1 : _marked);
      return;
    }

    // Pages also use tables for layout. A heading or a list in one is read as
    // what it is.
    final data =
        name == 'table' &&
        node.querySelector('h1, h2, h3, h4, h5, h6, ul, ol, table') == null;
    if (name == 'br') {
      _line.add(const LiveSpan('\n'));
    } else if (name == 'ul' || name == 'ol') {
      _endLine(notice: notice);
      final list = _list(node);
      if (list != null) _blocks.add(list);
    } else if (data) {
      _endLine(notice: notice);
      final rows = _table(node);
      if (rows.isNotEmpty) _blocks.add(LiveTable(rows));
    } else {
      final block = _ownLine.contains(name);
      if (block) _endLine(notice: notice);
      final inside =
          notice ||
          const {'messages', 'alert', 'note'}.any(node.classes.contains);
      for (final child in node.nodes) {
        read(
          child,
          link: name == 'a'
              ? safeLink(node.attributes['href'], base) ?? link
              : link,
          strong: strong || name == 'strong' || name == 'b',
          notice: inside,
        );
      }
      if (block) _endLine(notice: inside);
    }
  }

  static bool _hidden(Element node) =>
      node.attributes.containsKey('hidden') ||
      node.classes.contains('visually-hidden') ||
      node.classes.contains('hidden');

  LiveList? _list(Element list) {
    final items = <LiveItem>[];
    for (final item in list.children.where((e) => e.localName == 'li')) {
      final reader = _Reader(base);
      final nested = <LiveItem>[];
      var numbered = false;
      for (final node in item.nodes) {
        if (node is Element && const {'ul', 'ol'}.contains(node.localName)) {
          numbered |= node.localName == 'ol';
          nested.addAll(_list(node)?.items ?? const []);
        } else {
          reader.read(node);
        }
      }
      final spans = <LiveSpan>[];
      void add(List<LiveSpan> line) {
        if (spans.isNotEmpty) spans.add(const LiveSpan('\n'));
        spans.addAll(line);
      }

      for (final section in reader.finish()) {
        if (section.heading.isNotEmpty) {
          add([LiveSpan(section.heading, strong: true)]);
        }
        for (final block in section.blocks) {
          switch (block) {
            case LiveText(:final spans):
              add(spans);
            // A list that was wrapped in something else.
            case LiveList(items: final inner):
              nested.addAll(inner);
            case LiveTable():
              add([LiveSpan(block.text)]);
          }
        }
      }
      if (spans.isNotEmpty || nested.isNotEmpty) {
        items.add(
          LiveItem(
            spans,
            nested: nested.isEmpty
                ? null
                : LiveList(nested, numbered: numbered),
          ),
        );
      }
    }
    return items.isEmpty
        ? null
        : LiveList(items, numbered: list.localName == 'ol');
  }

  static List<List<String>> _table(Element table) {
    final rows = <List<String>>[];
    // Cells of earlier rows that reach into this one: how many rows are left.
    final reaching = <int, (int, String)>{};
    for (final row in table.querySelectorAll('tr').take(400)) {
      final cells = <String>[];
      void fromAbove() {
        while (reaching.containsKey(cells.length)) {
          final (left, text) = reaching.remove(cells.length)!;
          if (left > 1) reaching[cells.length] = (left - 1, text);
          cells.add(text);
        }
      }

      for (final cell in row.children) {
        if (cell.localName != 'td' && cell.localName != 'th') continue;
        fromAbove();
        final text = plain(cell);
        final columns = _span(cell, 'colspan', 20);
        final down = _span(cell, 'rowspan', 400);
        for (var i = 0; i < columns; i++) {
          if (down > 1) reaching[cells.length] = (down - 1, text);
          cells.add(text);
        }
      }
      fromAbove();
      if (cells.any((cell) => cell.isNotEmpty)) rows.add(cells);
    }
    return rows;
  }

  static int _span(Element cell, String name, int most) =>
      (int.tryParse(cell.attributes[name] ?? '') ?? 1).clamp(1, most);
}

/// Joins neighbours that look the same and tidies the space between them. A
/// line break stays one.
List<LiveSpan> _tidied(List<LiveSpan> line) {
  final result = <LiveSpan>[];
  var length = 0;
  // Nothing before the first word, and one space at most between two.
  var spaced = true;
  for (final span in line) {
    if (length >= _longestText) break;
    final broken = span.text == '\n';
    var text = broken ? '\n' : clean(span.text).replaceAll(RegExp(r'\s+'), ' ');
    if (spaced && !broken) text = text.trimLeft();
    if (text.isEmpty || (broken && result.isEmpty)) continue;

    text = _cut(text, _longestText - length);
    length += text.length;
    final last = result.lastOrNull;
    if (last == null ||
        !broken && (last.link != span.link || last.strong != span.strong)) {
      result.add(LiveSpan(text, link: span.link, strong: span.strong));
    } else {
      result.last = LiveSpan(
        broken ? '${last.text.trimRight()}\n' : last.text + text,
        link: last.link,
        strong: last.strong,
      );
    }
    spaced = text.endsWith(' ') || broken;
  }
  while (result.isNotEmpty) {
    final last = result.removeLast();
    final text = last.text.trimRight();
    if (text.isNotEmpty) {
      return result..add(LiveSpan(text, link: last.link, strong: last.strong));
    }
  }
  return result;
}
