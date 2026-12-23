import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

/// The element [tidyLecturerHtml] puts around links that stand on lines of
/// their own. Its children are plain links.
const linkRowsTag = 'ridge-links';

/// Attributes that carry a colour the lecturer chose, as a [LecturerInk] name.
const inkAttribute = 'data-ridge-ink', markAttribute = 'data-ridge-mark';

/// The colours a lecturer can mean something by. Which pigment each becomes is
/// up to the appearance.
enum LecturerInk { red, orange, yellow, green, blue, purple, pink }

/// Whether there is anything to read or see in [source].
bool lecturerHtmlIsEmpty(String source) {
  final root = html.parseFragment(source);
  for (final element in root.querySelectorAll('script,style,xml')) {
    element.remove();
  }
  return root.nodes.every(_blank);
}

/// What a lecturer typed or pasted, with the structure it was meant to have.
///
/// Amathuba's texts come out of its own editor, Word and old course pages.
/// Fonts, sizes and widths are left out, empty paragraphs that stood in for
/// space are dropped, and what only looked like a heading, a list or a layout
/// becomes one. The words stay as they are, and so does every link and picture.
///
/// [known] is what the page says already, such as the title. A first heading
/// that adds nothing to it is left out.
String tidyLecturerHtml(String source, {String known = ''}) {
  // Without any markup, the line breaks are all the structure there is.
  final text = source.contains('<') ? source : source.replaceAll('\n', '<br>');
  final root = html.parseFragment(text);
  _clean(root);
  final blocks = _arrange(_flow(root), top: true);
  _dropKnownTitle(blocks, known);
  while (blocks.lastOrNull?.localName == 'hr') {
    blocks.removeLast();
  }
  return blocks.map((block) => block.outerHtml).join();
}

// What may stay on an element. Everything else says how it looked elsewhere.
const _kept = {
  '*': {'id', 'dir', 'title', inkAttribute, markAttribute},
  'a': {'href', 'name'},
  'img': {'src', 'alt', 'width', 'height'},
  'ol': {'start', 'type', 'reversed'},
  'li': {'type', _marker, _level},
  'p': {_marker, _level},
  'td': {'colspan', 'rowspan'},
  'th': {'colspan', 'rowspan'},
};
const _marker = 'data-ridge-marker', _level = 'data-ridge-level';

/// Shown as they came: their own markup decides what they are.
const _foreign = {
  'audio',
  'details',
  'dl',
  'embed',
  'form',
  'iframe',
  'math',
  'object',
  'picture',
  'svg',
  'video',
};
const _media = 'img,iframe,video,audio,picture,object,embed,svg,math,input';

