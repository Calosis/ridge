import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Keeps the words of programmers out of what a student reads. Every text in
/// the sources is looked at, except what only a developer gets to see: a
/// `detail:`, or the message of a FormatException, StateError or assert. Never
/// show one of those on a page: `troubleWords(error)` in lib/data/trouble.dart
/// has the words for it.
///
/// A word that is right where it stands needs `// plain: <reason>` on the same
/// line or the line above it.
final _words = <RegExp, String>{
  _any(r'sync(?:s|ed|ing|hroni[sz]\w*)?'): 'say "update"',
  _any(r'servers?|API|HTTP|JSON|HTML|URLs?|SSO|endpoints?'):
      'name UCT, Amathuba, Outlook or the library',
  _any(r'pars(?:e|ed|ing)|configurations?|cookies?|tokens?|cach(?:e|ed|es)'):
      'leave it out',
  _any(r'null|exception|stack ?trace|error codes?|status codes?'):
      'leave it out',
  _any(r'(?:HTTP|error|status|code) ?\(?[1-5]\d\d\)?'): 'leave out the number',
  _any(r'responses?|(?:did not|didn’t|failed to) respond'):
      'say "isn’t answering right now"',
  _any(r'returned (?:an?|no|in\w+|un\w+)|unexpected|unreadable|malformed'):
      'say "isn’t answering right now"',
  _any(r'invalid|unrecogni[sz]ed'): 'say what to do instead',
  _any(r'timed? ?-?out|took too long'): 'say "isn’t answering right now"',
  _any(
    r'(?:service|source|server) (?:is |was )?(?:un\w+|not|could|did|failed)',
  ): 'say who: UCT, Amathuba, Outlook or the library',
  _any(
    r'(?:UCT|Microsoft|Amathuba|Outlook|login|sign-in|web|browser) sessions?|'
    r'sessions? (?:has |have |is )?(?:expired|ended|over|invalid|changed)|'
    r'ended your session',
  ): 'say "sign-in"',
  _any(r'(?:sign-in|login|log-in|connection|account) (?:has |have )?expired'):
      'say "your UCT sign-in ended"',
  _any(r'authenticat(?:e|ed|ion|ing)|credentials?|re-?login|log ?in again'):
      'say "sign in"',
  _any(r'(?:network )?requests? (?:failed|timed|could)'):
      'say what did not happen: "Not sent."',
  _any(r'retry|retries|retrying|reload|reloading'): 'say "try again"',
  _any(r'out of date|outdated|stale|offline copy|data feed|the feed'):
      'say when it was updated',
  _any(r'please|sorry|oops|unfortunately|apologi\w+|uh-oh|whoops'):
      'leave it out',
  // Every time in Ridge is a Cape Town time.
  _any(r'SAST'): 'leave it out',
  // "When UCT publishes them" is fine: somebody does it.
  _any(r'(?:un)?published'): 'say "UCT’s times", "out" or "listed"',
  _any(r'(?:un)?available|availability'): 'say "free", "open" or "there"',
  _any(r'currently|in order to|prior to|configured|editions?'): 'leave it out',
  _any(
    r'connect (?:to |your )?(?:UCT|Amathuba|Outlook|library|account)|'
    r'(?:dis|still |not )connected|disconnect|'
    r'connect(?:ed|ing) (?:to )?(?:UCT|Amathuba|Outlook)',
  ): 'say "sign in" or "sign out"',
  _any(r'(?:timed|direct|one-change) connections?|connections? to change'):
      'say "bus" or "trip"',
  _any(r'past (?:due|(?:its|the|their) deadlines?)'): 'say "overdue"',
  _any(r'(?:will )?appears? here'): 'say "show up here"',
  _any(
    r'(?:did|does|do|could|is|are|was|were|has|have|had|would|should) not|'
    r'can ?not|will not',
  ): 'write it as you say it: "didn’t"',
  RegExp(r'[a-z]!(?![=\w])'): 'no exclamation marks',
  RegExp(r'\w — |\w—\w| – [a-z]'): 'make it two sentences',
  // The page has a house in the bar. "Today" is the day, and starts a line.
  RegExp(
    r'(?<=[a-z] )Today(?![’\w])(?! (?:at|and|or)\b)|'
    r'\bToday (?:page|tab|screen)\b',
  ): 'the page is called Home',
};

