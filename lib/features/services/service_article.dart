import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart';
import '../../data/live/live.dart';
import '../../data/practical/guide_article.dart';
import '../../data/practical/guide_contacts.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'service_html.dart';

/// One subject of a published page: a heading, and what stands under it.
typedef ArticlePart = ({String heading, String body});

/// The short answers a page gives: the number to call, the address to write to
/// and the opening hours. Null for what it does not say, or says more than once,
/// because then only the text knows which one is meant.
typedef ArticleFacts = ({
  ({String number, String link})? phone,
  String? email,
  ({String heading, String hours})? hours,
});

/// Cuts a page into its subjects, in the order and the words of UCT.
///
/// [published] comes from [publishedHtml]. Headings smaller than those of the
/// subjects stay inside them. One that only repeats [title] is left out.
List<ArticlePart> articleParts(String published, {String title = ''}) {
  final body = html.parse(published).body;
  if (body == null) return const [];
  final tag = RegExp(r'^h[1-6]$');
  bool isHeading(dom.Node node) =>
      node is dom.Element && tag.hasMatch(node.localName ?? '');

  // Editors wrap whole pages, headings included, in boxes that mean nothing.
  Iterable<dom.Node> flat(dom.Node parent) sync* {
    for (final node in parent.nodes) {
      final box =
          node is dom.Element &&
          const {
            'div',
            'section',
            'article',
            'main',
            'span',
          }.contains(node.localName) &&
          node.querySelector('h1,h2,h3,h4,h5,h6') != null;
      if (box) {
        yield* flat(node);
      } else {
        yield node;
      }
    }
  }

  final nodes = flat(body).toList();
  int level(dom.Node node) => int.parse((node as dom.Element).localName![1]);
  final levels = [
    for (final node in nodes)
      if (isHeading(node)) level(node),
  ]..sort();
  // The largest heading is often one title over everything. The subjects are
  // the headings of the size below it.
  final deepest = levels.length > 1 ? levels[1] : levels.firstOrNull ?? 0;

  final parts = <ArticlePart>[];
  var heading = '';
  var text = StringBuffer();
  void close() {
    final written = text.toString().trim();
    if (heading.isNotEmpty || written.isNotEmpty) {
      parts.add((heading: heading, body: written));
    }
    text = StringBuffer();
  }

  for (final node in nodes) {
    if (isHeading(node) && level(node) <= deepest) {
      close();
      heading = plain(node);
      if (parts.isEmpty &&
          heading.toLowerCase() == title.trim().toLowerCase()) {
        heading = '';
      }
    } else {
      text.write(node is dom.Element ? node.outerHtml : _escaped(node));
    }
  }
  close();
  return parts;
}

String _escaped(dom.Node node) => switch (node) {
  dom.Text(:final data) =>
    data.replaceAll('&', '&amp;').replaceAll('<', '&lt;'),
  _ => '',
};

final _hoursHeading = RegExp(
  r'^((open|opening|office|operating) )?(hours|times)$',
  caseSensitive: false,
);
final _timeRange = RegExp(r'\d{1,2}[:h.]\d{2}.*\d{1,2}[:h.]\d{2}');

/// Reads the short answers out of a page. See [ArticleFacts].
ArticleFacts articleFacts(String published) {
  final body = html.parse(published).body;
  final parts = body == null
      ? const <LiveSection>[]
      : sections(body, Uri.parse(portalOrigin), boldHeadings: true);
  final phones = <String, String>{};
  final emails = <String>{};
  void read(LiveBlock block) {
    switch (block) {
      case LiveText(:final spans):
        for (final span in withContactLinks(spans)) {
          final link = span.link;
          if (link == null) continue;
          if (link.scheme == 'tel') {
            // "+27 21 650" and "021 650" are the same office.
            final number = link.path
                .replaceAll(RegExp(r'[^\d]'), '')
                .replaceFirst(RegExp('^27'), '0');
            phones[number] ??= tidy(span.text);
          } else if (link.scheme == 'mailto') {
            emails.add(link.path.toLowerCase());
          }
        }
      case LiveList(:final items):
        for (final item in items) {
          read(LiveText(item.spans));
          if (item.nested case final nested?) read(nested);
        }
      case LiveTable():
        break;
    }
  }

  final hours = <({String heading, String hours})>[];
  for (final part in parts) {
    part.blocks.forEach(read);
    if (!_hoursHeading.hasMatch(part.heading)) continue;
    final said = [
      for (final line in part.text.split('\n'))
        for (final sentence in sentencesOf(line))
          if (_timeRange.hasMatch(sentence)) sentence,
    ];
    // More than one line is a table of days, and an answer out of it is wrong
    // on the others.
    if (said.length != 1 || said.single.length > 48) continue;
    hours.add((
      heading: part.heading,
      hours: said.single.replaceFirst(RegExp(r'\.$'), ''),
    ));
  }
  final phone = phones.entries.singleOrNull;
  return (
    phone: phone == null || !RegExp(r'^[\d +()-]+$').hasMatch(phone.value)
        ? null
        : (number: phone.value, link: 'tel:${phone.key}'),
    email: emails.singleOrNull,
    hours: hours.singleOrNull,
  );
}

