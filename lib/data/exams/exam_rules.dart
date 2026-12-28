import 'package:flutter/foundation.dart';

/// What UCT's exam policy manual tells a student about the day itself, in
/// UCT's own sentences. A rule that Ridge does not find is not there, and is
/// never made up.
@immutable
class ExamRules {
  const ExamRules(
    this._words, {
    this.opensBefore,
    this.closesAfter,
    this.stayFirst,
    this.stayLast,
    this.devices = const [],
  });

  final Map<ExamRule, String> _words;

  /// Minutes before the start from which candidates may go in.
  final int? opensBefore;

  /// Minutes after the start from which nobody is let in any more.
  final int? closesAfter;

  /// The minutes at the beginning, and at the end, in which nobody may leave.
  final int? stayFirst;
  final int? stayLast;

  /// "cellphones", "calculators", "watches": what the rule about devices names.
  final List<String> devices;

  /// UCT's sentence, or null when the manual has none.
  String? operator [](ExamRule rule) => _words[rule];

  bool get isEmpty => _words.isEmpty;
}

enum ExamRule {
  /// The student card has to be there.
  card,

  /// And what happens without it.
  forgotten,

  /// When the doors open.
  doors,
  late,
  leaving,
  notes,
  devices,

  /// Who can allow a calculator.
  exceptions,
  switchedOff,
  dictionaries,

  /// Extra time is written in another venue.
  extraTime,
  ill,
}

/// How UCT words each of them, within one sentence.
final _patterns = {
  ExamRule.card: RegExp(
    r'\bstudents are required to present their student (?:registration )?cards?\b',
    caseSensitive: false,
  ),
  ExamRule.forgotten: RegExp(
    r'\bstudent fails to present .{0,60}\bcard at an examination written on '
    r'campus\b',
    caseSensitive: false,
  ),
  ExamRule.doors: RegExp(
    r'\bcandidates are permitted to enter (\S+(?: \S+)?) minutes before an '
    r'examination\b',
    caseSensitive: false,
  ),
  ExamRule.late: RegExp(
    r'\bno latecomers may be admitted to the venue after (.{1,20}?) (?:has|have) '
    r'elapsed\b',
    caseSensitive: false,
  ),
  ExamRule.leaving: RegExp(
    r'\byou may not leave during the first (\S+) or the last (\S+) minutes of '
    r'the examination\b',
    caseSensitive: false,
  ),
  ExamRule.notes: RegExp(
    r'\bany books, notes, bags\b.*\bmust be placed\b',
    caseSensitive: false,
  ),
  ExamRule.devices: RegExp(
    r'\bno student .*\bon their person or desk any device\b',
    caseSensitive: false,
  ),
  ExamRule.exceptions: RegExp(
    r'\bexceptions may be granted by course conven[oe]rs\b',
    caseSensitive: false,
  ),
  ExamRule.switchedOff: RegExp(
    r'\bdevice\b.*\bmust be switched off\b',
    caseSensitive: false,
  ),
  ExamRule.dictionaries: RegExp(
    r'^dictionaries are not allowed\b',
    caseSensitive: false,
  ),
  ExamRule.extraTime: RegExp(
    r'\bextra time concessions\b.*\bextra time venue\b',
    caseSensitive: false,
  ),
  ExamRule.ill: RegExp(
    r'\bcandidate who has to leave the examination venue for medical reasons\b',
    caseSensitive: false,
  ),
};

