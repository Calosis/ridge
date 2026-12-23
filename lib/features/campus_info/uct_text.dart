import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../data/live/live.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../practical/guide_text.dart';

/// A price, or a day by which something has to be done. A part that has one is
/// open from the start.
final _pressing = RegExp(
  r'\bR ?\d|\bdeadlines?\b|\bclos(?:es?|ing)\b|\bno later than\b|'
  r'\b(?:by|before|until) (?:[A-Z][a-z]+day,? )?\d{1,2} [A-Z][a-z]+',
);

/// Text of a UCT page. A short one stands on one card. Of a longer one there is
/// the beginning, and then its parts to open.
class UctText extends StatelessWidget {
  const UctText(
    this.sections, {
    super.key,
    required this.title,
    required this.store,
    required this.paint,
  });

  /// About as much as fits on half a screen.
  static const _short = 480;

  final List<LiveSection> sections;
  final String title;
  final CampusStore store;
  final RidgePaint paint;

  @override
  Widget build(BuildContext context) {
    final before = sections.takeWhile((part) => part.heading.isEmpty).toList();
    final parts = sections.skip(before.length).toList();
    final length = sections.fold(0, (sum, part) => sum + part.text.length);
    if (parts.isEmpty || length <= _short) {
      return RidgeReading(
        title: title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, part) in sections.indexed) ...[
              if (index > 0) const SizedBox(height: RidgeSpace.m),
              if (part.heading.isNotEmpty) _heading(context, part.heading),
              _blocks(part),
            ],
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: RidgeSpace.m,
      children: [
        if (before.isNotEmpty)
          RidgeReading(
            title: title,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final part in before) _blocks(part)],
            ),
          ),
        RidgeFolds([
          for (final part in parts)
            RidgeFold(
              title: part.heading,
              summary: _summary(part),
              open: _pressing.hasMatch(part.text),
              child: _blocks(part),
            ),
        ]),
      ],
    );
  }

  /// The points of a list stay apart when they are put on one line.
  static String _summary(LiveSection part) => [
    for (final line in part.text.split('\n'))
      if (tidy(line) case final words when words.isNotEmpty) words,
  ].join(' · ');

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(bottom: RidgeSpace.xs),
    child: Semantics(
      header: true,
      child: Text(text, style: context.type.label),
    ),
  );

  Widget _blocks(LiveSection part) => GuideSections(
    [LiveSection(heading: '', level: 0, blocks: part.blocks)],
    store: store,
    paint: paint,
    onSurface: true,
  );
}
