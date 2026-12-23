import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../data/amathuba/address_shape.dart';
import '../../data/amathuba/amathuba_exception.dart';
import '../../data/amathuba/course_address.dart';
import '../../data/picture_type.dart';
import '../transport/public_file_reader.dart';
import '../transport/request_log.dart';
import 'amathuba_web_files.dart';
import 'told_read.dart';

/// Something that stood in the text of a course. [type] is what the bytes are
/// for a picture, and what Amathuba says for anything else.
typedef CourseFile = ({Uint8List bytes, String type});

/// Ways to ask Amathuba for what only its own students may see.
enum _Way {
  /// The address itself, with the sign-in Ridge reads everything else with.
  token('token'),

  /// The sign-in the student made on Amathuba's own pages in Ridge.
  web('web sign-in');

  const _Way(this.name);
  final String name;
}

/// How one way ended. Null [file] when it did not bring anything, and then
/// [refused] when it will not for its neighbours either.
typedef _Ending = ({
  CourseFile? file,
  bool refused,
  Trouble? trouble,
  String said,
});

/// The pictures and files that stand in what a lecturer or a student wrote.
///
/// Amathuba gives them only to someone who is signed in, and not every place
/// takes the same sign-in. So the first of a kind finds out what works, and
/// the others go straight there. The sign-in never leaves Amathuba's own host,
/// and pictures from other sites are read like a stranger would.
///
/// Everything here is in memory only, and gone once the student disconnects.
class CourseFiles extends ChangeNotifier {
  CourseFiles({
    required this._send,
    required this._webAllowed,
    PublicFileReader? public,
    AmathubaWebFiles Function()? web,
  }) : _publicReader = public,
       _openWeb = web ?? HiddenAmathubaPage.new;

  /// Asks one address of Amathuba with the token, and follows nothing.
  final Future<http.StreamedResponse> Function(Uri address) _send;

  final AmathubaWebFiles Function() _openWeb;

  /// Whether the browser's sign-in to Amathuba is this student's.
  final bool Function() _webAllowed;
  PublicFileReader? _publicReader;
  PublicFileReader get _public => _publicReader ??= PublicFileReader();

  static const _pictureLimit = 12 * 1024 * 1024;
  static const _fileLimit = 50 * 1024 * 1024;
  static const _keptLimit = 24 * 1024 * 1024;
  static const _patience = Duration(seconds: 30);

  final _kept = <String, CourseFile>{};
  final _coming = <(String, bool), Future<CourseFile>>{};
  final _refused = <(CourseAddressKind, _Way)>{};
  final _finding = <CourseAddressKind, Future<void>>{};
  final _found = <CourseAddressKind>{};
  final _lookUps = <Uri, Future<CourseAddress?> Function()>{};
  final _readers = <Object>{};
  AmathubaWebFiles? _web;
  var _run = 0;

  /// Whether Amathuba's own pages know the student: null until one of its
  /// answers said so.
  bool? _webSignedIn;

  /// [reader] shows a text. The hidden page is open only while one does.
  void hold(Object reader) {
    // The student may have signed in on Amathuba's page in the meantime.
    if (_readers.isEmpty && _webSignedIn == false) _webSignedIn = null;
    _readers.add(reader);
  }

  void release(Object reader) {
    if (_readers.remove(reader) && _readers.isEmpty) closeWeb();
  }

  /// Whatever did not load is asked for once more by those who listen, because
  /// what stopped one picture has stopped its neighbours too.
  void askAgain({bool signedIn = false}) {
    if (signedIn) {
      _webSignedIn = true;
    } else if (_webSignedIn == false) {
      _webSignedIn = null;
    }
    notifyListeners();
  }

  /// Counts the accounts. What came for another one is not shown.
  int get account => _run;

  /// Leaves nothing behind. The account is another one, or none.
  void forget() {
    _run++;
    _kept.clear();
    _coming.clear();
    _refused.clear();
    _finding.clear();
    _found.clear();
    _lookUps.clear();
    _webSignedIn = null;
    closeWeb();
    notifyListeners();
  }

  /// Closes the hidden page. The next picture that needs one opens another.
  void closeWeb() {
    _web?.close();
    _web = null;
  }

