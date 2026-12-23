import 'package:flutter/foundation.dart';

import '../live/live.dart';
import 'guide_article.dart';
import 'guide_shapes.dart';

/// An official page as a student reads it: what matters first, then subjects to
/// choose from, and what a service says about itself last.
@immutable
class GuideOutline {
  const GuideOutline({
    this.notices = const [],
    this.opening = const [],
    this.chapters = const [],
    this.about = const [],
  });

  /// Set apart by the page, before everything else.
  final List<NoticeShape> notices;

  /// Under no heading, and about what to do.
  final List<GuideShape> opening;
  final List<GuideChapter> chapters;

  /// Under no heading, and about the service itself.
  final List<GuideShape> about;
}

/// Subjects that belong together, or a notice between them.
@immutable
class GuideChapter {
  const GuideChapter({
    this.title = '',
    this.subjects = const [],
    this.notice = const [],
  });

  /// Empty for subjects that stand on their own.
  final String title;
  final List<GuideSubject> subjects;
  final List<GuideShape> notice;
}

@immutable
class GuideSubject {
  const GuideSubject(this.title, this.shapes);

  /// UCT's own heading.
  final String title;
  final List<GuideShape> shapes;

  bool get hasSteps => shapes.any((shape) => shape is StepsShape);

  /// The one price it names. Shown while the subject is closed, too.
  String? get price {
    final text = StringBuffer();
    for (final shape in shapes) {
      switch (shape) {
        case TextShape(:final spans) || NoticeShape(:final spans):
          text.writeAll(spans.map((span) => span.text));
        case CasesShape(:final cases):
          text.writeAll(cases.map((item) => item.text), ' ');
        case PointsShape(:final items):
          text.writeAll(items.map((item) => item.text), ' ');
        case TableShape() || PricesShape():
          return null;
        case _:
          break;
      }
      text.write(' ');
    }
    return onlyAmount('$text');
  }

  /// What is inside, in the page's words where it has any.
  String get summary {
    for (final shape in shapes) {
      if (shape case StepsShape(:final list)) {
        return '${list.items.length} steps';
      }
    }
    for (final shape in shapes) {
      final said = switch (shape) {
        TextShape(introduces: false, aside: false, :final spans) => tidy(
          sentenceSpans(spans).first.map((span) => span.text).join(),
        ),
        WaysShape(:final ways) => ways.map((way) => way.label).join(', '),
        CasesShape(:final cases) => cases.map((item) => item.name).join(', '),
        CountsShape(:final counts) =>
          counts.map((count) => '${count.count} ${count.what}').join(', '),
        PlacesShape(:final places) =>
          places.map((place) => place.name).join(', '),
        NamesShape(:final names) => names.join(', '),
        PairsShape(:final pairs) => pairs.map((pair) => pair.label).join(', '),
        PointsShape(:final items) => items.first.text.split('\n').first,
        NoticeShape(:final spans) => tidy(
          spans.map((span) => span.text).join(),
        ),
        _ => '',
      };
      if (said.isNotEmpty) return said[0].toUpperCase() + said.substring(1);
    }
    return '';
  }
}

/// "Note", "Please do not ...": a heading that warns instead of naming what
/// follows.
final _warns = RegExp(
  r'^(please\s+)?(note\b|do not\b)|^important\b',
  caseSensitive: false,
);
final _bareMark = RegExp(
  r'^(please\s+)?(note|important)\s*:?$',
  caseSensitive: false,
);

/// Whether a paragraph tells a student to do, bring, pay or know something.
/// The rest of an introduction is about the service, and nobody in a hurry
/// needs it first.
final _useful = RegExp(
  r'\b(must|you (will )?(need|have) to|required|apply|complete|bring|costs?|'
  r'fees?|free of charge|deadlines?|until|eligible|qualify|collect|'
  r'register(ed)?|restricted|not allowed|may not|no longer|cannot|on arrival|'
  r'upon arrival|recommend|please (e-?mail|call|contact))\b|'
  r'\bR ?\d|\d\d?[:h]\d\d|\d (working )?days',
  caseSensitive: false,
);

class _Node {
  _Node(this.section);

  final LiveSection section;
  final children = <_Node>[];

  bool get warns => _warns.hasMatch(section.heading);
}

/// Three paragraphs or more, and nothing between them to hold on to, are a wall.
/// As points, each starts with what it is about.
List<GuideShape> _apart(List<GuideShape> shapes) {
  final texts = [
    for (final shape in shapes)
      if (shape case TextShape(introduces: false, aside: false, :final spans))
        LiveItem(spans),
  ];
  return texts.length < 3 || texts.length < shapes.length
      ? shapes
      : [PointsShape(texts)];
}

