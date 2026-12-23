import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/documents/public_documents.dart';
import '../../data/live/live_html.dart' show clean, safeLink;
import '../../theme/ridge_theme.dart';
import '../common.dart' show linkLeaves, openLink;
import 'ridge_avatar.dart';
import 'ridge_press.dart';

/// Who wrote something and when, under the title of a page that shows it.
///
/// Give it to [RidgePage.header] together with the writer's `paint`, or place
/// it at the top of a card with [paint] set.
class RidgeByline extends StatelessWidget implements PreferredSizeWidget {
  const RidgeByline({
    super.key,
    required this.name,
    this.detail,
    this.icon,
    this.photo,
    this.paint,
    this.trailing,
  });

  final String name;

  /// When, and to whom if that is known: "Friday 23 October, 09:12".
  final String? detail;

  /// For an office or a service. A person gets initials.
  final IconData? icon;

  /// A real picture of the writer. It fades in over the initials or icon,
  /// which stay if it never arrives.
  final ImageProvider? photo;

  /// The writer's pigment when this sits on paper. Leave null on paint.
  final RidgePaint? paint;
  final Widget? trailing;

  @override
  Size get preferredSize => const Size.fromHeight(74);

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final paint = this.paint;
    final ink = paint == null ? Colors.white : c.ink;
    final ink2 = paint == null ? Colors.white.withValues(alpha: .86) : c.ink2;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: Row(
        children: [
          RidgeAvatar(name, icon: icon, photo: photo, paint: paint),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.label.copyWith(color: ink),
                ),
                if (detail != null)
                  Text(
                    detail!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.meta.copyWith(color: ink2),
                  ),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    );
  }
}

/// Words to read, to select and to hear.
///
/// A list item is one stop for a screen reader unless something in it says
/// otherwise. So without this a whole text, the heading below it and a button
/// after that are read as one long button. In here every paragraph, heading
/// and link is a stop of its own.
class RidgeWords extends StatelessWidget {
  const RidgeWords({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SelectionArea(
    child: Semantics(container: true, explicitChildNodes: true, child: child),
  );
}

/// Plain text someone else wrote, set for reading: roomy lines, real paragraph
/// gaps, and selectable from start to end.
///
/// [RidgeProse.structured] also reads what the author could only hint at with
/// characters: headings, lists, "Venue: ..." lines, web and e-mail addresses
/// and phone numbers. It never changes, moves or drops a word.
class RidgeProse extends StatelessWidget {
  const RidgeProse(this.text, {super.key})
    : structured = false,
      links = const [],
      onLink = null;

  const RidgeProse.structured(
    this.text, {
    super.key,
    this.links = const [],
    this.onLink,
  }) : structured = true;

  final String text;
  final bool structured;

  /// Words of [text] that were links before it became plain text, in order.
  /// The words themselves become the link again.
  final List<({String label, String url})> links;

  /// Opens a link somewhere else than in the phone's browser, dialler or mail
  /// app.
  final void Function(BuildContext context, Uri link)? onLink;

  static TextStyle _style(BuildContext context) =>
      context.type.body.copyWith(height: 1.62);

  @override
  Widget build(BuildContext context) {
    if (structured) {
      return RidgeWords(
        child: _Prose(proseBlocks(text, links: links), onLink: onLink),
      );
    }
    final paragraphs = text
        .replaceAll('\r\n', '\n')
        .split(RegExp(r'\n\s*\n'))
        .map((paragraph) => paragraph.trim())
        .where((paragraph) => paragraph.isNotEmpty);
    return RidgeWords(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: RidgeSpace.l,
        children: [
          for (final paragraph in paragraphs)
            Text(paragraph, style: _style(context)),
        ],
      ),
    );
  }
}

/// A stretch of text, and where it leads if it is a link.
@immutable
class ProseSpan {
  const ProseSpan(this.text, [this.link]);

  final String text;

  /// An https, tel or mailto address.
  final Uri? link;

  @override
  String toString() => link == null ? text : '[$text]($link)';
}

/// What [proseBlocks] finds in plain text.
sealed class ProseBlock {
  const ProseBlock();

  Iterable<ProseSpan> get spans;
}

final class ProseParagraph extends ProseBlock {
  const ProseParagraph(this.spans);