RegExp _any(String words) =>
    RegExp('(?<![\\w’-])(?:$words)(?![\\w’])', caseSensitive: false);

/// What was thrown, put on a page as it is.
final _raw = RegExp(
  r'''(?:Text|RidgeNote|showRidgeToast)\([^;]*(?:error|reason|exception|\be)\.toString\(\)|'''
  r'''['"]\$\{?(?:e|err|exception|snapshot\.error)!?\}?['"]''',
);

/// Lines, or the line before them, whose text is for developers.
final _developer = RegExp(
  r'(?:FormatException|StateError|ArgumentError(?:\.value)?|UnsupportedError|'
  r'TimeoutException|UnimplementedError|IOException|IllegalStateException|'
  r'assert|debugPrint|logRequest|logAnswer|developer\.log|Log\.\w|print|'
  r'result\.error|FlutterError|check|require|error|objectList)\($|'
  r'(?:FormatException|StateError|ArgumentError(?:\.value)?|UnsupportedError|'
  r'TimeoutException|UnimplementedError|IOException|IllegalStateException|'
  r'assert|debugPrint|logRequest|logAnswer|developer\.log|Log\.\w|print|'
  r'''result\.error|FlutterError|check|require|objectList)\(.*['"]|'''
  r'\b(?:detail|debugLabel|reason|words):|\bReg(?:Exp|ex)\(|\bcontains\(|'
  // Why a PDF was not read, for the log.
  r'\brefuse\(|RemoteException\(',
);

final _quoted = RegExp(r"""'(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*"|'[^']*$""");
final _xml = RegExp(r'<string name="[^"]+">([^<]*)</string>');
final _filled = RegExp(r'\$\{(?:[^{}]|\{[^{}]*\})*\}|\$\w+');
final _exception = RegExp(r'//\s*plain:\s*\S.{9,}|<!--\s*plain:\s*\S.{9,}');

/// Text for people has two words or starts with a capital. Keys, paths, styles
/// and patterns do not count.
bool _isText(String quoted) {
  final text = quoted.replaceAll(_filled, 'x');
  if (RegExp(r'[<>{}\\|]|://|^.[/#.]|[a-z][A-Z]|\w[=;]').hasMatch(text)) {
    return false;
  }
  return RegExp(r'[A-Za-z’]{2,},? +[A-Za-z’]{2,}').hasMatch(text) ||
      RegExp(r'''^['"](?:Retry|Reload|Sync|Synced|Syncing|Error|Offline)['"]''')
          .hasMatch(text);
}

List<String> technicalWords(String path, List<String> lines) {
  final found = <String>[];
  for (final (index, line) in lines.indexed) {
    final trimmed = line.trimLeft();
    final before = index > 0 ? lines[index - 1] : '';
    // The call that a line is an argument of, a line or two up.
    final calls = [
      for (var back = 1; back <= 2 && back <= index; back++)
        lines[index - back].trimRight(),
    ];
    if (trimmed.startsWith('//') ||
        trimmed.startsWith('<!--') && !line.contains('<string') ||
        trimmed.startsWith('/*') ||
        trimmed.startsWith('*') ||
        trimmed.startsWith('import ') ||
        trimmed.startsWith('export ') ||
        trimmed.startsWith('part ') ||
        _exception.hasMatch(line) ||
        _exception.hasMatch(before) ||
        _developer.hasMatch(line) ||
        calls.any((call) => _developer.hasMatch(call) && call.endsWith('(')) ||
        _developer.hasMatch(before) && before.trimRight().endsWith(':')) {
      continue;
    }
    // "https://" is not a comment.
    final code = line.replaceFirst(RegExp(r'(?<!:)//.*$'), '');
    final text = [
      for (final match in _quoted.allMatches(code))
        if (_isText(match[0]!)) match[0]!.replaceAll(_filled, '…'),
      for (final match in _xml.allMatches(line)) match[1]!,
    ].join('\n');
    final what = {
      for (final MapEntry(:key, :value) in _words.entries)
        if (key.firstMatch(text) case final match?) '"${match[0]}": $value',
      if (_raw.hasMatch(code)) 'an error as it is: use troubleWords(error)',
    };
    if (what.isNotEmpty) {
      found.add('$path:${index + 1}  ${line.trim()}\n    ${what.join(', ')}');
    }
  }
  return found;
}