/// Lays out [sections] of a page.
///
/// [links] are the forms beside the text: where a sentence names one, the name
/// leads there. Paragraphs that match [leaveOut] only make sense on UCT's own
/// page, or repeat what the layout already shows. The link [apart] has a button
/// of its own, so no row leads there as well.
GuideOutline outlineOf(
  Iterable<LiveSection> sections, {
  List<GuideLink> links = const [],
  String? leaveOut,
  Uri? apart,
}) {
  final skip = leaveOut == null ? null : RegExp(leaveOut, caseSensitive: false);
  final opening = <LiveBlock>[];
  final roots = <_Node>[];
  final open = <_Node>[];
  for (final found in sections) {
    final section = LiveSection(
      heading: found.heading,
      level: found.level,
      blocks: [
        for (final block in found.blocks)
          if (skip == null || block is! LiveText || !skip.hasMatch(block.text))
            withNamedLinks(block, links),
      ],
    );
    if (section.heading.isEmpty) {
      opening.addAll(section.blocks);
      continue;
    }
    final node = _Node(section);
    while (open.isNotEmpty && open.last.section.level >= section.level) {
      open.removeLast();
    }
    (open.isEmpty ? roots : open.last.children).add(node);
    open.add(node);
  }

  final chapters = <GuideChapter>[];
  final loose = <GuideSubject>[];
  void close() {
    if (loose.isNotEmpty) chapters.add(GuideChapter(subjects: [...loose]));
    loose.clear();
  }

  for (final root in roots) {
    if (root.warns) {
      close();
      chapters.add(GuideChapter(notice: _shapes(root)));
    } else if (root.section.blocks.isEmpty &&
        root.children.where((child) => !child.warns).length > 1) {
      close();
      chapters.add(
        GuideChapter(
          title: root.section.heading,
          subjects: root.children.expand(_subjects).toList(),
        ),
      );
    } else {
      loose.addAll(_subjects(root));
    }
  }
  close();

  final notices = <NoticeShape>[];
  final useful = <GuideShape>[];
  final about = <GuideShape>[];
  final intro = shapesOf(opening);
  for (var i = 0; i < intro.length; i++) {
    final shape = intro[i];
    if (shape is NoticeShape) {
      notices.add(shape);
      continue;
    }
    // "Its mission is to:" stays with the list it introduces.
    final unit = [
      shape,
      if (shape case TextShape(introduces: true)
          when i + 1 < intro.length && intro[i + 1] is! NoticeShape)
        intro[++i],
    ];
    (unit.any(_isUseful) ? useful : about).addAll(unit);
  }
  // A page that is nothing but an introduction is what a student came for.
  final onlyAbout = useful.isEmpty && chapters.isEmpty;
  final outline = GuideOutline(
    notices: notices,
    opening: onlyAbout ? about : useful,
    chapters: chapters,
    about: onlyAbout ? const [] : about,
  );
  return _withoutLink(outline, apart);
}

GuideOutline _withoutLink(GuideOutline outline, Uri? link) {
  List<GuideShape> rest(List<GuideShape> shapes) => _apart([
    for (final shape in shapes)
      if (shape is! WaysShape)
        shape
      else if ([
            for (final way in shape.ways)
              if (link == null || way.link != link) way,
          ]
          case final ways when ways.isNotEmpty)
        WaysShape(ways),
  ]);
  return GuideOutline(
    notices: outline.notices,
    opening: rest(outline.opening),
    chapters: [
      for (final chapter in outline.chapters)
        GuideChapter(
          title: chapter.title,
          notice: chapter.notice,
          subjects: [
            for (final subject in chapter.subjects)
              if (rest(subject.shapes) case final shapes when shapes.isNotEmpty)
                GuideSubject(subject.title, shapes),
          ],
        ),
    ],
    about: outline.about,
  );
}

bool _isUseful(GuideShape shape) => switch (shape) {
  TextShape(:final spans) =>
    _useful.hasMatch(spans.map((span) => span.text).join()) ||
        spans.any((span) => _reaches(span.link)),
  PointsShape(:final items) => items.any((item) => _useful.hasMatch(item.text)),
  NamesShape(:final names) => names.any(_useful.hasMatch),
  WaysShape(:final ways) => ways.any((way) => way.link != null),
  _ => true,
};

bool _reaches(Uri? link) =>
    link != null &&
    (link.scheme == 'mailto' ||
        link.scheme == 'tel' ||
        GuideLink.leadsToFile(link));

/// A heading with what stands under it. Smaller headings with steps of their
/// own, and those under a heading that says nothing itself, are subjects too.
Iterable<GuideSubject> _subjects(_Node node) sync* {
  final section = node.section;
  if (section.blocks.isEmpty &&
      node.children.where((child) => !child.warns).length > 1) {
    for (final child in node.children) {
      yield* _subjects(child);
    }
    return;
  }
  final shapes = shapesOf(section.blocks);
  final apart = <_Node>[];
  for (final child in node.children) {
    if (child.warns) {
      shapes.addAll(_shapes(child));
    } else if (section.blocks.isNotEmpty &&
        child.section.blocks.any(
          (block) => block is LiveList && block.numbered,
        )) {
      apart.add(child);
    } else {
      shapes
        ..add(HeadingShape(child.section.heading))
        ..addAll(_shapes(child));
    }
  }
  if (shapes.isNotEmpty) yield GuideSubject(section.heading, shapes);
  for (final child in apart) {
    yield* _subjects(child);
  }
}