  @override
  final List<ProseSpan> spans;
}

final class ProseHeading extends ProseBlock {
  const ProseHeading(this.text);

  final String text;

  @override
  Iterable<ProseSpan> get spans => [ProseSpan(text)];
}

/// [ProseItem.marker] is the number the author gave, or empty for a bullet.
typedef ProseItem = ({String marker, int depth, List<ProseSpan> spans});

final class ProseList extends ProseBlock {
  const ProseList(this.items);

  final List<ProseItem> items;

  @override
  Iterable<ProseSpan> get spans => items.expand((item) => item.spans);
}

/// "Date: ...", "Venue: ...", or the rows of a table with two columns.
final class ProseFacts extends ProseBlock {
  const ProseFacts(this.facts);

  final List<({String label, List<ProseSpan> value})> facts;

  @override
  Iterable<ProseSpan> get spans => facts.expand((fact) => fact.value);
}

/// Reads the structure of plain [text]. Whatever is not certain to be a
/// heading, a list or a fact stays a paragraph, exactly as it was written.
List<ProseBlock> proseBlocks(
  String text, {
  List<({String label, String url})> links = const [],
}) => _ProseReader(
  _unwrapped(clean(text.replaceAll('\r\n', '\n')).split('\n')),
  _Linker(links),
).read();

/// The web and e-mail addresses and phone numbers in [text], and what stands
/// between them. Joined, the spans are [text] again, except that a web address
/// is shown short.
List<ProseSpan> proseSpans(String text) => _Linker(const []).spans(text);

/// Mail programs break lines at a fixed width. A line that ends only because
/// the next word did not fit goes on, so that it can wrap where the phone does.
List<String> _unwrapped(List<String> lines) {
  final widest = lines.fold(0, (most, l) => l.length > most ? l.length : most);
  if (widest < 60 || widest > 100) return lines;

  final joined = <String>[];
  String? before;
  for (final line in lines) {
    final word = line.trimLeft().split(' ').first;
    if (before != null &&
        before.trim().isNotEmpty &&
        word.isNotEmpty &&
        before.length + 1 + word.length > widest &&
        !RegExp(r'[.:!?]\s*$').hasMatch(before) &&
        !_bullet.hasMatch(line) &&
        !_number.hasMatch(line)) {
      joined.last = '${joined.last.trimRight()} ${line.trimLeft()}';
    } else {
      joined.add(line);
    }
    before = line;
  }
  return joined;
}

final _bullet = RegExp(r'^(\s*)([•·▪◦‣●○*–—-])\s+(\S.*)$');
final _number = RegExp(r'^(\s*)(\d{1,2})[.)]\s+(\S.*)$');
final _fact = RegExp(r"^\s*([A-Z][A-Za-z '’&/()-]{1,27}):\s+(\S.{0,99})$");

/// "Please note: ..." is a sentence, not a fact.
final _notFact = RegExp(
  r'\b(note|nb|important|warning|attention|reminder|ps|dear)$',
  caseSensitive: false,
);

/// Openings and closings of a letter look like headings.
final _letter = RegExp(
  r'^(dear|hi|hello|good (day|morning|afternoon|evening)|greetings|molo|'
  r'molweni|sanibonani|goeie|beste|thanks?|thank you|(kind|best|warm|kindest) |'
  r'regards|yours|sincerely|issued by|from|on behalf)\b',
  caseSensitive: false,
);

class _ProseReader {
  _ProseReader(this.lines, this.linker);

  final List<String> lines;
  final _Linker linker;

  late final _numbers = {
    for (final line in lines)
      if (_number.firstMatch(line) case final match?) int.parse(match[2]!),
  };
  late final _dashes = lines.where(_dash).length;

  static bool _dash(String line) =>
      const {'-', '–', '—', '*'}.contains(_bullet.firstMatch(line)?[2]);

  /// A single dash or number may as well be part of the text.
  ({String marker, int depth, String text})? _item(String line) {
    if (_bullet.firstMatch(line) case final match?
        when _dashes > 1 || !_dash(line)) {
      return (marker: '', depth: match[1]!.length ~/ 2, text: match[3]!);
    }
    if (_number.firstMatch(line) case final match?) {
      final number = int.parse(match[2]!);
      if (_numbers.contains(number + 1) || _numbers.contains(number - 1)) {
        return (
          marker: '$number.',
          depth: match[1]!.length ~/ 2,
          text: match[3]!,
        );
      }
    }
    return null;
  }