/// Whether [body] says something that a student must not miss: a price, a
/// date, a warning. Such a subject opens by itself.
bool articleWarns(String body) =>
    _matters.hasMatch(html.parseFragment(body).text ?? '');

final _matters = RegExp(
  r'\bR ?\d|\b(deadlines?|closing date|due (by|on|date)|no later than|before \d|'
  r'by \d{1,2} [A-Z]|warning|important|must|may not|not allowed|penalt|fine[sd]?\b|'
  r'emergency)',
  caseSensitive: false,
);

/// A published page, laid out for somebody in a hurry: whom to call and when it
/// is open, then each subject on a surface of its own. A page with more than
/// three subjects is a short list whose subjects open where they stand.
class ServiceArticle extends StatefulWidget {
  const ServiceArticle(
    this.source, {
    super.key,
    required this.title,
    required this.onLink,
  });

  final String source;

  /// The heading already on the page, which is not repeated in the text.
  final String title;

  /// Receives every link and embedded page.
  final ValueChanged<String> onLink;

  @override
  State<ServiceArticle> createState() => _ServiceArticleState();
}

class _ServiceArticleState extends State<ServiceArticle> {
  late List<ArticlePart> parts;
  late ArticleFacts facts;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(covariant ServiceArticle old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source || old.title != widget.title) _read();
  }

  void _read() {
    final published = publishedHtml(widget.source, title: widget.title);
    parts = articleParts(published, title: widget.title);
    facts = articleFacts(published);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final (:phone, :email, :hours) = facts;
    final answers = [
      if (phone != null)
        RidgeFact(
          label: 'Call',
          value: phone.number,
          icon: PhosphorIconsDuotone.phone,
          color: c.link,
          onTap: () => widget.onLink(phone.link),
        ),
      if (email != null)
        RidgeFact(
          label: 'Email',
          value: 'Write to them',
          icon: PhosphorIconsDuotone.envelopeSimple,
          color: c.link,
          onTap: () => widget.onLink('mailto:$email'),
        ),
      if (hours != null)
        RidgeFact(
          label: hours.heading,
          value: hours.hours,
          icon: PhosphorIconsDuotone.clock,
          color: c.link,
        ),
    ];
    final titled = parts.where((part) => part.heading.isNotEmpty).length;
    final folds = titled > 3;
    // Without an introduction the first subject is what most people came for.
    final opens = parts.firstOrNull?.heading.isNotEmpty ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: ridgeCascade([
        if (answers.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.m),
            child: RidgeFacts(answers),
          ),
        for (final (index, part) in parts.indexed)
          if (part.heading.isEmpty || !folds)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (part.heading.isNotEmpty)
                  RidgeSection(part.heading, first: index == 0),
                if (part.body.isNotEmpty)
                  RidgeCard(
                    padding: const EdgeInsets.all(18),
                    child: _text(part),
                  ),
              ],
            ),
        if (folds) ...[
          if (!opens) const SizedBox(height: RidgeSpace.m),
          RidgeFolds([
            for (final (index, part) in parts.indexed)
              if (part.heading.isNotEmpty)
                RidgeFold(
                  title: part.heading,
                  open: index == 0 || articleWarns(part.body),
                  child: _text(part),
                ),
          ]),
        ],
      ]),
    );
  }

  Widget _text(ArticlePart part) =>
      PublishedText(part.body, onLink: widget.onLink);
}
