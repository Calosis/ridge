import 'dart:convert';

import 'package:http/http.dart' as http;

import 'request_log.dart';

/// Which fields the answers about the student have, to find out where UCT
/// writes the PeopleSoft ID. Only in a build with `RIDGE_LOG`, and then only
/// names of fields and the form of their values: "EMPLID: 7 digits #1", never a
/// value, a name or an address. The same number has the same mark everywhere,
/// so that two answers can be compared without showing it.
void logFields(Uri uri, http.Response response) {
  if (!requestLogging) return;

  final path = uri.path;
  final name = switch (uri.host) {
    'uct.ombiel.co.uk' => switch (path) {
      '/campusm/sso/state' => 'session',
      '/cmauth/almaprimo/token' => 'library sign-in',
      _ when path.startsWith('/campusm/startupmep/') => 'startup',
      _ when path.startsWith('/c/') => 'fees',
      _ when path.endsWith('/grades/getTerms') => 'terms',
      _ when path.endsWith('/grades/getGrades') => 'results',
      _ when path.startsWith('/campusm/sso/calendars/') => 'calendars',
      _ when path.startsWith('/campusm/sso/cal2/') => 'timetable',
      _ => null,
    },
    'examtimetable.uct.ac.za' => 'exams',
    'graph.microsoft.com' when path == '/v1.0/me' => 'mail',
    _ when path.startsWith('/primaws/suprimaLogin') => 'library way in',
    _ when path.contains('/loginJwtCache/') => 'library sign-in',
    _ when path.startsWith('/primaws/rest/priv/myaccount') => 'library',
    _ => null,
  };
  if (name == null) return;

  final way = '$name ${response.request?.method ?? ''}'.trim();
  try {
    logFieldsOf(
      way,
      {
        'location': ?response.headers['location'],
        'body': utf8.decode(response.bodyBytes, allowMalformed: true),
      },
      // The catalogue of every service UCT has.
      onlyTelling: name == 'startup',
    );
  } on Object catch (error) {
    // Looking must never break what is looked at.
    logAnswer(way, error);
  }
}

/// Sees the answer about the owner of the mailbox, because the mail client does
/// not send through [logFields]. Only for a build with `RIDGE_LOG`.
///
/// It then asks the same address for the two places where a university can keep
/// its own number for someone. Microsoft sends those only when they are named.
/// The permission is the one the mail has, and a refusal changes nothing.
class MailFieldLog extends http.BaseClient {
  MailFieldLog(this._client);

  final http.Client _client;

  static const _more = ['employeeId', 'onPremisesExtensionAttributes'];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final started = Stopwatch()..start();
    final answer = await http.Response.fromStream(await _client.send(request));
    logRequest(
      request.method,
      request.url,
      started.elapsed,
      '${answer.statusCode}',
    );
    logFields(request.url, answer);
    if (answer.statusCode == 200) await _askMore(request);
    return http.StreamedResponse(
      Stream.value(answer.bodyBytes),
      answer.statusCode,
      headers: answer.headers,
      request: request,
    );
  }

  Future<void> _askMore(http.BaseRequest request) async {
    final uri = request.url;
    if (request.method != 'GET' ||
        uri.origin != 'https://graph.microsoft.com' ||
        uri.path != '/v1.0/me') {
      return;
    }
    for (final field in _more) {
      // One at a time: a refused one must not take the other with it.
      final name = 'mail $field';
      try {
        final more =
            http.Request(
                'GET',
                uri.replace(queryParameters: {r'$select': field}),
              )
              ..followRedirects = false
              ..headers.addAll(request.headers);
        final answer = await _client
            .send(more)
            .then(http.Response.fromStream)
            .timeout(const Duration(seconds: 15));
        if (answer.statusCode == 200) {
          logFieldsOf(name, utf8.decode(answer.bodyBytes));
        } else {
          logAnswer(name, 'status ${answer.statusCode}');
        }
      } on Object catch (error) {
        logAnswer(name, error);
      }
    }
  }

  @override
  void close() => _client.close();
}

/// The same for an [answer] that is decoded already.
void logFieldsOf(String name, Object? answer, {bool onlyTelling = false}) {
  if (!requestLogging) return;

  for (final line in describeFields(answer, onlyTelling: onlyTelling)) {
    // ignore: avoid_print
    print('RIDGE field $name: $line');
  }
}

/// One line for every field in [answer]. With [onlyTelling], those whose name
/// or value could have to do with who the student is.
List<String> describeFields(
  Object? answer, {
  bool onlyTelling = false,
  Map<String, int>? marks,
}) {
  final look = _Look(marks ?? _marks);
  look.at('', answer);
  final lines = [
    for (final MapEntry(key: name, value: forms) in look.found.entries)
      if (!onlyTelling ||
          _telling.hasMatch(name.split('.').last) ||
          forms.any((form) => form.contains('student number')))
        '${name.isEmpty ? 'all of it' : name}: ${forms.take(6).join(' or ')}',
  ];
  return lines.length <= _most
      ? lines
      : [...lines.take(_most), 'and ${lines.length - _most} more fields'];
}

const _most = 120;

/// Numbers seen in this run. The marks go into the log, the numbers do not.
final _marks = <String, int>{};