  static ({String label, String value})? _factOn(String line) {
    if (line.contains('\t')) {
      final cells = [
        for (final cell in line.split('\t'))
          if (cell.trim().isNotEmpty) cell.trim(),
      ];
      return cells.length == 2 && cells.first.length <= 40
          ? (label: cells.first, value: cells.last)
          : null;
    }
    final match = _fact.firstMatch(line);
    if (match == null) return null;

    final label = match[1]!.trim();
    return label.split(' ').length > 4 || _notFact.hasMatch(label)
        ? null
        : (label: label, value: match[2]!.trim());
  }

  int _nextWritten(int at) {
    while (at < lines.length && lines[at].trim().isEmpty) {
      at++;
    }
    return at;
  }

  List<ProseBlock> read() {
    final drafts = <Object>[];
    var at = _nextWritten(0);
    while (at < lines.length) {
      final (end, draft) = _items(at) ?? _facts(at) ?? _paragraph(at);
      drafts.add(draft);
      at = _nextWritten(end);
    }
    return [
      for (final (index, draft) in drafts.indexed)
        ..._blocks(draft, drafts.elementAtOrNull(index + 1)),
    ];
  }

  (int, Object)? _items(int from) {
    final items = <({String marker, int depth, String text})>[];
    var at = from, end = from;
    while (at < lines.length) {
      final item = _item(lines[at]);
      if (item == null) break;
      // Another kind of list starts at the outer level.
      if (items.isNotEmpty &&
          item.depth == 0 &&
          items.first.depth == 0 &&
          item.marker.isEmpty != items.first.marker.isEmpty) {
        break;
      }
      var text = item.text;
      at++;
      // The same item goes on under its first line.
      while (at < lines.length &&
          lines[at].trim().isNotEmpty &&
          _item(lines[at]) == null &&
          RegExp(r'^(\s{2,}\S|[a-z])').hasMatch(lines[at])) {
        text += lines[at].startsWith(' ')
            ? '\n${lines[at].trim()}'
            : ' ${lines[at].trim()}';
        at++;
      }
      items.add((marker: item.marker, depth: item.depth, text: text.trim()));
      end = at;
      at = _nextWritten(at);
    }
    return items.isEmpty ? null : (end, items);
  }

  (int, Object)? _facts(int from) {
    final facts = <({String label, String value})>[];
    var at = from, end = from;
    while (at < lines.length) {
      final fact = _factOn(lines[at]);
      if (fact == null) break;
      facts.add(fact);
      end = at + 1;
      at = _nextWritten(end);
    }
    return facts.length < 2 ? null : (end, facts);
  }

  (int, Object) _paragraph(int from) {
    var at = from + 1;
    while (at < lines.length &&
        lines[at].trim().isNotEmpty &&
        _item(lines[at]) == null &&
        !(_factOn(lines[at]) != null && _facts(at) != null)) {
      at++;
    }
    return (
      at,
      [
        for (final line in lines.getRange(from, at))
          line.trim().replaceAll('\t', '  '),
      ].join('\n'),
    );
  }

  Iterable<ProseBlock> _blocks(Object draft, Object? next) sync* {
    switch (draft) {
      case final List<({String marker, int depth, String text})> items:
        yield ProseList([
          for (final (:marker, :depth, :text) in items)
            (
              marker: marker,
              depth: depth.clamp(0, 2),
              spans: linker.spans(text),
            ),
        ]);
      case final List<({String label, String value})> facts:
        yield ProseFacts([
          for (final (:label, :value) in facts)
            (label: label, value: linker.spans(value)),
        ]);
      case final String text:
        final cut = text.indexOf('\n');
        // "WHEN" on a line of its own, straight above its text.
        if (cut > 0 && text.length - cut > 40) {
          final first = text.substring(0, cut);
          if (_shouts(first) &&
              first.length <= 60 &&
              !_letter.hasMatch(first)) {
            yield ProseHeading(first);
            yield ProseParagraph(linker.spans(text.substring(cut + 1)));
            return;
          }
        }
        if (_heads(text, next)) {
          yield ProseHeading(text);
        } else {
          yield ProseParagraph(linker.spans(text));
        }
    }
  }