  /// [lasting] knows where the picture is kept that a text still looks for at
  /// the [temporary] address, or null. It is asked when the picture is.
  void lookFor(Uri temporary, Future<CourseAddress?> Function() lasting) =>
      _lookUps[temporary] = lasting;

  Future<CourseAddress?> _lasting(Uri temporary) async {
    const what = 'picture temporary file, lasting address';
    final lookUp = _lookUps[temporary];
    if (lookUp == null) return null;
    try {
      final found = await lookUp();
      logAnswer(what, found?.kind.name ?? 'none');
      return found;
    } on AmathubaException catch (error) {
      logAnswer(what, causeForLog(error));
      // Later there may be one, so nobody can say yet that it is gone.
      if (error.trouble.passes || error.signInRequired) rethrow;
      return null;
    }
  }

  /// The picture at [source], as it stands in the text.
  Future<CourseFile> picture(String source) => _once(source, picture: true);

  /// A file that a text links to.
  Future<CourseFile> file(String source) => _once(source, picture: false);

  Future<CourseFile> _once(String source, {required bool picture}) {
    if (_kept.remove(source) case final kept?) {
      _kept[source] = kept;
      return Future.value(kept);
    }
    final key = (source, picture), run = _run;
    final address = CourseAddress(source);
    if (!_coming.containsKey(key) &&
        const {
          CourseAddressKind.page,
          CourseAddressKind.none,
        }.contains(address.kind)) {
      logAnswer('address', addressShape(source));
    }
    return _coming[key] ??= _load(address, picture, run)
        .then((file) {
          _check(run);
          if (picture) _keep(source, file);
          return file;
        })
        .whenComplete(() {
          if (run == _run) _coming.remove(key);
        });
  }

  void _keep(String source, CourseFile file) {
    if (file.bytes.length > _keptLimit ~/ 2) return;
    _kept[source] = file;
    var total = _kept.values.fold(0, (sum, one) => sum + one.bytes.length);
    while (total > _keptLimit) {
      total -= _kept.remove(_kept.keys.first)!.bytes.length;
    }
  }

  void _check(int run) {
    if (run != _run) throw const AmathubaException.of(Trouble.superseded);
  }

  Future<CourseFile> _load(CourseAddress address, bool picture, int run) async {
    final kind = address.kind;
    if (kind == CourseAddressKind.embedded) {
      final bytes = address.embedded;
      final ending = bytes == null
          ? _nothing('unreadable')
          : _look(bytes, 'image/*', picture: true);
      return _result(kind, null, ending, picture);
    }
    if (kind == CourseAddressKind.tempFile) {
      final lasting = await _lasting(address.uri!);
      _check(run);
      if (lasting != null) return _load(lasting, picture, run);
    }
    if (kind == CourseAddressKind.web || kind == CourseAddressKind.page) {
      final _Ending ending;
      try {
        ending = await _fromPublic(address.uri!, picture);
      } on Exception catch (error) {
        logAnswer(_line(kind, null, picture), _problem(error));
        throw AmathubaException.of(
          troubleOf(error),
          message: kind == CourseAddressKind.web
              ? 'The site it is on isn’t answering right now.'
              : null,
        );
      }
      return _result(kind, null, ending, picture);
    }
    if (!kind.needsSignIn) {
      logAnswer(_line(kind, null, picture), 'nothing to ask');
      throw const AmathubaException('This text came without it.');
    }

    // One finds out for all of its kind.
    while (_finding[kind] != null) {
      await _finding[kind];
      _check(run);
    }
    if (_found.contains(kind)) return _ask(address, picture, run);
    final found = Completer<void>();
    _finding[kind] = found.future;
    try {
      return await _ask(address, picture, run);
    } finally {
      if (run == _run) unawaited(_finding.remove(kind));
      found.complete();
    }
  }

  Iterable<_Way> _ways(CourseAddressKind kind) => [
    _Way.token,
    // Nobody has to sign in once more for what was only kept for a moment.
    if (kind != CourseAddressKind.api && kind != CourseAddressKind.tempFile)
      _Way.web,
  ].where((way) => !_refused.contains((kind, way)));

