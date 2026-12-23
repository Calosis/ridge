import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Keeps what changes from term to term out of the code: opening hours,
/// amounts in rand and dates. Ridge reads those from official pages while it
/// runs (lib/data/live).
///
/// Numbers, usernames and names that hardly ever change may be typed in, next
/// to a comment that names the official page they were checked on.
///
/// A deliberate exception needs `// fact: <reason>` on the same line or the
/// line above it.
const _month =
    r'(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|June?|July?|'
    r'Aug(?:ust)?|Sept?(?:ember)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)';
const _weekday = r'(?:Mon|Tue|Wed|Thu|Fri|Sat|Sun)[a-z]*';

final _inText = <RegExp, String>{
  RegExp(r'(?<![\d+:.])(?:[01]?\d|2[0-3])[:h][0-5]\d(?![\d:])'):
      'a time of day',
  RegExp(r'\b(?:1[0-2]|[1-9])(?:[:.][0-5]\d)?\s?[ap]\.?m\b'): 'a time of day',
  RegExp('\\b$_weekday\\s*(?:to|until|[-–])\\s*$_weekday\\b'): 'opening days',
  RegExp(r'\bR(?:\s|\\u00a0)?\d'): 'an amount in rand',
  RegExp(r'\b\d+\s?rand\b', caseSensitive: false): 'an amount in rand',
  RegExp('\\b\\d{1,2}(?:st|nd|rd|th)?\\s$_month\\b'): 'a date',
  RegExp('\\b$_month\\s\\d{1,2}\\b'): 'a date',
  RegExp(r'(?<![\d/_-])20[2-4]\d(?![\d_])'): 'a year',
};
final _inCode = <RegExp, String>{
  RegExp(r'\bDateTime(?:\.utc)?\(\s*20[2-4]\d'): 'a date',
};

/// Single and double quotes, one line at a time.
final _quoted = RegExp(r"""'(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*"|'[^']*$""");
final _exception = RegExp(r'//\s*fact:\s*\S.{9,}');

/// The line without a comment at its end. "https://" is not a comment.
String _code(String line) => line.replaceFirst(RegExp(r'(?<!:)//.*$'), '');

List<String> typedInFacts(String path, List<String> lines) {
  final found = <String>[];
  for (final (index, line) in lines.indexed) {
    final trimmed = line.trimLeft();
    if (trimmed.startsWith('//') ||
        trimmed.startsWith('/*') ||
        trimmed.startsWith('*') ||
        trimmed.startsWith('import ') ||
        trimmed.startsWith('export ') ||
        _exception.hasMatch(line) ||
        (index > 0 && _exception.hasMatch(lines[index - 1]))) {
      continue;
    }
    final code = _code(line);
    final text = _quoted.allMatches(code).map((m) => m[0]!).join('\n');
    final what = {
      for (final MapEntry(:key, :value) in _inText.entries)
        if (key.hasMatch(text)) value,
      for (final MapEntry(:key, :value) in _inCode.entries)
        if (key.hasMatch(code)) value,
    };
    if (what.isNotEmpty) {
      found.add('$path:${index + 1}  ${line.trim()}\n    ${what.join(', ')}');
    }
  }
  return found;
}

void main() {
  test('nothing that changes is typed into the app', () {
    final found = [
      for (final (folder, extension) in const [
        ('lib', '.dart'),
        ('android/app/src/main/kotlin', '.kt'),
        ('ios/Runner', '.swift'),
      ])
        if (Directory(folder).existsSync())
          for (final file
              in Directory(folder)
                  .listSync(recursive: true)
                  .whereType<File>()
                  .where((file) => file.path.endsWith(extension)))
            ...typedInFacts(file.path, file.readAsLinesSync()),
    ];
    expect(
      found,
      isEmpty,
      reason:
          '\n${found.join('\n')}\nRead it from an official page instead: '
          'see lib/data/live/live_source.dart.',
    );
  });

  test('the check sees facts, and leaves the rest alone', () {
    for (final fact in [
      "'Open 08:30 to 17:00'",
      "'Open from 8h30'",
      "'Closes at 5pm'",
      "'Monday to Friday'",
      "'Mon–Fri'",
      "'A new card costs R150'",
      "'A new card costs R 1 500.00'",
      "'150 rand'",
      "'Ends on 14 March'",
      "'Ends on March 14'",
      "'Fees for 2027'",
      'final start = DateTime.utc(2027, 2, 15);',
    ]) {
      expect(typedInFacts('x', [fact]), hasLength(1), reason: fact);
    }
    for (final fine in [
      "'\$hour:\$minute'",
      '/// "Tomorrow, 14:00"',
      "final x = 3; // until 14:00",
      "'\$text+02:00'",
      "'https://example.org/2027/a'",
      "'R\\u00a0\$whole'",
      "'021 000 0000'",
      "'schedule:visible-v1'",
      "'Route 12 and May'",
      "productId = '2062'",
      '/** "17:00" over "today" */',
      'const Duration(hours: 14)',
      "import 'a_2027.dart';",
    ]) {
      expect(typedInFacts('x', [fine]), isEmpty, reason: fine);
    }

    const fact = "'Open 08:30 to 17:00'";
    expect(
      typedInFacts('x', ['// fact: an example in the entry form', fact]),
      isEmpty,
    );
    expect(typedInFacts('x', ['// fact:', fact]), hasLength(1));
    expect(typedInFacts('x', ['// fact: ok', fact]), hasLength(1));
  });
}