  static bool _shouts(String text) =>
      text == text.toUpperCase() &&
      RegExp(r'[A-Z]').allMatches(text).length >= 4;

  /// A short line that is no sentence, above something longer.
  static bool _heads(String text, Object? next) {
    if (next == null ||
        text.length > 60 ||
        text.contains('\n') ||
        text.split(' ').length > 9 ||
        !RegExp(r'^[A-Z0-9“"‘]').hasMatch(text) ||
        !RegExp('[A-Za-z]{2}').hasMatch(text) ||
        RegExp(r'([.!,;…]|://|www\.|\d{3} ?\d{4}$)|@').hasMatch(text) ||
        _letter.hasMatch(text)) {
      return false;
    }
    // "Please bring:" leads into its list.
    if (next is! String) return !text.endsWith(':');
    return next.length > 60 || RegExp(r'[.!?]$').hasMatch(next);
  }
}

/// Finds the addresses and numbers in a text, and the words that were links.
class _Linker {
  _Linker(Iterable<({String label, String url})> links)
    : _waiting = [
        for (final link in links)
          if (_words(link.label) case final words?)
            if (safeLink(link.url, _base) case final uri?) (words, uri),
      ];

  final List<(RegExp, Uri)> _waiting;

  static final _base = Uri.parse('https://www.uct.ac.za/');

  /// The label as whole words, however its lines were broken.
  static RegExp? _words(String label) {
    final words = label.trim().split(RegExp(r'\s+'));
    if (words.first.isEmpty || _web.hasMatch(label)) return null;
    return RegExp(
      '(?<![A-Za-z0-9])${words.map(RegExp.escape).join(r'\s+')}(?![A-Za-z0-9])',
    );
  }

  static final _web = RegExp(
    r'<((?:https?://|mailto:)[^\s<>]+)>|(?:https?://|\bwww\.)[^\s<>"“”]+',
    caseSensitive: false,
  );

  /// Not "username@myuct.ac.za", which shows how to write a login.
  static final _mail = RegExp(
    r'(?<![\w.+-])(?!(?:username|studentnumber|staffnumber)@)'
    r'[\w.+-]+@[\w-]+(?:\.[\w-]+)+',
    caseSensitive: false,
  );

  /// Numbers in the ways South Africa writes them. Not a fax.
  static final _phone = RegExp(
    r'(?<![\d+/.-])(?<!\bfax\b[ :.]{0,3})(?:'
    r'\+27[  -]?(?:\(0\)[  ]?)?[1-8]\d[  -]?\d{3}[  -]?\d{4}|'
    r'\(0[1-8]\d\)[  -]?\d{3}[  -]?\d{4}|'
    r'0[1-8]\d[  -]?\d{3}[  -]?\d{4}|'
    r'0[1-8]\d{2}[  -]\d{3}[  -]\d{3}|'
    r'0[1-8]\d{2}[  -]\d{2}[  -]\d{2}[  -]\d{2}'
    r')(?!\d)',
    caseSensitive: false,
  );

  List<ProseSpan> spans(String text) {
    final found = <({int start, int end, ProseSpan span})>[];
    void add(int start, int end, String label, Uri? link) {
      if (link == null || start >= end) return;
      if (found.any((other) => start < other.end && end > other.start)) return;
      found.add((start: start, end: end, span: ProseSpan(label, link)));
    }

    var after = 0;
    for (var i = 0; i < _waiting.length;) {
      final (words, link) = _waiting[i];
      final match = words.allMatches(text, after).firstOrNull;
      if (match == null) {
        i++;
        continue;
      }
      _waiting.removeAt(i);
      add(match.start, match.end, match[0]!, link);
      after = match.end;
    }
    for (final match in _web.allMatches(text)) {
      _address(text, match, add);
    }
    for (final match in _mail.allMatches(text)) {
      final link = Uri(scheme: 'mailto', path: match[0]);
      add(match.start, match.end, match[0]!, link);
    }
    for (final match in _phone.allMatches(text)) {
      final digits = match[0]!
          .replaceFirst(RegExp(r'^\+27[ \u00a0-]?(?:\(0\))?'), '0')
          .replaceAll(RegExp(r'\D'), '');
      add(
        match.start,
        match.end,
        match[0]!,
        Uri(scheme: 'tel', path: '+27${digits.substring(1)}'),
      );
    }
    found.sort((a, b) => a.start.compareTo(b.start));

    final spans = <ProseSpan>[];
    var at = 0;
    for (final (:start, :end, :span) in found) {
      if (start > at) spans.add(ProseSpan(text.substring(at, start)));
      spans.add(span);
      at = end;
    }
    if (at < text.length) spans.add(ProseSpan(text.substring(at)));
    return spans;
  }

