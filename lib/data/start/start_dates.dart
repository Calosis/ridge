import 'package:flutter/foundation.dart';

import '../campus_info/published_text.dart';

/// Days that UCT printed somewhere in a text, from [first] up to and including
/// [last]. Both are campus dates.
@immutable
class StartSpan {
  const StartSpan(this.first, this.last, {this.from = false, this.sure = true});

  final DateTime first;
  final DateTime last;

  /// Printed as "From ...", without an end.
  final bool from;

  /// Whether the text itself names the year, or a weekday that only fits this
  /// one. Pages of UCT are changed line by line, and what is left from last
  /// year looks the same.
  final bool sure;

  bool get isOneDay => first == last;

  @override
  bool operator ==(Object other) =>
      other is StartSpan &&
      other.first == first &&
      other.last == last &&
      other.from == from &&
      other.sure == sure;

  @override
  int get hashCode => Object.hash(first, last, from, sure);

  @override
  String toString() =>
      '${from ? 'from ' : ''}$first - $last${sure ? '' : ' (?)'}';
}

const _weekday = r'(?:(Mon|Tue|Wed|Thu|Fri|Sat|Sun)[a-z]*,? )?';
const _day = r'(?<!\d)(\d{1,2})(?:st|nd|rd|th)?';

final _dates = RegExp(
  '(?:$_weekday$_day(?: ([A-Za-z]{3,9}))?,?(?: (20\\d\\d))?'
  r' ?(?:-|–|—|\bto\b|\buntil\b) ?)?'
  '$_weekday$_day ([A-Za-z]{3,9})\\.?,?(?: (20\\d\\d))?(?!\\d)',
);

final _open = RegExp(r'\b(?:from|between)(?: around)?$', caseSensitive: false);
final _not = RegExp(r'\bexcept(?: on| for)?$', caseSensitive: false);

/// Every date in [text], in the order it is printed.
///
/// A date without a year is one of [year], unless its weekday says that it is
/// not. Then it is left out: it stands there from another year, or one of the
/// two is a slip of the pen, and nobody can tell which.
List<StartSpan> datesIn(String text, {required int year}) {
  final line = oneLine(text);
  final found = <StartSpan>[];
  for (final match in _dates.allMatches(line)) {
    final before = line.substring(0, match.start).trimRight();
    if (_not.hasMatch(before)) continue;

    final lastMonth = monthNumber(match[7]!);
    if (lastMonth == null) continue;
    final ranged = match[2] != null;
    final firstMonth = match[3] == null ? lastMonth : monthNumber(match[3]!);
    if (firstMonth == null) continue;

    final printed =
        int.tryParse(match[8] ?? '') ?? int.tryParse(match[4] ?? '');
    final lastYear = printed ?? year;
    final firstYear =
        int.tryParse(match[4] ?? '') ??
        (firstMonth > lastMonth ? lastYear - 1 : lastYear);
    final last = dayOf(lastYear, lastMonth, int.parse(match[6]!));
    final first = ranged
        ? dayOf(firstYear, firstMonth, int.parse(match[2]!))
        : last;
    if (first == null || last == null || last.isBefore(first)) continue;

    bool wrong(String? word, DateTime day) =>
        word != null && weekdayNumber(word) != day.weekday;
    if (wrong(match[1], first) || wrong(match[5], last)) continue;
    found.add(
      StartSpan(
        first,
        last,
        from: !ranged && _open.hasMatch(before),
        sure: printed != null || match[1] != null || match[5] != null,
      ),
    );
  }
  return found;
}

/// The years that [text] names, without those that only stand in an address.
Set<int> yearsIn(String text) => {
  for (final match in RegExp(r'(?<![\d/_-])20\d\d(?![\d_])').allMatches(text))
    int.parse(match[0]!),
};

/// The first day of the first and the last day of the last of [spans]. Null
/// without any.
StartSpan? allOf(Iterable<StartSpan> spans) {
  if (spans.isEmpty) return null;
  final first = spans
      .map((s) => s.first)
      .reduce((a, b) => b.isBefore(a) ? b : a);
  final last = spans.map((s) => s.last).reduce((a, b) => b.isAfter(a) ? b : a);
  return StartSpan(
    first,
    last,
    from: spans.any((span) => span.from && span.last == last),
    sure: spans.every((span) => span.sure),
  );
}
