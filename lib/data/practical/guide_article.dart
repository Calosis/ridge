import 'package:flutter/foundation.dart';
import 'package:html/dom.dart';

import '../live/live.dart';
import 'guide_contacts.dart';

/// An official "how to" page, read into parts Ridge can lay out.
///
/// Nothing in here is Ridge's own knowledge. What a page does not say is not
/// filled in: a wrong rule costs a student money.
@immutable
class GuideArticle {
  const GuideArticle({
    required this.address,
    required this.title,
    required this.summary,
    required this.sections,
    this.contacts = const [],
    this.links = const [],
    this.choices = const [],
    this.hasBankDetails = false,
  });

  final Uri address;

  /// The page's own title and introduction. Empty when it has none.
  final String title;
  final String summary;
  final List<LiveSection> sections;

  /// Whom to ask.
  final List<GuideContact> contacts;

  /// Forms and further pages, from the column beside the text.
  final List<GuideLink> links;

  /// "If this is you, read that": situations, and the heading that answers.
  final List<GuideChoice> choices;

  /// The page prints an account number. Ridge does not repeat it: money sent
  /// to a number from an old copy is gone.
  final bool hasBankDetails;

  /// The part of the page that a guide is about: sections whose heading matches
  /// [only], without those that match [skip], and those that match [first] in
  /// front. What stands under a smaller heading goes with the one above it.
  ///
  /// The whole page when [only] finds nothing. UCT may have renamed the
  /// heading, and then a student still has to be able to read it.
  List<LiveSection> pick({String? only, String? skip, String? first}) {
    var picked = sections;
    if (only != null) {
      final (found, _) = _split(picked, only);
      if (found.isNotEmpty) picked = found;
    }
    if (skip != null) {
      final (_, rest) = _split(picked, skip);
      if (rest.isNotEmpty) picked = rest;
    }
    if (first != null) {
      final (found, rest) = _split(picked, first);
      picked = [...found, ...rest];
    }
    return picked;
  }

  static (List<LiveSection>, List<LiveSection>) _split(
    List<LiveSection> sections,
    String pattern,
  ) {
    final heading = RegExp(pattern, caseSensitive: false);
    final found = <LiveSection>[];
    final rest = <LiveSection>[];
    int? under;
    for (final section in sections) {
      if (under == null || section.level <= under) {
        under = heading.hasMatch(section.heading) ? section.level : null;
      }
      (under == null ? rest : found).add(section);
    }
    return (found, rest);
  }

  /// What [pattern] picks out of the first sentence that has it, in the page's
  /// words. Null when the page does not say it, or says it differently by now.
  String? find(String pattern) {
    final wanted = RegExp(pattern);
    for (final sentence in sentences) {
      final found = wanted.firstMatch(sentence)?[1]?.trim();
      if (found != null && found.isNotEmpty && found.length <= 120) {
        return found;
      }
    }
    return null;
  }

  /// The first link whose words match [pattern], in the text or beside it.
  GuideLink? findLink(String pattern) {
    final wanted = RegExp(pattern, caseSensitive: false);
    return [
      ...guideLinks(sections),
      ...links,
    ].where((link) => wanted.hasMatch(link.label)).firstOrNull;
  }

  /// Every sentence of the text, for quoting it.
  Iterable<String> get sentences sync* {
    for (final section in sections) {
      for (final block in section.blocks) {
        for (final line in block.text.split('\n')) {
          yield* sentencesOf(line);
        }
      }
    }
  }
}

@immutable
class GuideLink {
  const GuideLink(this.label, this.address, {this.group = ''});

  final String label;
  final Uri address;

  /// The heading it stands under, such as "Forms".
  final String group;

  static final _file = RegExp(
    r'\.(pdf|docx?|xlsx?)$|^/(students/|staff/)?media/\d+/?$',
    caseSensitive: false,
  );

  /// A file to download rather than a page.
  static bool leadsToFile(Uri address) => _file.hasMatch(address.path);
  bool get isFile => leadsToFile(address);
}

typedef GuideChoice = ({String situation, String heading});

/// Less than this is an error page, a notice about maintenance, or a page that
/// lost its text. It must not replace a good copy.
const _shortestGuide = 120;

/// Reads a page of uct.ac.za or icts.uct.ac.za, which share one template: the
/// text in an article, contacts and forms in a column beside it.
GuideArticle readGuide(LiveReply reply) => _read(reply, contactPage: false);

/// The same for a page that is about an office and how to reach it.
GuideArticle readContactPage(LiveReply reply) =>
    _read(reply, contactPage: true);