/// Finds the rules in [lines], the paragraphs of the manual.
ExamRules readExamRules(Iterable<String> lines) {
  final words = <ExamRule, String>{};
  int? opensBefore, closesAfter, stayFirst, stayLast;
  var devices = const <String>[];
  for (final line in lines) {
    // A heading or a list of contents rules nothing.
    if (!RegExp(r'[.!]\)?$').hasMatch(line)) continue;
    for (final sentence in _sentences(line)) {
      for (final MapEntry(key: rule, value: pattern) in _patterns.entries) {
        if (words.containsKey(rule)) continue;
        final match = pattern.firstMatch(sentence);
        if (match == null) continue;

        // A rule about time is only one with its time.
        switch (rule) {
          case ExamRule.doors:
            if ((opensBefore = _minutes(match[1]!)) == null) continue;
          case ExamRule.late:
            if ((closesAfter = _span(match[1]!)) == null) continue;
          case ExamRule.leaving:
            final first = _minutes(match[1]!), last = _minutes(match[2]!);
            if (first == null || last == null) continue;
            (stayFirst, stayLast) = (first, last);
          case ExamRule.devices:
            devices = _named(sentence);
          case _:
        }
        words[rule] = sentence;
        break;
      }
    }
  }
  return ExamRules(
    Map.unmodifiable(words),
    opensBefore: opensBefore,
    closesAfter: closesAfter,
    stayFirst: stayFirst,
    stayLast: stayLast,
    devices: List.unmodifiable(devices),
  );
}

/// The sentences of a paragraph without its number. What is only there to be
/// called out in capitals is written as people write.
Iterable<String> _sentences(String line) => line
    .replaceFirst(RegExp(r'^(?:\d{1,2}\.)+\d*\s+|^\d{1,2}(?:\.\d+)+\s+'), '')
    .split(RegExp(r'(?<=[a-zA-Z)][.!?])\s+(?=[A-Z])'))
    // "e.g. a calculator" and "(E.G. NON-…" are one sentence.
    .fold(<String>[], (sentences, part) {
      final before = sentences.lastOrNull;
      if (before != null &&
          RegExp(
            r'\b(?:e\.g|i\.e|etc|no)\.$',
            caseSensitive: false,
          ).hasMatch(before)) {
        sentences.last = '$before $part';
      } else {
        sentences.add(part);
      }
      return sentences;
    })
    .map((sentence) => _unshouted(sentence.trim()))
    .where((sentence) => sentence.isNotEmpty);

String _unshouted(String text) {
  if (text != text.toUpperCase()) return text;

  final words = text
      .toLowerCase()
      .replaceAll(RegExp(r'\buct\b'), 'UCT')
      .replaceAllMapped(RegExp(r'\bmp(\d)\b'), (match) => 'MP${match[1]}')
      .replaceAll(
        RegExp(r'\bipods?\b'),
        text.contains('IPODS') ? 'iPods' : 'iPod',
      )
      .replaceAll('“i”', '“I”');
  return words[0].toUpperCase() + words.substring(1);
}

const _numbers = {
  'five': 5,
  'ten': 10,
  'fifteen': 15,
  'twenty': 20,
  'thirty': 30,
  'forty': 40,
  'forty-five': 45,
  'fifty': 50,
  'sixty': 60,
  'ninety': 90,
};

/// Between a moment and three hours, or it is a slip or something else.
int? _minutes(String words) {
  final text = words.toLowerCase().trim();
  final minutes = int.tryParse(text) ?? _numbers[text];
  return minutes == null || minutes < 1 || minutes > 180 ? null : minutes;
}

/// "an hour", "one hour", "30 minutes".
int? _span(String words) => switch (words.toLowerCase().trim()) {
  'an hour' || 'one hour' || '1 hour' => 60,
  'half an hour' => 30,
  final text => _minutes(text.replaceFirst(RegExp(r' minutes?$'), '')),
};

/// What a sentence lists after "including (but not limited to)".
List<String> _named(String sentence) {
  final list = RegExp(
    r'\bincluding\b(?: \(but not limited to\))? (.+?)\.?$',
    caseSensitive: false,
  ).firstMatch(sentence)?[1];
  if (list == null) return const [];

  final names = [
    for (final name in list.split(RegExp(r',\s*(?:and\s+)?|\s+and\s+')))
      if (name.trim() case final name when name.isNotEmpty) name,
  ];
  // Anything longer is not a list of things.
  return names.any((name) => name.length > 24) ? const [] : names;
}
