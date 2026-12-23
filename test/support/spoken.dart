import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

/// One stop of a screen reader: what it says there, and what it is.
typedef Spoken = ({String words, bool heading, bool button, bool tap});

/// Every stop on the page, in the order a screen reader takes. Needs
/// `tester.ensureSemantics()`.
List<Spoken> spoken(WidgetTester tester) {
  final all = <Spoken>[];
  void walk(SemanticsNode node) {
    final data = node.getSemanticsData();
    final flags = data.flagsCollection;
    final words = [
      data.label,
      data.value,
    ].where((part) => part.isNotEmpty).join(', ');
    if (!flags.isHidden &&
        (words.isNotEmpty || data.hasAction(SemanticsAction.tap))) {
      all.add((
        words: words,
        heading: flags.isHeader,
        button: flags.isButton,
        tap: data.hasAction(SemanticsAction.tap),
      ));
    }
    if (node.mergeAllDescendantsIntoThisNode) return;
    node
        .debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)
        .forEach(walk);
  }

  for (final view in tester.binding.renderViews) {
    if (view.owner?.semanticsOwner?.rootSemanticsNode case final root?) {
      walk(root);
    }
  }
  return all;
}

/// The stops of a page that say these words and nothing else, in this order: a
/// text is not part of the heading below it, nor of a button after that.
void expectApart(
  WidgetTester tester, {
  List<String> text = const [],
  List<String> headings = const [],
  List<Pattern> buttons = const [],
}) {
  final all = spoken(tester);
  Spoken only(Pattern words) {
    final found = all.where(
      (stop) => words.matchAsPrefix(stop.words)?.end == stop.words.length,
    );
    expect(
      found,
      hasLength(1),
      reason: '"$words" in:\n${all.map((stop) => stop.words).join('\n---\n')}',
    );
    return found.single;
  }

  for (final words in text) {
    final stop = only(words);
    expect((stop.heading, stop.tap), (false, false), reason: words);
  }
  for (final words in headings) {
    final stop = only(words);
    expect((stop.heading, stop.tap), (true, false), reason: words);
  }
  for (final words in buttons) {
    final stop = only(words);
    expect(
      (stop.heading, stop.button, stop.tap),
      (false, true, true),
      reason: '$words',
    );
  }
  final order = [
    for (final words in [...text, ...headings, ...buttons])
      all.indexOf(only(words)),
  ];
  expect(order, [...order]..sort(), reason: 'The order of a screen reader');
}