GuideArticle _read(LiveReply reply, {required bool contactPage}) {
  final document = reply.html();
  final article = uctPage(document);
  final aside = article.querySelector('aside');
  aside?.remove();
  _tidyLinks(article, reply.address);
  _unfoldColumns(article);
  final choices = _takeChoices(article);
  final hasBankDetails = _dropBankDetails(article);

  var text = _withoutEmpty([
    for (final section in sections(article, reply.address, boldHeadings: true))
      ?_withoutContents(section, reply.address),
  ]);
  final beside = aside == null
      ? const <LiveSection>[]
      : sections(aside, reply.address, boldHeadings: true);

  final length = text.fold(0, (sum, section) => sum + section.text.length);
  if (length < _shortestGuide) {
    throw const FormatException('Hardly any text on this page');
  }

  var contacts = guideContacts(beside);
  if (contactPage) {
    contacts = [...guideContacts(text), ...contacts];
    // The office says it already. Never the whole page, though.
    final rest = [
      for (final section in text)
        if (!_contactHeading.hasMatch(section.heading)) section,
    ];
    if (contacts.isNotEmpty && rest.isNotEmpty) text = rest;
  } else if (contacts.isEmpty) {
    contacts = guideContacts([
      for (final section in text)
        if (_contactHeading.hasMatch(section.heading)) section,
    ]);
  }
  return GuideArticle(
    address: reply.address,
    title: _textOf(document, 'h1.node__title'),
    summary: _textOf(document, '.region-hero .field--name-body'),
    sections: text,
    contacts: contacts,
    links: guideLinks(beside),
    choices: [
      for (final choice in choices)
        if (text.any((section) => section.heading == choice.heading)) choice,
    ],
    hasBankDetails: hasBankDetails,
  );
}

final _contactHeading = RegExp(r'\bcontact\b', caseSensitive: false);

String _textOf(Document document, String selector) {
  final element = document.querySelector(selector);
  return element == null ? '' : plain(element);
}

final _onlyFor = RegExp(r'^\s*(\S.{2,40}?)\s*[(:]\s*$');

/// Pages and files that [sections] link to, once each.
List<GuideLink> guideLinks(Iterable<LiveSection> sections) {
  final links = <Uri, GuideLink>{};
  void add(List<LiveSpan> spans, String group) {
    // "New to UCT (staff | students)": neither word says enough alone.
    final about = _onlyFor.firstMatch(
      spans.takeWhile((span) => span.link == null).map((s) => s.text).join(),
    )?[1];
    for (final span in spans) {
      final name = tidy(span.text);
      final label = about == null || name.contains(' ')
          ? name
          : '$about: $name';
      if (span.link case final link?
          when link.scheme == 'https' && name.length > 1) {
        links[link] ??= GuideLink(label, link, group: group);
      }
    }
  }

  void list(LiveList items, String group) {
    for (final item in items.items) {
      add(item.spans, group);
      if (item.nested case final nested?) list(nested, group);
    }
  }

  for (final section in sections) {
    for (final block in section.blocks) {
      switch (block) {
        case LiveText(:final spans):
          add(spans, section.heading);
        case final LiveList items:
          list(items, section.heading);
        case LiveTable():
          break;
      }
    }
  }
  return links.values.toList();
}

/// A bold link is a link, not a heading. One that Ridge may not open, alone on
/// its line, says nothing: "View fares and timetables."
void _tidyLinks(Element article, Uri address) {
  for (final bold in article.querySelectorAll('strong, b')) {
    if (bold.children.length == 1 &&
        bold.children.single.localName == 'a' &&
        plain(bold) == plain(bold.children.single)) {
      bold.replaceWith(bold.children.single);
    }
  }
  for (final link in article.querySelectorAll('a[href]')) {
    if (link.children.length == 1 &&
        const {'strong', 'b'}.contains(link.children.single.localName) &&
        plain(link) == plain(link.children.single)) {
      link.text = plain(link);
    }
    final parent = link.parentNode;
    if (parent == null ||
        plain(link).isEmpty ||
        safeLink(link.attributes['href'], address) != null) {
      continue;
    }
    final siblings = [
      for (final node in parent.nodes)
        if (node is! Text || node.text.trim().isNotEmpty) node,
    ];
    final at = siblings.indexOf(link);
    final after = siblings.elementAtOrNull(at + 1);
    final stop = after is Text && after.text.trim() == '.' ? after : null;
    final next = stop == null ? after : siblings.elementAtOrNull(at + 2);
    bool breaks(Node? node) =>
        node == null ||
        node is Element &&
            const {'br', 'ul', 'ol', 'p'}.contains(node.localName);
    if (at < 0 || !breaks(next) || at > 0 && !breaks(siblings[at - 1])) {
      continue;
    }
    link.remove();
    stop?.remove();
  }
}

/// Reads a table that only puts texts side by side, such as "Android" next to
/// "iPhone", one column after the other under its own heading.
void _unfoldColumns(Element article) {
  for (final table in article.querySelectorAll('table')) {
    if (table.querySelector('ul, ol') == null ||
        table.querySelector('table') != null) {
      continue;
    }
    final rows = [for (final row in table.querySelectorAll('tr')) row.children];
    if (rows.length < 2) continue;

    final names = rows.first;
    if (names.length < 2 ||
        names.any((name) => plain(name).isEmpty || plain(name).length > 100) ||
        names.any((name) => name.querySelector('ul, ol') != null) ||
        rows.any((row) => row.length != names.length && row.length != 1)) {
      continue;
    }
    final column = Element.tag('div');
    void add(Element cell) =>
        column.append(Element.tag('div')..nodes.addAll(cell.nodes.toList()));
    for (final (index, name) in names.indexed) {
      column.append(Element.tag('h5')..text = plain(name));
      for (final row in rows.skip(1)) {
        if (row.length > 1) add(row[index]);
      }
    }
    // A note across all columns.
    for (final row in rows.skip(1)) {
      if (row.length == 1) add(row.single);
    }
    table.replaceWith(column);
  }
}

