import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// A client whose connections are not kept long enough to die in its hands.
///
/// Dart takes any connection it still has open for the next request, without
/// looking whether it still works. Android closes them behind its back while
/// Ridge is in the background or the phone changes networks, and stops the
/// timer that would have thrown them away. A short one runs out before that.
///
/// Inside [http.runWithClient] it is the client of that zone, as it is.
http.Client keptBriefly() {
  final client = http.Client();
  if (client is! IOClient) return client;

  client.close();
  return _shortLived();
}

IOClient _shortLived() =>
    IOClient(HttpClient()..idleTimeout = const Duration(seconds: 4));

/// The same for a service that is mostly read, and one tap after another. A new
/// connection costs a student on campus about 0.4 seconds.
///
/// What is asked inside [readAgain], and so can be asked again, keeps its
/// connections between two taps, until Ridge goes to the background. Everything
/// else, above all what is sent once and never again, has connections of its
/// own that are only [keptBriefly].
http.Client keptBetweenTaps() {
  final client = http.Client();
  if (client is! IOClient) return client;

  client.close();
  return _KeptClient();
}

class _KeptClient extends http.BaseClient with WidgetsBindingObserver {
  static const _betweenTaps = Duration(seconds: 30);

  final _once = _shortLived();

  /// The connections for reading, and the client that sends over them.
  (HttpClient, IOClient)? _reading;
  bool _watching = false;
  bool _closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (_closed || Zone.current[_mayRepeat] != true || !_inUse) {
      return _once.send(request);
    }

    if (!_watching) {
      _watching = true;
      WidgetsBinding.instance.addObserver(this);
    }
    final reading = _reading ??= _open();
    try {
      return await reading.$2.send(request);
    } catch (error) {
      // Where one is dead the others mostly are too, and the next attempt must
      // not go through them one by one.
      if (identical(reading.$1, _reading?.$1) && brokeOff(error)) _letGo();
      rethrow;
    }
  }

  static (HttpClient, IOClient) _open() {
    final connections = HttpClient()..idleTimeout = _betweenTaps;
    return (connections, IOClient(connections));
  }

  static bool get _inUse => switch (WidgetsBinding.instance.lifecycleState) {
    null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
    _ => false,
  };

  /// Closes every connection that nobody is using, and the others when their
  /// answer is complete.
  void _letGo() {
    _reading?.$1.idleTimeout = const Duration(milliseconds: 1);
    _reading = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_inUse) _letGo();
  }

  @override
  void close() {
    _closed = true;
    if (_watching) WidgetsBinding.instance.removeObserver(this);
    _once.close();
    _reading?.$2.close();
    _reading = null;
  }
}

/// Marks the zone of a request that is asked again when it breaks off.
const _mayRepeat = #ridgeMayRepeat;

/// Pauses before a read that broke off is asked again. The first is none: most
/// of the time an old connection was gone, and a new one works. The others are
/// for a phone that has just been woken and has no network yet.
const usualReadPauses = [
  Duration.zero,
  Duration(milliseconds: 500),
  Duration(milliseconds: 1500),
];

/// Shorter in tests. See test/flutter_test_config.dart.
@visibleForTesting
List<Duration> readPauses = usualReadPauses;

/// Does [read], and does it again when the connection breaks off. Only for
/// what changes nothing, however often it is done.
///
/// [stopped] when nobody waits for it any more: the deadline has passed, or the
/// client was closed.
Future<T> readAgain<T>(
  Future<T> Function() read, {
  required bool Function() stopped,
  void Function(Object error)? onBroken,
}) async {
  for (var tried = 0; ; tried++) {
    try {
      final answer = await runZoned(read, zoneValues: {_mayRepeat: true});
      Connection.instance._answered();
      return answer;
    } catch (error) {
      if (!brokeOff(error) || stopped()) rethrow;
      if (tried == readPauses.length) {
        Connection.instance._set(true);
        rethrow;
      }
      onBroken?.call(error);
      final pause = readPauses[tried];
      if (pause > Duration.zero) await Future<void>.delayed(pause);
      if (stopped()) rethrow;
    }
  }
}

/// Whether there was no way through, as opposed to an answer nobody wanted.
bool brokeOff(Object error) => switch (error) {
  http.RequestAbortedException() => false,
  http.ClientException() || IOException() => true,
  DioException(:final type) =>
    type == DioExceptionType.connectionError ||
        type == DioExceptionType.connectionTimeout ||
        type == DioExceptionType.unknown,
  _ => false,
};

/// Whether requests get through at all, as far as Ridge's own ones can tell. It
/// needs no permission for that, and asks nothing itself.
///
/// Whatever is on screen and still waits for a newer answer listens to it, and
/// asks again when [lost] turns false.
class Connection extends ChangeNotifier {
  @visibleForTesting
  Connection();

  static final instance = Connection();

  /// The last request found no way through.
  bool get lost => _lost;
  bool _lost = false;

  /// When requests last got through again.
  DateTime? _backAt;

  /// Shorter than the 15 seconds after which Ridge asks UCT again by itself.
  static const _calm = Duration(seconds: 10);

  /// One service can be out of reach while others answer. Each of those answers
  /// would look like the way back, and everything that waits would ask again
  /// and find the same one silent, over and over. So the way back is good news
  /// only once in a while.
  void _answered() {
    if (!_lost) return;

    final now = clock.now();
    if (_backAt case final at?) {
      final since = now.difference(at);
      if (!since.isNegative && since < _calm) return;
    }
    _backAt = now;
    _set(false);
  }

  /// Between tests, which all share [instance].
  @visibleForTesting
  void forget() {
    _lost = false;
    _backAt = null;
  }

  void _set(bool lost) {
    if (lost == _lost) return;

    _lost = lost;
    notifyListeners();
  }
}
