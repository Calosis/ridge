import '../transport/reach.dart';
import '../transport/request_log.dart';

/// How long one request to Amathuba took, for a build that looks for what is
/// slow (`RIDGE_LOG`). It names the feed, never an address, a course or a
/// number out of one.
class RequestTime {
  RequestTime(this.feed);

  /// For an address of Ridge's own making, where every word is Amathuba's:
  /// "le/#/#/dropbox/folders".
  RequestTime.of(String path)
    : feed = path
          .split('?')
          .first
          .replaceFirst('/d2l/api/', '')
          .split('/')
          .where((part) => part.isNotEmpty)
          .map((part) => RegExp(r'^[A-Za-z]+$').hasMatch(part) ? part : '#')
          .join('/');

  final String feed;
  final _clock = Stopwatch()..start();
  int _attempts = 0;
  int? _began;

  void asked() => _attempts++;

  /// The first of the answer is here. Until then Amathuba was thinking, or
  /// there was no way through.
  void began() => _began = _clock.elapsedMilliseconds;

  void ended(int status, int bytes) {
    Reach.instance.answered(_host, status);
    _say(
      '$status, began after ${_began}ms, ended after '
      '${_clock.elapsedMilliseconds}ms, $bytes bytes',
    );
  }

  void failed(Object error) {
    Reach.instance.failed(_host, error);
    _say('${error.runtimeType} after ${_clock.elapsedMilliseconds}ms');
  }

  /// One name for all of Amathuba's hosts.
  static const _host = 'amathuba.uct.ac.za';

  void _say(String what) =>
      logAnswer('request $feed', '$what, attempt $_attempts');
}