/// Elements that only hold others. Their text becomes paragraphs.
const _wrappers = {
  'address',
  'article',
  'aside',
  'body',
  'center',
  'dd',
  'div',
  'dt',
  'fieldset',
  'figcaption',
  'figure',
  'footer',
  'header',
  'hgroup',
  'main',
  'nav',
  'p',
  'section',
};
const _headings = {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'};
const _blocks = {
  ..._wrappers,
  ..._headings,
  'audio',
  'blockquote',
  'details',
  'dl',
  'form',
  'hr',
  'iframe',
  'li',
  'ol',
  'pre',
  'table',
  'ul',
  'video',
};

String _textOf(dom.Node node) => (node.text ?? '')
    .replaceAll(RegExp(r'[\s\u00a0\u200b\ufeff]+'), ' ')
    .trim();

bool _blank(dom.Node node) =>
    _textOf(node).isEmpty &&
    (node is! dom.Element ||
        node.localName != 'hr' &&
            !_foreign.contains(node.localName) &&
            node.localName != 'img' &&
            node.querySelector('$_media,hr') == null);

/// Gives [tag] the children and attributes of [from], and takes its place.
dom.Element _become(dom.Element from, String tag) {
  final to = dom.Element.tag(tag);
  to.attributes.addAll(from.attributes);
  from.reparentChildren(to);
  if (from.parentNode != null) from.replaceWith(to);
  return to;
}

void _unwrap(dom.Element element) {
  final parent = element.parentNode!;
  while (element.nodes.isNotEmpty) {
    parent.insertBefore(element.nodes.first, element);
  }
  element.remove();
}

void _wrapInside(dom.Element element, String tag) {
  final inner = dom.Element.tag(tag);
  element.reparentChildren(inner);
  element.append(inner);
}

/// Turns looks into meaning, from the inside out.
void _clean(dom.Node parent) {
  for (final node in parent.nodes.toList()) {
    if (node is dom.Text) {
      // Spaces typed for looks. One between two words stays unbroken.
      node.text = node.data.replaceAll(
        RegExp(r'\s*\u00a0[\s\u00a0]+|\s+\u00a0'),
        ' ',
      );
      continue;
    }
    if (node is! dom.Element) {
      node.remove();
      continue;
    }
    final name = node.localName!;
    if (const {
      'link',
      'meta',
      'script',
      'style',
      'title',
      'xml',
    }.contains(name)) {
      node.remove();
      continue;
    }
    final style = _styleOf(node);
    if (style['display'] == 'none' || style['mso-hide'] == 'all') {
      node.remove();
      continue;
    }
    if (_foreign.contains(name)) {
      _undress(node);
      continue;
    }

    if (name == linkRowsTag) {
      _clean(node);
      _unwrap(node);
      continue;
    }
    _readWordList(node, style);
    if (name != 'pre') _clean(node);
    _translate(node, style);
  }
}

/// The same for elements that keep their own structure.
void _undress(dom.Element element) {
  if (const {'math', 'svg'}.contains(element.localName)) return;
  for (final inner in element.querySelectorAll('script,style')) {
    inner.remove();
  }
  for (final each in [element, ...element.querySelectorAll('*')]) {
    each.attributes.removeWhere(
      (key, _) =>
          '$key'.startsWith('on') ||
          const {'bgcolor', 'class', 'color', 'face', 'style'}.contains(key),
    );
  }
}

Map<String, String> _styleOf(dom.Element element) => {
  for (final rule in (element.attributes['style'] ?? '').split(';'))
    if (rule.split(':') case [final name, ...final value] when value.isNotEmpty)
      name.trim().toLowerCase(): value.join(':').trim().toLowerCase(),
};

/// Word writes a list as paragraphs with the bullet typed in front, in a span
/// that browsers other than its own are told to ignore.
void _readWordList(dom.Element element, Map<String, String> style) {
  final list = style['mso-list'];
  if (list == null || list == 'none' || list == 'ignore') return;
  final marker = element
      .querySelectorAll('[style]')
      .where((child) => _styleOf(child)['mso-list'] == 'ignore')
      .firstOrNull;
  if (marker == null) return;
  element.attributes[_marker] = _textOf(marker);
  element.attributes[_level] =
      RegExp(r'level(\d+)').firstMatch(list)?.group(1) ?? '1';
  marker.remove();
}

void _translate(dom.Element element, Map<String, String> style) {
  final name = element.localName!;
  final heavy = RegExp(r'^(bold|bolder|[6-9]00)$');
  if (name != 'th' && heavy.hasMatch(style['font-weight'] ?? '')) {
    _wrapInside(element, 'strong');
  }
  if (style['font-style'] == 'italic') _wrapInside(element, 'em');
  if ((style['text-decoration'] ?? style['text-decoration-line'] ?? '')
      .contains('line-through')) {
    _wrapInside(element, 's');
  }
  if (const {'super': 'sup', 'sub': 'sub'}[style['vertical-align']]
      case final tag? when !_blocks.contains(name)) {
    _wrapInside(element, tag);
  }
  final counted = const {
    'lower-alpha': 'a',
    'lower-latin': 'a',
    'upper-alpha': 'A',
    'upper-latin': 'A',
    'lower-roman': 'i',
    'upper-roman': 'I',
  }[style['list-style-type']];
  if (name == 'ol' && counted != null) element.attributes['type'] = counted;

  final ink = _inkOf(style['color'] ?? element.attributes['color']);
  final mark = _inkOf(
    style['background-color'] ??
        style['background'] ??
        element.attributes['bgcolor'],
    background: true,
  );
  final kept = {...?_kept['*'], ...?_kept[name]};
  element.attributes.removeWhere(
    (key, _) =>
        !kept.contains(key) || key == inkAttribute || key == markAttribute,
  );
  // Blue words that lead nowhere look like a link.
  if (ink == LecturerInk.blue && name != 'a' && !_blocks.contains(name)) {
    _wrapInside(element, 'strong');
  } else if (ink != null && ink != LecturerInk.blue && name != 'a') {
    element.attributes[inkAttribute] = ink.name;
  }
  if (mark != null) element.attributes[markAttribute] = mark.name;

  // An underline reads as a link too, so it becomes the other emphasis.
  if (name == 'u') _become(element, 'strong');
  if (name.contains(':') ||
      (const {'span', 'font', 'big', 'small', 'tt', 'label'}.contains(name) &&
          element.attributes.isEmpty)) {
    _unwrap(element);
  }
}

const _named = {
  'blue': LecturerInk.blue,
  'brown': LecturerInk.orange,
  'crimson': LecturerInk.red,
  'cyan': LecturerInk.blue,
  'darkblue': LecturerInk.blue,
  'darkgreen': LecturerInk.green,
  'darkorange': LecturerInk.orange,
  'darkred': LecturerInk.red,
  'deeppink': LecturerInk.pink,
  'firebrick': LecturerInk.red,
  'fuchsia': LecturerInk.pink,
  'gold': LecturerInk.yellow,
  'green': LecturerInk.green,
  'hotpink': LecturerInk.pink,
  'lightblue': LecturerInk.blue,
  'lightgreen': LecturerInk.green,
  'lightyellow': LecturerInk.yellow,
  'lime': LecturerInk.green,
  'magenta': LecturerInk.pink,
  'maroon': LecturerInk.red,
  'navy': LecturerInk.blue,
  'orange': LecturerInk.orange,
  'orangered': LecturerInk.orange,
  'pink': LecturerInk.pink,
  'purple': LecturerInk.purple,
  'red': LecturerInk.red,
  'royalblue': LecturerInk.blue,
  'tomato': LecturerInk.red,
  'violet': LecturerInk.purple,
  'yellow': LecturerInk.yellow,
};

/// The colour in [css], or null for the black, white and grey every editor
/// writes without being asked.
LecturerInk? _inkOf(String? css, {bool background = false}) {
  final value = css?.trim().toLowerCase();
  if (value == null || value.isEmpty) return null;

  int red, green, blue;
  final hex = RegExp(r'#([0-9a-f]{6}|[0-9a-f]{3})\b').firstMatch(value)?[1];
  final parts = RegExp(r'rgba?\(\s*(\d+)[\s,]+(\d+)[\s,]+(\d+)')
      .firstMatch(value);
  if (hex != null) {
    final full = hex.length == 6
        ? hex
        : hex.split('').map((digit) => digit * 2).join();
    final number = int.parse(full, radix: 16);
    (red, green, blue) = (number >> 16, number >> 8 & 255, number & 255);
  } else if (parts != null) {
    (red, green, blue) = (
      int.parse(parts[1]!),
      int.parse(parts[2]!),
      int.parse(parts[3]!),
    );
  } else {
    return _named[RegExp(r'^[a-z]+').stringMatch(value)];
  }

  final channels = [red, green, blue]..sort();
  final most = channels.last, spread = most - channels.first;
  // Too pale, too dark or too grey to have been chosen.
  if (spread < (background ? 22 : 48) || most < 60) return null;
  final hue = switch (most) {
    _ when most == red => (green - blue) / spread * 60,
    _ when most == green => (blue - red) / spread * 60 + 120,
    _ => (red - green) / spread * 60 + 240,
  };
  return switch (hue < 0 ? hue + 360 : hue) {
    < 16 || >= 346 => LecturerInk.red,
    < 42 => LecturerInk.orange,
    < 68 => LecturerInk.yellow,
    < 170 => LecturerInk.green,
    < 255 => LecturerInk.blue,
    < 300 => LecturerInk.purple,
    _ => LecturerInk.pink,
  };
}

/// One line of running text, before it is known what kind of line it is.
class _Line {
  _Line(this.nodes, {required this.opens, this.marker, this.level = 1});

  final List<dom.Node> nodes;

  /// Starts a paragraph instead of continuing one.
  bool opens;

  /// The bullet or number in front of it: Word's own, or a typed one.
  String? marker;
  int level;

  String get text => _textOf(dom.Element.tag('p')..nodes.addAll(_copies));

  Iterable<dom.Node> get _copies => nodes.map((node) => node.clone(true));

  Iterable<dom.Node> get said => nodes.where((node) => !_blank(node));

  /// Everything in it is emphasised.
  bool get strong {
    bool heavy(dom.Node node) =>
        _textOf(node).isEmpty ||
        node is dom.Element &&
            (const {'strong', 'b'}.contains(node.localName) ||
                node.nodes.isNotEmpty && node.nodes.every(heavy));
    return said.isNotEmpty && nodes.every(heavy);
  }

  bool get plain => !said.any(
    (node) =>
        node is dom.Element &&
        (const {'a', 'img', ..._foreign}.contains(node.localName) ||
            node.querySelector('a,$_media') != null),
  );
}

/// Everything under [parent] as lines of text and whole blocks, in order.
List<Object> _flow(dom.Node parent, {Map<Object, String> look = const {}}) {
  final out = <Object>[];
  var line = <dom.Node>[];
  var opens = true;
  final marker = parent.attributes[_marker];
  final level = int.tryParse(parent.attributes[_level] ?? '') ?? 1;

  void close({required bool paragraph}) {
    if (line.any((node) => !_blank(node))) {
      out.add(
        _Line(
          look.isEmpty
              ? line
              : [
                  dom.Element.tag('span')
                    ..attributes.addAll(look)
                    ..nodes.addAll(line),
                ],
          opens: opens,
          marker: opens ? marker : null,
          level: level,
        ),
      );
      opens = paragraph;
    } else if (line.isNotEmpty || !paragraph) {
      // An empty line: space between paragraphs.
      opens = true;
    }
    opens |= paragraph;
    line = [];
  }

  void inline(dom.Node node) {
    if (node is dom.Element && node.localName == 'br') {
      node.remove();
      close(paragraph: false);
      return;
    }
    // `<strong>Heading<br>text</strong>` is two lines, both strong.
    if (node is dom.Element &&
        !_foreign.contains(node.localName) &&
        node.querySelector('br') != null) {
      for (final piece in _split(node)) {
        inline(piece);
      }
      return;
    }
    node.remove();
    line.add(node);
  }

  for (final node in parent.nodes.toList()) {
    final element = node is dom.Element ? node : null;
    final name = element?.localName;
    final holds =
        element != null &&
        !_foreign.contains(name) &&
        (_blocks.contains(name) ||
            element.querySelector(_blocks.join(',')) != null);
    if (!holds && (element == null || !_blocks.contains(name))) {
      inline(node);
      continue;
    }

    close(paragraph: true);
    if (name == 'ul' || name == 'ol') {
      out.addAll(_list(element));
    } else if (name == 'table') {
      out.addAll(_table(element));
    } else if (_headings.contains(name)) {
      out.addAll(_heading(element));
    } else if (name == 'blockquote') {
      final inside = _arrange(_flow(element));
      if (inside.isNotEmpty) {
        out.add(dom.Element.tag('blockquote')..nodes.addAll(inside));
      }
    } else if (name == 'hr') {
      if (out.isNotEmpty &&
          !(out.last is dom.Element &&
              (out.last as dom.Element).localName == 'hr')) {
        out.add(dom.Element.tag('hr'));
      }
    } else if (name == 'pre' || _foreign.contains(name)) {
      element.remove();
      if (!_blank(element)) out.add(element);
    } else {
      final own = {
        ...look,
        for (final key in const [inkAttribute, markAttribute])
          key: ?element.attributes[key],
      };
      final inside = _flow(element, look: own);
      if (inside.firstOrNull case final _Line first) first.opens = true;
      out.addAll(inside);
    }
  }
  close(paragraph: true);
  return out;
}

/// The parts of [element] between its line breaks, each inside a copy of it.
List<dom.Node> _split(dom.Element element) {
  final parts = <dom.Node>[];
  dom.Element shell() => element.clone(false);
  var part = shell();
  void close() {
    if (part.nodes.isNotEmpty) parts.add(part);
    part = shell();
  }

  for (final node in element.nodes.toList()) {
    final pieces = node is dom.Element && node.querySelector('br') != null
        ? _split(node)
        : [node];
    for (final piece in pieces) {
      if (piece is dom.Element && piece.localName == 'br') {
        close();
        parts.add(dom.Element.tag('br'));
      } else {
        piece.remove();
        part.append(piece);
      }
    }
  }
  close();
  return parts;
}

List<Object> _heading(dom.Element element) {
  final lines = _flow(_become(element.clone(true), 'div'));
  // Some texts are one long "heading", because it looked bigger that way.
  if (lines.length != 1 ||
      lines.single is! _Line ||
      _textOf(element).length > 120) {
    return lines;
  }
  return [
    dom.Element.tag(
      const {'h1', 'h2', 'h3'}.contains(element.localName) ? 'h3' : 'h4',
    )..nodes.addAll(_softened((lines.single as _Line).nodes)),
  ];
}

/// Without the emphasis and colour a heading has already.
Iterable<dom.Node> _softened(List<dom.Node> nodes) {
  final shell = dom.Element.tag('div')..nodes.addAll(nodes);
  for (final element in shell.querySelectorAll('strong,b,span')) {
    _unwrap(element);
  }
  return shell.nodes.toList().map((node) => node..remove());
}

List<Object> _list(dom.Element element) {
  final list = dom.Element.tag(element.localName!);
  list.attributes.addAll(element.attributes);
  for (final node in element.nodes.toList()) {
    if (_blank(node)) continue;
    final nested =
        node is dom.Element && const {'ul', 'ol'}.contains(node.localName);
    final item = dom.Element.tag('li')
      ..nodes.addAll(nested ? _list(node).cast<dom.Element>() : _inside(node));
    if (item.nodes.isEmpty) continue;
    // A list straight inside a list belongs to the item before it.
    if (nested && list.nodes.isNotEmpty) {
      list.nodes.last.nodes.addAll(item.nodes.toList());
    } else {
      list.append(item);
    }
  }
  return [if (list.nodes.isNotEmpty) list];
}

/// What stands inside [node], without a paragraph around a single line.
List<dom.Node> _inside(dom.Node node) {
  final holder =
      node is dom.Element && const {'li', 'td', 'th'}.contains(node.localName)
      ? node
      : (dom.Element.tag('li')..append(node..remove()));
  final look = {
    for (final key in const [inkAttribute]) key: ?holder.attributes[key],
  };
  final blocks = _arrange(_flow(holder, look: look));
  if (blocks.isEmpty) return const [];
  final [first, ...rest] = blocks;
  return first.localName == 'p' &&
          (rest.isEmpty || const {'ul', 'ol'}.contains(rest.first.localName))
      ? [...first.nodes.toList().map((node) => node..remove()), ...rest]
      : blocks;
}

/// A table of facts keeps its rows and columns. One that only put things next
/// to each other gives them back.
List<Object> _table(dom.Element element) {
  final nested = element.querySelector('td table, th table') != null;
  final rows = [
    for (final row in element.querySelectorAll('tr'))
      if (nested || _tableOf(row) == element)
        [
          for (final cell in row.children)
            if (cell.localName == 'td' || cell.localName == 'th') cell,
        ],
  ].where((cells) => cells.any((cell) => !_blank(cell))).toList();
  if (nested || rows.every((cells) => cells.length < 2)) {
    // The rows of a nested table are inside a cell of the outer one as well.
    final outer = [
      for (final row in element.querySelectorAll('tr'))
        if (_tableOf(row) == element)
          for (final cell in row.children) cell,
    ];
    return [for (final cell in outer) ..._flow(cell)];
  }

  final spans = element.querySelector('[colspan],[rowspan]') != null;
  final width = rows.fold(
    0,
    (most, row) => row.length > most ? row.length : most,
  );
  final empty = {
    if (!spans)
      for (var i = 0; i < width; i++)
        if (rows.every((row) => i >= row.length || _blank(row[i]))) i,
  };
  final head =
      rows.length > 1 &&
      rows.first.where((cell) => !_blank(cell)).length > 1 &&
      rows.first.every(
        (cell) =>
            _blank(cell) ||
            cell.localName == 'th' ||
            _flow(cell.clone(true))
                .every((part) => part is _Line && part.strong),
      );
  final table = dom.Element.tag('table');
  for (final (index, row) in rows.indexed) {
    final line = dom.Element.tag('tr');
    for (final (column, cell) in row.indexed) {
      if (empty.contains(column)) continue;
      final header = head && index == 0;
      line.append(
        dom.Element.tag(header ? 'th' : 'td')
          ..attributes.addAll({
            for (final key in const ['colspan', 'rowspan', markAttribute])
              key: ?cell.attributes[key],
          })
          ..nodes.addAll(header ? _softened(_inside(cell)) : _inside(cell)),
      );
    }
    table.append(line);
  }
  final caption = element.querySelector('caption');
  return [if (caption != null) ..._flow(caption), table];
}

dom.Element? _tableOf(dom.Element row) {
  var parent = row.parent;
  while (parent != null && parent.localName != 'table') {
    parent = parent.parent;
  }
  return parent;
}

final _bullet = RegExp(r'^[-–—•·*▪●○◦➢✓§]\s*(?=\S)|^o\s+(?=\S)');
final _number = RegExp(r'^\(?(\d{1,2}|[a-zA-Z])[.)]\s+(?=\S)');

/// Lines and blocks as paragraphs, headings, lists and rows of links.
///
/// Links only get rows of their own at the [top], not inside a list or a cell.
List<dom.Element> _arrange(List<Object> parts, {bool top = false}) {
  _findTypedLists(parts);
  final out = <dom.Element>[];
  // The paragraph or list that the next line may continue.
  dom.Element? open;
  for (final (index, part) in parts.indexed) {
    if (part is! _Line) {
      open = null;
      final block = part as dom.Element;
      _addLinks(block);
      if (top && _onlyLinks(block)) {
        _addRows(out, block.querySelectorAll('a'));
      } else {
        out.add(block);
      }
      continue;
    }

    if (part.marker case final marker?) {
      if (open == null || !const {'ul', 'ol'}.contains(open.localName)) {
        open = dom.Element.tag(_isNumber(marker) ? 'ol' : 'ul');
        _startAt(open, marker);
        out.add(open);
      }
      _addItem(open, part);
      continue;
    }

    final next = index + 1 < parts.length ? parts[index + 1] : null;
    if (top && part.opens && _isHeading(part, next)) {
      out.add(dom.Element.tag('h3')..nodes.addAll(_softened(part.nodes)));
      if (next is _Line) next.opens = true;
      open = null;
      continue;
    }

    final link = top ? _loneLink(part) : null;
    if (link != null &&
        (part.opens || out.lastOrNull?.localName == linkRowsTag) &&
        (next is! _Line || next.opens || _loneLink(next) != null)) {
      _addRows(out, [link]);
      open = null;
      if (next is _Line && _loneLink(next) == null) next.opens = true;
      continue;
    }

    if (part.opens || open == null || open.localName != 'p') {
      open = dom.Element.tag('p');
      out.add(open);
    } else {
      open.append(dom.Element.tag('br'));
    }
    open.nodes.addAll(part.nodes);
  }
  for (final block in out) {
    if (block.localName == 'p') {
      _addLinks(block);
      _trim(block);
    }
  }
  return out;
}

/// Two lines or more that begin with the same bullet, or count on from each
/// other, are a list somebody typed by hand.
void _findTypedLists(List<Object> parts) {
  String? bullet(Object part) => part is _Line && part.marker == null
      ? _bullet.stringMatch(part.text)?.trim()
      : null;
  int? number(Object part) =>
      part is! _Line || part.marker != null || part.strong
      ? null
      : switch (_number.firstMatch(part.text)?[1]) {
          null => null,
          final value => int.tryParse(value) ?? value.codeUnitAt(0),
        };

  for (var i = 0; i < parts.length; i++) {
    var end = i + 1;
    if (bullet(parts[i]) case final mark?) {
      while (end < parts.length && bullet(parts[end]) == mark) {
        end++;
      }
    } else if (number(parts[i]) case final first?) {
      while (end < parts.length && number(parts[end]) == first + end - i) {
        end++;
      }
    }
    if (end - i < 2) continue;
    for (final part in parts.sublist(i, end).cast<_Line>()) {
      final typed =
          (_bullet.firstMatch(part.text) ?? _number.firstMatch(part.text))![0]!;
      part.marker = typed.trim();
      _cut(part.nodes, typed.trim().length);
    }
    i = end - 1;
  }
}

/// Takes [count] visible characters off the start of [nodes].
int _cut(List<dom.Node> nodes, int count) {
  for (final node in nodes) {
    if (count == 0) break;
    if (node is dom.Text) {
      var at = 0;
      while (at < node.data.length && count > 0) {
        if (node.data[at].trim().isNotEmpty) count--;
        at++;
      }
      node.text = node.data.substring(at).trimLeft();
    } else {
      count = _cut(node.nodes, count);
    }
  }
  return count;
}

bool _isNumber(String marker) =>
    RegExp(r'^\(?([0-9]+|[a-zA-Z]|[ivxIVX]+)[.)]$').hasMatch(marker);

void _startAt(dom.Element list, String marker) {
  if (list.localName != 'ol') return;
  final value = marker.replaceAll(RegExp('[^0-9a-zA-Z]'), '');
  final number = int.tryParse(value);
  if (number != null) {
    if (number != 1) list.attributes['start'] = '$number';
    return;
  }
  final upper = value == value.toUpperCase();
  final roman = value.toLowerCase() == 'i';
  list.attributes['type'] = roman ? (upper ? 'I' : 'i') : (upper ? 'A' : 'a');
  if (!roman && value.length == 1) {
    final place = value.toLowerCase().codeUnitAt(0) - 96;
    if (place != 1) list.attributes['start'] = '$place';
  }
}

/// Puts a line in the list at the depth Word gave it.
void _addItem(dom.Element list, _Line line) {
  var target = list;
  for (var depth = 1; depth < line.level && target.nodes.isNotEmpty; depth++) {
    final item = target.nodes.last as dom.Element;
    final inner = item.children.lastOrNull;
    if (inner != null && const {'ul', 'ol'}.contains(inner.localName)) {
      target = inner;
    } else {
      final made = dom.Element.tag(_isNumber(line.marker!) ? 'ol' : 'ul');
      _startAt(made, line.marker!);
      item.append(made);
      target = made;
    }
  }
  final item = dom.Element.tag('li')..nodes.addAll(line.nodes);
  _addLinks(item);
  _trim(item);
  target.append(item);
}

/// A short emphasised line with something under it.
bool _isHeading(_Line line, Object? next) {
  if (next == null || !line.plain || !line.strong) return false;
  final text = line.text;
  if (text.length > 80 || text.split(' ').length > 12) return false;
  // "1. Background." is one. "No card, no test." is a warning.
  if (RegExp(r'[.!,;]$').hasMatch(text) && !_number.hasMatch(text)) {
    return false;
  }
  return next is! _Line || !next.strong;
}

dom.Element? _loneLink(_Line line) {
  if (line.marker != null) return null;
  var said = line.said.toList();
  while (said.length == 1 &&
      said.single is dom.Element &&
      const {
        'strong',
        'b',
        'em',
        'i',
        'span',
      }.contains((said.single as dom.Element).localName)) {
    said = said.single.nodes.where((node) => !_blank(node)).toList();
  }
  if (said case [final dom.Text text]) return _addressAlone(_textOf(text));
  return said.length == 1 && _isLink(said.single)
      ? said.single as dom.Element
      : null;
}

/// Whether [node] is a link Ridge opens. Any other stays where it is, inside
/// the text, and is treated there as it always was.
bool _isLink(dom.Node node) {
  if (node is! dom.Element || node.localName != 'a') return false;
  final href = node.attributes['href']?.trim() ?? '';
  return href.isNotEmpty &&
      !href.startsWith('#') &&
      const {'', 'https', 'mailto'}.contains(Uri.tryParse(href)?.scheme) &&
      node.querySelector(_media) == null &&
      _textOf(node).isNotEmpty;
}

bool _onlyLinks(dom.Element list) =>
    const {'ul', 'ol'}.contains(list.localName) &&
    list.children.isNotEmpty &&
    list.children.every((item) {
      final said = item.nodes.where((node) => !_blank(node)).toList();
      return said.length == 1 && _isLink(said.single);
    });

void _addRows(List<dom.Element> out, Iterable<dom.Element> links) {
  if (out.lastOrNull?.localName != linkRowsTag) {
    out.add(dom.Element.tag(linkRowsTag));
  }
  for (final link in links.toList()) {
    out.last.append(
      dom.Element.tag('a')
        ..attributes['href'] = link.attributes['href']!
        ..text = _textOf(link),
    );
  }
}

final _address = RegExp(
  r'https://[^\s<>"]+|[\w.+-]+@[\w-]+(?:\.[\w-]+)+',
  caseSensitive: false,
);

/// An address without the punctuation of the sentence around it.
String _bare(String address) {
  var value = address.replaceFirst(RegExp(r'''[.,;:!?'"’”]+$'''), '');
  // A bracket that opened inside the address closes inside it.
  while (value.endsWith(')') &&
      ')'.allMatches(value).length > '('.allMatches(value).length) {
    value = value.substring(0, value.length - 1);
  }
  return value;
}

String _target(String address) =>
    address.contains('://') ? address : 'mailto:$address';

dom.Element? _addressAlone(String text) {
  final match = _address.matchAsPrefix(text);
  if (match == null || match.end != text.length) return null;
  final address = _bare(text);
  return dom.Element.tag('a')
    ..attributes['href'] = _target(address)
    ..text = address;
}

/// Makes addresses in running text open, and shows long ones by where they go.
void _addLinks(dom.Node parent) {
  for (final node in parent.nodes.toList()) {
    if (node is dom.Element) {
      if (node.localName == 'a') {
        final text = _textOf(node);
        if (_looksLikeAddress(text) && node.querySelector(_media) == null) {
          node.text = shortAddress(text);
        }
      } else if (!_foreign.contains(node.localName) &&
          !const {'code', 'pre', linkRowsTag}.contains(node.localName)) {
        _addLinks(node);
      }
      continue;
    }
    if (node is! dom.Text) continue;
    var rest = node.data;
    var match = _address.firstMatch(rest);
    if (match == null) continue;
    while (match != null) {
      final address = _bare(match[0]!);
      parent.insertBefore(dom.Text(rest.substring(0, match.start)), node);
      parent.insertBefore(
        dom.Element.tag('a')
          ..attributes['href'] = _target(address)
          ..text = shortAddress(address),
        node,
      );
      rest = rest.substring(match.start + address.length);
      match = _address.firstMatch(rest);
    }
    node.text = rest;
  }
}

bool _looksLikeAddress(String text) =>
    RegExp(r'^(https?://|www\.)\S+$', caseSensitive: false).hasMatch(text);

/// "forms.office.com/…" for an address nobody can read. Short ones stay whole.
String shortAddress(String address) {
  final bare = address
      .replaceFirst(RegExp(r'^https?://', caseSensitive: false), '')
      .replaceFirst(RegExp(r'^www\.', caseSensitive: false), '')
      .replaceFirst(RegExp(r'/$'), '');
  return bare.length <= 34 ? bare : '${bare.split(RegExp('[/?#]')).first}/…';
}

/// Leaves no space at either end.
void _trim(dom.Element element) {
  while (element.nodes.isNotEmpty) {
    final first = element.nodes.first;
    if (first is dom.Text) {
      first.text = first.data.trimLeft();
      if (first.data.isNotEmpty) break;
    } else if (!_blank(first) || (first as dom.Element).id.isNotEmpty) {
      break;
    }
    first.remove();
  }
  while (element.nodes.isNotEmpty) {
    final last = element.nodes.last;
    if (last is dom.Text) {
      last.text = last.data.trimRight();
      if (last.data.isNotEmpty) break;
    } else if (!_blank(last) || (last as dom.Element).id.isNotEmpty) {
      break;
    }
    last.remove();
  }
}

/// Leaves out a title that the page has at its top, with or without the course
/// code. A title that says more stays.
void _dropKnownTitle(List<dom.Element> blocks, String known) {
  if (known.isEmpty || blocks.length < 2) return;
  final first = blocks.first;
  final alone =
      first.localName == 'h3' ||
      first.localName == 'h4' ||
      first.localName == 'p' &&
          first.nodes.length == 1 &&
          const {'strong', 'b'}.contains(first.children.firstOrNull?.localName);
  if (!alone) return;
  Set<String> words(String text) =>
      RegExp(r'[a-z0-9]+')
          .allMatches(text.toLowerCase())
          .map((m) => m[0]!)
          .toSet();
  final extra = words(_textOf(first)).difference(words(known));
  if (extra.every((word) => RegExp(r'^[a-z]{3}\d{4}[a-z]?$').hasMatch(word))) {
    first.remove();
    blocks.removeAt(0);
  }
}

/// One cell of a [LecturerTable].
class LecturerCell {
  const LecturerCell(this.html, this.text, {this.repeats = false, this.ink});

  static const empty = LecturerCell('', '');

  final String html;
  final String text;

  /// Said once in the row above and valid here too.
  final bool repeats;

  /// The colour behind it, if the lecturer gave it one.
  final LecturerInk? ink;

  bool get isEmpty => html.isEmpty;
}

/// The rows of a table, with every merged cell written out in the places it
/// covers, so that each row can be read by itself.
class LecturerTable {
  LecturerTable._(this.header, this.rows);

  factory LecturerTable.of(dom.Element table) {
    final grid = <List<LecturerCell>>[];
    final headed = <bool>[];
    final below = <(int, int), LecturerCell>{};
    for (final (y, row) in table.querySelectorAll('tr').indexed) {
      final cells = <LecturerCell>[];
      void covered() {
        var cell = below.remove((y, cells.length));
        while (cell != null) {
          cells.add(cell);
          cell = below.remove((y, cells.length));
        }
      }

      covered();
      for (final cell in row.children) {
        int span(String key) =>
            (int.tryParse(cell.attributes[key] ?? '') ?? 1).clamp(1, 40);
        final own = LecturerCell(
          cell.innerHtml.trim(),
          _textOf(cell),
          ink: LecturerInk.values
              .where((ink) => ink.name == cell.attributes[markAttribute])
              .firstOrNull,
        );
        final again = LecturerCell(
          own.html,
          own.text,
          repeats: true,
          ink: own.ink,
        );
        for (var x = 0; x < span('colspan'); x++) {
          for (var down = 1; down < span('rowspan'); down++) {
            below[(y + down, cells.length)] = again;
          }
          cells.add(x == 0 ? own : again);
        }
        covered();
      }
      grid.add(cells);
      headed.add(
        row.children.isNotEmpty &&
            row.children.every((cell) => cell.localName == 'th'),
      );
    }
    final width = grid.fold(
      0,
      (most, row) => row.length > most ? row.length : most,
    );
    for (final row in grid) {
      while (row.length < width) {
        row.add(LecturerCell.empty);
      }
    }
    final top = headed.takeWhile((is_) => is_).length;
    return LecturerTable._(
      top == 0 || top == grid.length
          ? const []
          : [
              for (var x = 0; x < width; x++)
                {
                  for (final row in grid.take(top))
                    if (row[x].text.isNotEmpty) row[x].text,
                }.join(', '),
            ],
      top == grid.length ? grid : grid.sublist(top),
    );
  }

  /// One name for each column, or nothing when the table gives none.
  final List<String> header;
  final List<List<LecturerCell>> rows;

  int get columns => rows.isEmpty ? 0 : rows.first.length;

  /// Two columns without a heading: a name and what belongs to it.
  bool get pairs => header.isEmpty && columns == 2;

  /// A row that is one merged cell, which names the rows under it.
  static bool isDivider(List<LecturerCell> row) =>
      !row.first.isEmpty &&
      row.skip(1).every((cell) => cell.repeats && cell.html == row.first.html);
}