/// Words in people's names seen in this run, which never go into the log.
final _names = <String>{};

final _telling = RegExp(
  r'empl|people|campus_?id|student_?(id|n)|person|user|login|ident',
  caseSensitive: false,
);

class _Look {
  _Look(this.marks);

  final Map<String, int> marks;
  final found = <String, Set<String>>{};

  void _add(String path, String form) => (found[path] ??= {}).add(form);

  void at(String path, Object? value) {
    String under(Object? key) => path.isEmpty ? '$key' : '$path.$key';
    switch (value) {
      case Map():
        if (value.isEmpty) _add(path, 'no fields');
        for (final MapEntry(:key, :value) in value.entries) {
          if (value is String && '$key'.toLowerCase().contains('name')) {
            _names.addAll(_words(value).where((word) => word.length > 2));
          }
        }
        for (final MapEntry(:key, :value) in value.entries) {
          at(under(_name('$key')), value);
        }
      case List():
        _add(path, '${value.length} in the list');
        for (final item in value) {
          at('$path[]', item);
        }
      case String():
        _text(path, value.trim());
      case num():
        _add(path, _form('$value'));
      case bool():
        _add(path, 'yes or no');
      case null:
        _add(path, 'null');
      default:
        _add(path, 'something else');
    }
  }

  static Iterable<String> _words(String text) =>
      text.toLowerCase().split(RegExp(r'[^a-z]+'));

  /// The name of a field. One that is a value itself is described instead.
  String _name(String key) =>
      RegExp(r'^[A-Za-z_@$][\w@$.:\- ]{0,40}$').hasMatch(key) &&
          !RegExp(r'\d{4}|@.*\.').hasMatch(key) &&
          !RegExp(r'^[A-Za-z]{6}\d{3}$').hasMatch(key) &&
          !_words(key).any(_names.contains)
      ? key
      : '<${_form(key)}>';

  void _text(String path, String text) {
    if (text.startsWith('{') || text.startsWith('[') || text == 'null') {
      try {
        return at(path, jsonDecode(text));
      } on FormatException {
        // Text after all.
      }
    }
    if (_token(text) case final claims?) return at('$path(token)', claims);
    if (text.startsWith('<') || text.contains('</')) return _page(path, text);

    final link = text.startsWith(RegExp('https?://|/'))
        ? Uri.tryParse(text)
        : null;
    if (link == null || !link.hasQuery) return _add(path, _form(text));
    _add(path, 'link');
    for (final MapEntry(:key, :value) in link.queryParametersAll.entries) {
      for (final one in value) {
        at('$path?${_name(key)}', one);
      }
    }
  }

  /// What a signed token says about its owner. Null when it is no token.
  static Object? _token(String text) {
    final parts = text.replaceAll('"', '').split('.');
    if (parts.length != 3 || parts.first.length < 10) return null;
    try {
      return jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
    } on FormatException {
      return null;
    }
  }

  void _page(String path, String source) {
    _add(path, 'page');
    for (final match in RegExp(
      r'''\s(data-[\w-]+|name|id)\s*=\s*["']([^"']*)["']''',
    ).allMatches(source)) {
      final (name, value) = (match[1]!, match[2]!);
      if (name.startsWith('data-')) {
        _add('$path $name', _form(value));
      } else if (_telling.firstMatch(value)?[0] case final word?) {
        // Not the whole id, which can end in whose it is.
        _add('$path field', word.toLowerCase());
      }
    }

    final plain = source.replaceAll(RegExp('<[^>]*>'), ' ');
    for (final text in {source, plain}) {
      for (final match in _label.allMatches(text)) {
        final label = match[1]!.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
        _add('$path says "$label"', _form(match[2] ?? ''));
      }
    }
    for (final match in RegExp(
      r'(?<![\w.])(\d{7,8}|[A-Za-z]{6}\d{3})(?![\w.])',
    ).allMatches(plain)) {
      _add('$path somewhere', _form(match[1]!));
    }
  }

  static final _label = RegExp(
    r'''(empl[\s_-]*id|people\s*soft[\s_-]*(?:id|number|no)|campus[\s_-]*id|'''
    r'''student[\s_-]*(?:id|number|no)|person[\s_-]*id)\b'''
    r'''["'\s:=>&;.#]{0,12}(\w{1,20})?''',
    caseSensitive: false,
  );

  String _form(String value) {
    final text = value.trim();
    String marked(String form) =>
        '$form #${marks.putIfAbsent(text.toUpperCase(), () => marks.length + 1)}';

    if (text.isEmpty) return 'empty';
    if (RegExp(r'^\d+$').hasMatch(text)) {
      final form = '${text.length} digits';
      return text.length < 5 || text.length > 13 ? form : marked(form);
    }
    if (RegExp(r'^[A-Za-z]{6}\d{3}$').hasMatch(text)) {
      return marked('student number');
    }
    if (text.contains('@') && !text.contains(' ')) {
      return 'address of ${_form(text.split('@').first)}';
    }
    if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(text)) return 'date';
    if (RegExp(r'^(?=.*\d)[A-Za-z\d_-]{2,16}$').hasMatch(text)) {
      final digits = RegExp(r'\d').allMatches(text).length;
      return '$digits digits and ${text.length - digits} others';
    }
    return 'text';
  }
}
