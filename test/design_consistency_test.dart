import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Keeps every screen on the shared design system (docs/ridge-design.md).
///
/// A deliberate exception needs `// design: <reason>` on the same line or the
/// line above it.
final _rules = <RegExp, String>{
  RegExp(r'(?<!\w)Icons\.'): 'Use Phosphor Regular, Fill, Duotone or Bold.',
  RegExp(r'PhosphorIcons(Light|Thin)\b'):
      'Use Phosphor Regular, Fill, Duotone or Bold.',
  RegExp(r'\bfontSize:'): 'Use a context.type role or RidgeType.figure.',
  RegExp(r'\bfontFamily:'): 'Use a context.type role.',
  RegExp(r'RidgeType\.(display|mono)\b'):
      'Use a context.type role or RidgeType.figure.',
  RegExp(r'(?<!\w)Color\(0x'): 'Use context.rc or a RidgePaint.',
  RegExp(r'(?<!\w)Colors\.(?!white|black|transparent)'):
      'Use context.rc or a RidgePaint.',
  RegExp(r'RidgeColors\.(night|day)\b'):
      'Use context.rc so both appearances work.',
  RegExp(r'(Radius\.circular|ridgeShape)\(\s*\d'): 'Use a RidgeRadius.',
  RegExp(r'(?<!\w)(Sliver)?AppBar\('): 'Use RidgePage or RidgeHeader.',
  RegExp(r'(?<!\w)(Filled|Outlined|Elevated|Text|Icon)Button(\.\w+)?\('):
      'Use RidgeButton or RidgeRoundButton.',
  RegExp(r'(?<!\w)(Choice|Filter|Action|Input)?Chip\('):
      'Use RidgeChip, RidgeChipBar or RidgeTag.',
  RegExp(r'(?<!\w)(Switch|Checkbox|Radio)?ListTile\(|(?<!\w)ExpansionTile\('):
      'Use RidgeRow, RidgeSwitchRow or RidgeGroup.',
  RegExp(r'(?<!\w)Card\('): 'Use RidgeCard.',
  RegExp(r'(?<!\w)AnimatedSize\('):
      'Use RidgeResize. AnimatedSize breaks under reduced motion.',
  RegExp(r'(?<!\w)TextF(orm)?(F)?ield\('):
      'Use RidgeSearchField or RidgeTextField.',
  RegExp(r'\bshowModalBottomSheet\b'): 'Use showRidgeSheet.',
  RegExp(r'\bshowDialog\b|(?<!\w)AlertDialog\('): 'Use showRidgeConfirm.',
  RegExp(r'(?<!\w)SnackBar\('): 'Use showRidgeToast.',
  RegExp(r'(?<!\w)(Circular|Linear)ProgressIndicator\('):
      'Use RidgeLoader, RidgeSkeleton, RidgeBar or RidgeRing.',
  RegExp(r'(?<!\w)InkWell\(|(?<!\w)TabBar\('):
      'Use RidgePress or RidgeSegment.',
  RegExp(r'(?<!\w)(PageBody|SectionTitle|EmptyState|Notice)\('):
      'Use RidgePage, RidgeSection, RidgeEmpty or RidgeNote.',
  RegExp(r"border-left|(?<!\w)(left|start): BorderSide\("):
      'No coloured line at the left. Use RidgeCourseMark, RidgeNote or ink.',
};

/// Looks that take more than one line of code.
final _shapes = <RegExp, String>{
  RegExp(r'width: [2-8](\.\d+)?,\s*height: ([2-9]\d|\d{3})\b'):
      'No coloured strip beside a row. Use RidgeCourseMark or a RidgeGlyph.',
  RegExp(r'RidgeCard\(\s*(key: [^,]+,\s*)?color: [^,?]*(washOf\(|\.wash\b)'):
      'A whole card is paper or painted, never tinted.',
};

List<String> violations(Iterable<File> files) => [
  for (final file in files)
    for (final (index, line) in file.readAsLinesSync().indexed)
      if (!line.trimLeft().startsWith('//') &&
          !line.contains('// design:') &&
          (index == 0 ||
              !file.readAsLinesSync()[index - 1].contains('// design:')))
        for (final rule in _rules.entries)
          if (rule.key.hasMatch(line))
            '${file.path}:${index + 1}  ${line.trim()}\n    ${rule.value}',
];

List<String> shapes(Iterable<File> files) => [
  for (final file in files)
    if (file.readAsStringSync() case final source)
      for (final rule in _shapes.entries)
        for (final match in rule.key.allMatches(source))
          if (!source
              .substring(source.lastIndexOf('\n', match.start) + 1, match.end)
              .contains('// design:'))
            '${file.path}:'
                '${'\n'.allMatches(source.substring(0, match.start)).length + 1}'
                '\n    ${rule.value}',
];

Iterable<File> dartFiles(String path) =>
    Directory(path)
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));

void main() {
  for (final folder in Directory(
    'lib/features',
  ).listSync()..sort((a, b) => a.path.compareTo(b.path))) {
    final name = folder.uri.pathSegments.lastWhere((part) => part.isNotEmpty);
    test('$name uses the shared design system', () {
      final files = dartFiles(folder.path).toList();
      final found = [...violations(files), ...shapes(files)];
      expect(found, isEmpty, reason: '\n${found.join('\n')}');
    });
  }

  test('app uses the shared design system', () {
    final found = violations(dartFiles('lib/app'));
    expect(found, isEmpty, reason: '\n${found.join('\n')}');
  });
}