  Future<CourseFile> _ask(CourseAddress address, bool picture, int run) async {
    final kind = address.kind;
    var last = _nothing('no way left', trouble: Trouble.notAllowed);
    for (final way in _ways(kind).toList()) {
      try {
        last = switch (way) {
          _Way.token => await _withToken(address.uri!, picture, run),
          _Way.web => await _withWebSignIn(address.uri!, picture, run),
        };
      } on Exception catch (error) {
        _check(run);
        logAnswer(_line(kind, way, picture), _problem(error));
        if (error is AmathubaException) rethrow;
        throw AmathubaException.of(troubleOf(error));
      }
      _check(run);
      logAnswer(_line(kind, way, picture), last.said);
      if (last.file case final file?) {
        _found.add(kind);
        return file;
      }
      if (!last.refused) break;
      if (way == _Way.token) _refused.add((kind, way));
    }
    throw _refusal(last, kind, picture);
  }

  CourseFile _result(
    CourseAddressKind kind,
    _Way? way,
    _Ending ending,
    bool picture,
  ) {
    logAnswer(_line(kind, way, picture), ending.said);
    return ending.file ?? (throw _refusal(ending, kind, picture));
  }

  /// The words that stand behind "This picture didn't load."
  static AmathubaException _refusal(
    _Ending ending,
    CourseAddressKind kind,
    bool picture,
  ) {
    final trouble = switch (ending.trouble ?? Trouble.changed) {
      // What was put there for a moment does not come back.
      Trouble.notAllowed ||
      Trouble.signIn ||
      Trouble.changed when kind == CourseAddressKind.tempFile => Trouble.gone,
      // A stranger is told the same about what is only not for strangers.
      Trouble.gone when !kind.needsSignIn => null,
      final trouble => trouble,
    };
    final who = kind == CourseAddressKind.web
        ? 'The site it is on'
        : 'Amathuba';
    final words = switch (trouble) {
      null => 'It isn’t where this text says it is.',
      Trouble.gone => 'It is no longer on Amathuba.',
      Trouble.signIn => 'Amathuba may want you to sign in again for it.',
      Trouble.noAnswer => '$who isn’t answering right now.',
      Trouble.notAllowed => '$who doesn’t share it with Ridge.',
      Trouble.changed => 'Ridge can’t read what is there.',
      Trouble.other =>
        picture ? 'It is too big to show here.' : 'It is too big for Ridge.',
      _ => null,
    };
    // Without a kind of trouble, a page knows that asking again is no use.
    return trouble == null || trouble == Trouble.other
        ? AmathubaException(words!, detail: ending.said)
        : AmathubaException.of(trouble, message: words, detail: ending.said);
  }

  static String _line(CourseAddressKind kind, _Way? way, bool picture) =>
      ['${picture ? 'picture' : 'file'} ${kind.name}', ?way?.name].join(', ');

  static Object _problem(Object error) =>
      error is AmathubaException ? 'trouble ${error.trouble.name}' : error;

  static _Ending _nothing(
    String said, {
    Trouble trouble = Trouble.changed,
    bool refused = false,
  }) => (file: null, refused: refused, trouble: trouble, said: said);

  /// Whether [bytes] are what was asked for.
  static _Ending _look(Uint8List bytes, String type, {required bool picture}) {
    if (isStandIn(bytes)) return _nothing('200 stand-in', refused: true);
    final kind = pictureTypeOf(bytes);
    final said = type.split(';').first.trim().toLowerCase();
    final page = said == 'text/html';
    if (picture ? kind == null : page || bytes.isEmpty) {
      return _nothing('200 ${page ? 'page' : 'something else'}', refused: page);
    }
    return (
      file: (bytes: bytes, type: kind ?? said),
      refused: false,
      trouble: null,
      said: '200 ${kind ?? 'file'}',
    );
  }

  static _Ending _bad(int status) => switch (status) {
    404 || 410 => _nothing('$status', trouble: Trouble.gone),
    429 => _nothing('$status', trouble: Trouble.busy),
    401 ||
    403 => _nothing('$status', trouble: Trouble.notAllowed, refused: true),
    _ => _nothing('$status', trouble: Trouble.noAnswer),
  };