  static void _address(
    String text,
    Match match,
    void Function(int start, int end, String label, Uri? link) add,
  ) {
    // Mail programs write "Library <https://...>" for a link.
    if (match[1] case final bracketed?) {
      final link = safeLink(bracketed, _base);
      add(
        match.start,
        match.end,
        link?.scheme == 'mailto' ? link!.path : shortAddress(bracketed),
        link,
      );
      return;
    }
    var address = match[0]!;
    // The full stop ends the sentence, and a bracket may have opened before.
    while (address.isNotEmpty) {
      final last = address[address.length - 1];
      final open = '('.allMatches(address).length;
      if (!'.,;:!?\'’”]}*'.contains(last) &&
          !(last == ')' && ')'.allMatches(address).length > open)) {
        break;
      }
      address = address.substring(0, address.length - 1);
    }
    add(
      match.start,
      match.start + address.length,
      shortAddress(address),
      safeLink(
        address.toLowerCase().startsWith('www.') ? 'https://$address' : address,
        _base,
      ),
    );
  }
}

/// A web address as people say it: "uct.ac.za/students/fees". The middle of a
/// long one is left out.
String shortAddress(String address) {
  final short = address
      .replaceFirst(RegExp(r'^(https?://)?(www\.)?', caseSensitive: false), '')
      .replaceFirst(RegExp(r'/$'), '');
  if (short.length <= 38) return short;

  final parts = short.split(RegExp('[?#]')).first.split('/');
  final last = parts.last;
  return parts.length > 1 && last.isNotEmpty && last.length <= 30
      ? '${parts.first}/…/$last'
      : '${parts.first}/…';
}

/// The blocks of [RidgeProse.structured] under one another.
class _Prose extends StatelessWidget {
  const _Prose(this.blocks, {this.onLink});

  final List<ProseBlock> blocks;
  final void Function(BuildContext context, Uri link)? onLink;

  static double _gap(ProseBlock before, ProseBlock block) =>
      switch ((before, block)) {
        (ProseHeading(), ProseFacts()) => 10,
        (ProseHeading(), _) => 6,
        (_, ProseHeading()) => RidgeSpace.xl,
        // "Please bring:" belongs to its list.
        (ProseParagraph(:final spans), ProseList() || ProseFacts())
            when spans.last.text.trimRight().endsWith(':') =>
          RidgeSpace.s,
        _ => RidgeSpace.l,
      };

