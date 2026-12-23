import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../data/live/live.dart';
import '../../data/practical/guide_article.dart';
import '../../data/practical/guide_contacts.dart';
import '../../data/practical/guide_shapes.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../services/service_navigation.dart';
import 'guide_blocks.dart';

/// Opens a page or a file in Ridge, and a number or an address where the phone
/// handles it.
Future<void> openGuideLink(
  BuildContext context,
  CampusStore store,
  Uri link, {
  required String title,
}) => link.scheme == 'https' && !GuideLink.leadsToFile(link)
    ? openServiceLink(context, store, '$link', title: title)
    : openLink(context, '$link', title: title);

/// Whether [openGuideLink] leads out of Ridge. See [linkLeaves].
bool guideLinkLeaves(Uri link) =>
    GuideLink.leadsToFile(link) ? linkLeaves(link) : serviceLinkLeaves('$link');

/// Text of an official page: headings, paragraphs with links, steps to follow,
/// cases to choose from, notices, lists and tables, each in a shape of its own.
/// Without margins at the sides, and selectable.
class GuideSections extends StatelessWidget {
  const GuideSections(
    this.sections, {
    super.key,
    required this.store,
    required this.paint,
    this.onSurface = false,
  });

  final List<LiveSection> sections;
  final CampusStore store;
  final RidgePaint paint;

  /// Inside a fold, a `RidgeReading` or a card of your own: small headings, no
  /// cards and no space below. Otherwise every heading gets a card.
  final bool onSurface;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final section in sections)
        if (section.heading.isNotEmpty || section.blocks.isNotEmpty) section,
    ];
    if (onSurface) return SelectionArea(child: _text(shown));

    final levels = [
      for (final section in shown)
        if (section.heading.isNotEmpty) section.level,
    ];
    final top = levels.isEmpty ? 0 : levels.reduce((a, b) => a < b ? a : b);
    final parts = <List<LiveSection>>[];
    for (final section in shown) {
      final starts = section.heading.isEmpty || section.level == top;
      if (starts || parts.isEmpty) parts.add([]);
      parts.last.add(section);
    }
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, part) in parts.indexed) ...[
            if (part.first.heading.isNotEmpty)
              RidgeSection(part.first.heading)
            else if (index > 0)
              const SizedBox(height: RidgeSpace.m),
            if (part.length > 1 || part.first.blocks.isNotEmpty)
              RidgeCard(child: _text(part, titled: true)),
          ],
        ],
      ),
    );
  }

  Widget _text(List<LiveSection> sections, {bool titled = false}) =>
      GuideShapes(
        [
          for (final (index, section) in sections.indexed) ...[
            if (section.heading.isNotEmpty && !(titled && index == 0))
              HeadingShape(section.heading),
            ...shapesOf(section.blocks),
          ],
        ],
        store: store,
        paint: paint,
        name: sections.firstOrNull?.heading ?? '',
      );
}

/// Running text with its links, phone numbers and e-mail addresses.
class GuideText extends StatefulWidget {
  const GuideText(this.spans, {super.key, required this.store, this.style});

  final List<LiveSpan> spans;
  final CampusStore store;
  final TextStyle? style;

  @override
  State<GuideText> createState() => _GuideTextState();
}

class _GuideTextState extends State<GuideText> {
  final _taps = <TapGestureRecognizer>[];

  void _clear() {
    for (final tap in _taps) {
      tap.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final link = context.rc.link;
    return Text.rich(
      TextSpan(
        children: [
          for (final span in withContactLinks(widget.spans))
            TextSpan(
              text: span.link == null ? span.text : _shown(span),
              recognizer: span.link == null ? null : _tap(span),
              style: TextStyle(
                color: span.link == null ? null : link,
                fontWeight: span.strong || span.link != null
                    ? FontWeight.w600
                    : null,
              ),
            ),
        ],
      ),
      style: widget.style ?? context.type.body,
    );
  }

  /// An address written out in a sentence reads as the site it leads to.
  static String _shown(LiveSpan span) {
    final address = Uri.tryParse(span.text.trim());
    return address != null && address.scheme == 'https'
        ? address.host.replaceFirst('www.', '')
        : span.text;
  }

  TapGestureRecognizer _tap(LiveSpan span) {
    final tap = TapGestureRecognizer()
      ..onTap = () => openGuideLink(
        context,
        widget.store,
        span.link!,
        title: tidy(span.text),
      );
    _taps.add(tap);
    return tap;
  }
}