  Future<_Ending> _fromPublic(Uri address, bool picture) async {
    try {
      final answer = await _public.read(
        address,
        maxBytes: picture ? _pictureLimit : _fileLimit,
        accept: picture ? 'image/*' : '*/*',
      );
      return answer.statusCode == 200
          ? _look(
              answer.bodyBytes,
              answer.headers['content-type'] ?? '',
              picture: picture,
            )
          : _bad(answer.statusCode);
    } on FileTooBig {
      return _nothing('too big', trouble: Trouble.other);
    } on AddressRefused {
      return _nothing('address refused', trouble: Trouble.notAllowed);
    }
  }

  /// Goes from address to address by hand. The token is only sent by [_send],
  /// to Amathuba, and only after the address was looked at again.
  Future<_Ending> _withToken(Uri from, bool picture, int run) async {
    var address = from;
    for (var hop = 0; hop < 5; hop++) {
      if (CourseAddress.isAmathuba(address)) {
        if (CourseAddress.isSignIn(address)) {
          return _nothing(
            'sign-in page',
            trouble: Trouble.signIn,
            refused: true,
          );
        }
        if (!CourseAddress.allows(address)) break;
      } else {
        // Amathuba keeps some files elsewhere, under an address that is a key.
        return _fromPublic(address, picture);
      }

      final answer = await _send(address);
      _check(run);
      final location = answer.headers['location'];
      if (leadsOn(answer.statusCode) && location != null) {
        await answer.stream.listen((_) {}).cancel();
        address = address.resolve(location);
        if (_errorPage(address) case final ending?) return ending;
        continue;
      }
      try {
        final bytes = await bodyOf(
          answer,
          picture ? _pictureLimit : _fileLimit,
          patience: _patience,
          stopped: () => run != _run,
        );
        return answer.statusCode == 200
            ? _look(
                bytes,
                answer.headers['content-type'] ?? '',
                picture: picture,
              )
            : _bad(answer.statusCode);
      } on FileTooBig {
        return _nothing('too big', trouble: Trouble.other);
      }
    }
    return _nothing('address refused', trouble: Trouble.notAllowed);
  }

  /// Amathuba answers what it cannot give with a page about the error.
  static _Ending? _errorPage(Uri address) {
    if (!address.path.startsWith('/d2l/error')) return null;
    final gone = address.path.contains('404');
    return _nothing(
      gone ? 'error page 404' : 'error page',
      trouble: gone ? Trouble.gone : Trouble.notAllowed,
      refused: !gone,
    );
  }

  Future<_Ending> _withWebSignIn(Uri address, bool picture, int run) async {
    if (_webSignedIn == false) {
      return _nothing('not asked, no sign-in', trouble: Trouble.signIn);
    }
    if (_readers.isEmpty) throw const AmathubaException.of(Trouble.superseded);
    if (!_webAllowed()) {
      return _nothing('not asked, not certain whose', trouble: Trouble.signIn);
    }

    final web = _web ??= _openWeb();
    final AmathubaWebAnswer answer;
    try {
      answer = await web.read(
        address,
        // The page hands it over as text, which takes more room on the way.
        maxBytes: picture ? _pictureLimit : _fileLimit ~/ 2,
      );
    } on Exception {
      // Not left as it is for the next one.
      if (identical(web, _web)) closeWeb();
      rethrow;
    }
    _check(run);

    final ended = answer.ended;
    if (ended == null) {
      return _nothing('no answer or another site', trouble: Trouble.noAnswer);
    }
    if (CourseAddress.isSignIn(ended)) {
      _webSignedIn = false;
      return _nothing('sign-in page', trouble: Trouble.signIn);
    }
    if (!CourseAddress.allows(ended)) {
      return _nothing('address refused', trouble: Trouble.notAllowed);
    }
    if (_errorPage(ended) case final ending?) return ending;
    if (answer.tooBig) return _nothing('too big', trouble: Trouble.other);
    if (answer.status != 200) return _bad(answer.status);

    final body = answer.body ?? Uint8List(0);
    if (isStandIn(body)) {
      // The same empty picture stands for one that was taken away and for a
      // student Amathuba does not know.
      return _nothing(
        '200 stand-in',
        trouble: _webSignedIn == true ? Trouble.gone : Trouble.signIn,
      );
    }
    final ending = _look(body, answer.type, picture: picture);
    if (ending.file != null) _webSignedIn = true;
    return ending;
  }
}