void main() {
  test('what a student reads is in plain words', () {
    final found = [
      for (final (folder, extension) in const [
        ('lib', '.dart'),
        ('android/app/src/main/kotlin', '.kt'),
        ('android/app/src/main/res/values', '.xml'),
        ('ios/Runner', '.swift'),
      ])
        if (Directory(folder).existsSync())
          for (final file
              in Directory(folder)
                  .listSync(recursive: true)
                  .whereType<File>()
                  .where((file) => file.path.endsWith(extension)))
            ...technicalWords(file.path, file.readAsLinesSync()),
    ]..sort();
    expect(
      found,
      isEmpty,
      reason:
          '\n${found.join('\n')}\n${found.length} texts. '
          'See lib/data/trouble.dart for the usual words.',
    );
  });

  test('the check sees the words, and leaves the rest alone', () {
    for (final wrong in [
      "'Your day couldn’t sync'",
      "'Not synced yet'",
      "'UCT returned an unexpected response.'",
      "'The service is unavailable.'",
      "'The connection timed out.'",
      "'UCT ended your session.'",
      "'Your Outlook connection has expired.'",
      "'Could not load (error 503).'",
      "'Please check your connection.'",
      "'Retry'",
      "'The timetable may be out of date.'",
      r"Text('$e')",
      'RidgeNote(error.toString())',
      '<string name="x">Not synced yet</string>',
      "'Pin to Today'",
      "'Arrange Today'",
      "'pins on Today'",
      "'See it on the Today tab'",
      "'Leaves at 07:10 SAST'",
      "'By UCT’s published timetable'",
      "'No longer available'",
      "'Connect Amathuba'",
      "'Still connected to Outlook'",
      "'No timed connection found'",
      "'2 past due'",
      "'Your mail appears here.'",
      "'Your phone did not save this.'",
      "'Ridge cannot open that file.'",
      "'You are all set!'",
      "'Ridge — your campus companion'",
    ]) {
      expect(technicalWords('x', [wrong]), hasLength(1), reason: wrong);
    }
    for (final fine in [
      "'UCT isn’t answering right now. Try again in a few minutes.'",
      "'Your UCT sign-in ended.'",
      "'Two study sessions this week'",
      "'The books you have returned'",
      "'3 requests at the library'",
      "'Feedback from your lecturer'",
      "'Student services'",
      "'Today’s last Jammie has gone'",
      "'Today is a public holiday'",
      "'Nothing left today'",
      "'They show up here when UCT publishes them.'",
      "'Check your connection and try again.'",
      "'2 overdue'",
      "'Your phone didn’t save this.'",
      "'Monday – Friday, 08:00 – 17:00'",
      r"'${year != other}: done now'",
      "'set-cookie'",
      "'uct.session.v1'",
      "throw const FormatException('Invalid response');",
      "detail: 'Not JSON at all',",
      "/// The server's response, parsed",
      "final x = 3; // sync later on",
      r"'${session.response}: done now'",
    ]) {
      expect(technicalWords('x', [fine]), isEmpty, reason: fine);
    }

    const wrong = "'Scan the QR token'";
    expect(
      technicalWords('x', ['// plain: that is what the desk calls it', wrong]),
      isEmpty,
    );
    expect(technicalWords('x', ['// plain:', wrong]), hasLength(1));
    expect(technicalWords('x', ['// plain: ok', wrong]), hasLength(1));
    expect(
      technicalWords('x', ['throw const FormatException(', wrong]),
      isEmpty,
    );
  });
}