  void _open(BuildContext context, Uri link) =>
      onLink == null ? openLink(context, '$link') : onLink!(context, link);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, block) in blocks.indexed) ...[
        if (index > 0) SizedBox(height: _gap(blocks[index - 1], block)),
        switch (block) {
          ProseHeading(:final text) => Semantics(
            header: true,
            child: Text(text, style: context.type.lead),
          ),
          ProseParagraph(spans: [ProseSpan(:final text, :final link?)]) =>
            _LinkLine(
              text,
              link,
              onTap: () => onLink == null
                  ? openLink(context, '$link', title: text)
                  : onLink!(context, link),
            ),
          ProseParagraph(:final spans) => _SpanText(spans, onLink: _open),
          ProseList(:final items) => _items(context, items),
          ProseFacts(:final facts) => _facts(context, facts),
        },
      ],
    ],
  );

  Widget _items(BuildContext context, List<ProseItem> items) {
    final scaler = MediaQuery.textScalerOf(context);
    final marks = RidgeProse._style(context).copyWith(color: context.rc.ink3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: RidgeSpace.s,
      children: [
        for (final (:marker, :depth, :spans) in items)
          _together(
            spans,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: scaler.scale(marker.isEmpty ? 18 : 26),
                  ),
                  child: ExcludeSemantics(
                    excluding: marker.isEmpty,
                    child: Text(
                      marker.isEmpty ? '•' : '$marker ',
                      style: marks,
                    ),
                  ),
                ),
                Expanded(child: _SpanText(spans, onLink: _open)),
              ],
            ),
            inset: depth * 18,
          ),
      ],
    );
  }

  /// "2." and its words are one thing to hear, but links in them have to stay
  /// apart to be opened.
  static Widget _together(
    List<ProseSpan> spans,
    Widget child, {
    double inset = 0,
  }) => Padding(
    padding: EdgeInsets.only(left: inset),
    child: spans.any((span) => span.link != null)
        ? child
        : MergeSemantics(child: child),
  );

  Widget _facts(
    BuildContext context,
    List<({String label, List<ProseSpan> value})> facts,
  ) {
    final c = context.rc;
    final name = context.type.body.copyWith(
      color: c.ink2,
      height: context.type.lead.height,
    );
    // Large type needs the whole line for the words.
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 13;
    Widget value(List<ProseSpan> spans) =>
        _SpanText(spans, onLink: _open, style: context.type.lead);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.isNight ? c.neutralFill : c.sunk.withValues(alpha: .6),
        shape: ridgeShape(RidgeRadius.control),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final fact in facts)
                    _together(
                      fact.value,
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(fact.label, style: name),
                            value(fact.value),
                          ],
                        ),
                      ),
                    ),
                ],
              )
            : Table(
                columnWidths: const {
                  0: MinColumnWidth(
                    IntrinsicColumnWidth(),
                    FractionColumnWidth(.42),
                  ),
                  1: FlexColumnWidth(),
                },
                children: [
                  for (final fact in facts)
                    TableRow(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(
                            top: 5,
                            right: RidgeSpace.l,
                            bottom: 5,
                          ),
                          child: Text(fact.label, style: name),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: value(fact.value),
                        ),
                      ],
                    ),
                ],
              ),
      ),
    );
  }
}

/// A link that stands on a line of its own gets the whole line to tap.
class _LinkLine extends StatelessWidget {
  const _LinkLine(this.text, this.link, {required this.onTap});

  final String text;
  final Uri link;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => RidgePress(
    onTap: onTap,
    depth: .985,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Icon(
            switch (link.scheme) {
              'tel' => PhosphorIconsFill.phone,
              'mailto' => PhosphorIconsFill.envelopeSimple,
              _ when PublicDocuments.has(link) => PhosphorIconsFill.fileText,
              _ when !linkLeaves(link) => PhosphorIconsBold.globeSimple,
              _ => PhosphorIconsBold.arrowUpRight,
            },
            size: 16,
            color: context.rc.link,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: context.type.label.copyWith(color: context.rc.link),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Running text whose links can be tapped.
class _SpanText extends StatefulWidget {
  const _SpanText(this.spans, {required this.onLink, this.style});

  final List<ProseSpan> spans;
  final void Function(BuildContext context, Uri link) onLink;
  final TextStyle? style;

  @override
  State<_SpanText> createState() => _SpanTextState();
}

class _SpanTextState extends State<_SpanText> {
  final _taps = <TapGestureRecognizer>[];

  void _clear() {
    for (final tap in _taps) {
      tap.dispose();
    }
    _taps.clear();
  }

  TapGestureRecognizer _tap(Uri link) {
    final tap = TapGestureRecognizer()
      ..onTap = () => widget.onLink(context, link);
    _taps.add(tap);
    return tap;
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final style = widget.style ?? RidgeProse._style(context);
    final link = style.copyWith(
      color: context.rc.link,
      fontWeight: FontWeight.w600,
    );
    return Text.rich(
      TextSpan(
        children: [
          for (final span in widget.spans)
            span.link == null
                ? TextSpan(text: span.text)
                : TextSpan(
                    text: span.text,
                    style: link,
                    recognizer: _tap(span.link!),
                  ),
        ],
      ),
      style: style,
    );
  }
}
