/// How marks are called where there is little room, such as under a mountain.
///
/// Lecturers name marks for themselves: "CSC2002S 2026 Test 2: Thursday 3rd
/// September [due 24 August 23:55]". On the page of that course its own code
/// and the year say nothing, and what follows a colon is detail. The list has
/// every name as it is.
library;

/// Between the name of a mark and its detail: ":" but not in "23:55", and " - ".
final _cut = RegExp(r'(?<!\d):|:(?!\d)|\s[-–—|]\s');
final _brackets = RegExp(r'\([^()]*\)|\[[^\[\]]*\]|\{[^{}]*\}');

/// A year on its own, and not in a date such as 2026-08-24.
final _year = RegExp(r'(?<![\w]|\d[/.\-])20\d\d(?![A-Za-z0-9]|[/.\-]\d)');
final _edges = RegExp(r'^[\s:;,|/_\-–—]+|[\s:;,|/_\-–—]+$');
final _meaning = RegExp(r'\p{L}{3,}', unicode: true);

String _tidy(String text) =>
    text.replaceAll(RegExp(r'\s+'), ' ').replaceAll(_edges, '').trim();

/// [name] without the code of its [course], the year, whatever stands in
/// brackets, and everything after a colon or a dash. Each of these stays when
/// nothing that means anything would be left.
String shortMarkName(String name, {String course = ''}) {
  final whole = _tidy(name);
  String without(String text, Pattern part) {
    final left = _tidy(text.replaceAll(part, ' '));
    return _meaning.hasMatch(left) ? left : text;
  }

  var short = without(whole, _brackets);
  // "CSC2002S" is also written "csc 2002" and "CSC2002S_2026".
  final code = RegExp(r'^([A-Za-z]{3})\s?(\d{4})').firstMatch(course.trim());
  if (code != null) {
    short = without(
      short.replaceAll('_', ' '),
      RegExp(
        '(?<![A-Za-z0-9])${code[1]}\\s?${code[2]}[A-Za-z]{0,2}(?![A-Za-z0-9])',
        caseSensitive: false,
      ),
    );
  }
  short = without(short, _year);
  for (final cut in _cut.allMatches(short)) {
    final before = _tidy(short.substring(0, cut.start));
    if (_meaning.hasMatch(before)) return before;
  }
  return short;
}

/// The words of [text] without the signs around them.
List<String> _words(String text) => [
  for (final word in text.split(RegExp(r'\s+')))
    if (word.replaceAll(RegExp(r'^[\[({:,;\-–—|]+|[\])}:,;\-–—|]+$'), '')
        case final bare when bare.isNotEmpty)
      bare,
];

/// The short name of each of [names], in the same order.
///
/// Where several come out the same, such as two times "Closed Practical", each
/// keeps the words that only it has: "Closed Practical Thursday 3rd". Only two
/// marks with the very same name stay the same.
List<String> shortMarkNames(List<String> names, {String course = ''}) {
  final short = [for (final name in names) shortMarkName(name, course: course)];
  final groups = <String, List<int>>{};
  for (final (i, name) in short.indexed) {
    groups.putIfAbsent(name.toLowerCase(), () => []).add(i);
  }
  for (final group in groups.values) {
    if (group.length < 2) continue;
    final rest = <int, List<String>>{};
    for (final i in group) {
      final left = _words(names[i]);
      for (final word in _words(short[i])) {
        final at = left.indexWhere(
          (other) => other.toLowerCase() == word.toLowerCase(),
        );
        if (at >= 0) left.removeAt(at);
      }
      rest[i] = left;
    }
    final shared = rest.values
        .map((words) => {for (final word in words) word.toLowerCase()})
        .reduce((a, b) => a.intersection(b));
    final own = {
      for (final MapEntry(key: i, value: words) in rest.entries)
        i: [
          for (final word in words)
            if (!shared.contains(word.toLowerCase())) word,
        ],
    };
    for (final i in group) {
      if (own[i]!.isNotEmpty) short[i] = '${short[i]} ${own[i]!.join(' ')}';
    }
  }
  return short;
}