/// All of a node in one piece. A heading that warns becomes the notice.
List<GuideShape> _shapes(_Node node) {
  final heading = node.section.heading;
  final shapes = shapesOf(node.section.blocks);
  final below = [
    for (final child in node.children) ...[
      if (!child.warns) HeadingShape(child.section.heading),
      ..._shapes(child),
    ],
  ];
  if (!node.warns) return [...shapes, ...below];

  final sentence = heading.endsWith('.');
  final text = <LiveSpan>[if (sentence) LiveSpan(heading)];
  var used = 0;
  if (!sentence) {
    // Under "Note" the first paragraph is the note, under a full warning all.
    for (final shape in shapes) {
      if (shape is! TextShape || used == 1 && _bareMark.hasMatch(heading)) {
        break;
      }
      if (text.isNotEmpty) text.add(const LiveSpan('\n'));
      text.addAll(shape.spans);
      used++;
    }
  }
  var rest = shapes.skip(used).toList();
  // "... will:" and what will happen are one warning.
  if (rest.firstOrNull case PointsShape(:final items)
      when text.isNotEmpty && text.last.text.trimRight().endsWith(':')) {
    text.addAll(pointSpans(LiveList(items)));
    rest = rest.sublist(1);
  }
  return [NoticeShape(text, title: sentence ? '' : heading), ...rest, ...below];
}

/// Lets a sentence that names one of [links] lead there. "Complete a refund
/// form, see Downloads on the right" has no link of its own.
LiveBlock withNamedLinks(LiveBlock block, List<GuideLink> links) {
  if (links.isEmpty) return block;
  LiveItem item(LiveItem of) => LiveItem(
    _named(of.spans, links),
    nested: switch (of.nested) {
      final nested? => withNamedLinks(nested, links) as LiveList,
      null => null,
    },
  );
  return switch (block) {
    LiveText(:final spans, :final notice) => LiveText(
      _named(spans, links),
      notice: notice,
    ),
    LiveList(:final items, :final numbered) => LiveList([
      for (final of in items) item(of),
    ], numbered: numbered),
    LiveTable() => block,
  };
}

List<LiveSpan> _named(List<LiveSpan> spans, List<GuideLink> links) {
  final named = [
    for (final span in spans)
      if (span.link != null) span else ..._namedIn(span, links),
  ];
  if (named.length == spans.length) return spans;
  // The name leads there now, and Ridge has no left or right.
  return [
    for (final span in named)
      LiveSpan(
        span.text.replaceAll(_elsewhere, ''),
        link: span.link,
        strong: span.strong,
      ),
  ];
}

/// "(See link on left sidebar.)", ", see 'Downloads' on the right,".
final _elsewhere = RegExp(
  r"""\s*\(see link on (the )?(left|right)( side ?bar)?\.?\)|"""
  r""",? see ['‘"“]\w+['’"”] on the (left|right),?""",
  caseSensitive: false,
);

Iterable<LiveSpan> _namedIn(LiveSpan span, List<GuideLink> links) sync* {
  final lower = span.text.toLowerCase();
  ({int at, int end, Uri link})? found;
  bool letter(int at) =>
      at >= 0 && at < lower.length && RegExp('[a-z0-9]').hasMatch(lower[at]);
  for (final GuideLink(:label, :address) in links) {
    final words = label.toLowerCase().split(' ');
    for (final name in [
      words.join(' '),
      // "Transcript request form" for the "Academic transcript request form".
      if (words.length > 3) words.skip(1).join(' '),
    ]) {
      if (name.length < 11 || !name.contains(' ')) continue;
      final at = lower.indexOf(name);
      if (at < 0 ||
          letter(at - 1) ||
          letter(at + name.length) ||
          found != null && found.at <= at) {
        continue;
      }
      found = (at: at, end: at + name.length, link: address);
      break;
    }
  }
  if (found == null) {
    yield span;
    return;
  }
  LiveSpan part(int from, int to, [Uri? link]) =>
      LiveSpan(span.text.substring(from, to), link: link, strong: span.strong);
  if (found.at > 0) yield part(0, found.at);
  yield part(found.at, found.end, found.link);
  if (found.end < span.text.length) {
    // Once is enough: the rest names other things.
    final rest = [
      for (final link in links)
        if (link.address != found.link) link,
    ];
    yield* _namedIn(part(found.end, span.text.length), rest);
  }
}