/// Lifts out tables that send a reader to one of the page's own sections:
/// "You have a new phone" and a link to how to set it up.
List<GuideChoice> _takeChoices(Element article) {
  final headings = _headingsByAnchor(article);
  final choices = <GuideChoice>[];
  for (final table in article.querySelectorAll('table')) {
    final found = <GuideChoice>[];
    for (final row in table.querySelectorAll('tr')) {
      if (row.children.length != 2) continue;

      final situation = plain(row.children.first);
      final heading = row.children.last
          .querySelectorAll('a[href]')
          .map((link) => link.attributes['href']!)
          .where((href) => href.startsWith('#'))
          .map((href) => headings[href.substring(1)])
          .nonNulls
          .firstOrNull;
      if (heading != null && situation.isNotEmpty) {
        found.add((situation: situation, heading: heading));
      }
    }
    if (found.length < 2) continue;
    choices.addAll(found);
    table.remove();
  }
  return choices;
}

/// Which heading a link such as "#new_phone" leads to: the one that carries
/// the name, or the next one after a name that stands alone.
Map<String, String> _headingsByAnchor(Element article) {
  Iterable<String> names(Element element) => [
    element.attributes['id'],
    element.attributes['name'],
  ].nonNulls.where((name) => name.isNotEmpty);

  final headings = <String, String>{};
  final waiting = <String>[];
  for (final element in article.querySelectorAll(
    'a[id], a[name], h1, h2, h3, h4, h5, h6',
  )) {
    if (element.localName == 'a') {
      waiting.addAll(names(element));
      continue;
    }
    final heading = plain(element);
    if (heading.isEmpty) continue;
    for (final name in [
      ...waiting,
      ...names(element),
      ...element.querySelectorAll('a').expand(names),
    ]) {
      headings[name] ??= heading;
    }
    waiting.clear();
  }
  return headings;
}

final _bank = RegExp(
  r'account number|swift (code|address)|branch code',
  caseSensitive: false,
);
final _bankNumber = RegExp(r'\d(?: ?\d){7,}|\b[A-Z]{4} ?[A-Z]{4}\b');

/// Removes every table, paragraph and list item that spells out an account.
bool _dropBankDetails(Element article) {
  final found = [
    for (final element in article.querySelectorAll('table, p, li'))
      if (plain(element) case final text
          when _bank.hasMatch(text) && _bankNumber.hasMatch(text))
        element,
  ];
  for (final element in found) {
    element.remove();
  }
  return found.isNotEmpty;
}

/// Leaves out lists in which every item only jumps to a heading further down.
LiveSection? _withoutContents(LiveSection section, Uri address) {
  bool jumps(LiveItem item) =>
      item.nested == null &&
      item.spans.isNotEmpty &&
      item.spans.every((span) {
        final link = span.link;
        return link != null &&
            link.hasFragment &&
            link.host == address.host &&
            link.path == address.path;
      });

  final blocks = [
    for (final block in section.blocks)
      if (!(block is LiveList && block.items.every(jumps))) block,
  ];
  if (blocks.length == section.blocks.length) return section;
  return blocks.isEmpty
      ? null
      : LiveSection(
          heading: section.heading,
          level: section.level,
          blocks: blocks,
        );
}

/// Leaves out headings with nothing under them, unless smaller ones follow.
List<LiveSection> _withoutEmpty(List<LiveSection> sections) {
  final kept = <LiveSection>[];
  for (final section in sections.reversed) {
    final below = kept.lastOrNull;
    if (section.blocks.isNotEmpty ||
        (below != null && below.level > section.level)) {
      kept.add(section);
    }
  }
  return kept.reversed.toList();
}

/// Where a sentence ends, but not after "e.g.".
final sentenceEnd = RegExp(
  r'(?<=[.!?])(?<!\b(?:e\.g|i\.e|a\.m|p\.m|No|Dr|St)\.)\s+'
  r'(?=[*“"(]?[A-Z])',
);

/// Splits running text into sentences. No word is lost.
List<String> sentencesOf(String text) => [
  for (final sentence in text.split(sentenceEnd))
    if (sentence.trim().isNotEmpty) sentence.trim(),
];

/// The one amount in rand that [text] names, as it is written there. Null when
/// it names none or several.
String? onlyAmount(String text) {
  final amounts = RegExp(r'\bR ?\d{1,3}(?:[ ,]\d{3})*(?:\.\d{2})?\b')
      .allMatches(text)
      .map((match) => match[0]!)
      .toSet();
  return amounts.length == 1 ? amounts.single : null;
}
