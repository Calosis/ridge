import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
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
  return IOClient(HttpClient()..idleTimeout = const Duration(seconds: 4));
}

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
      final answer = await read();
      Connection.instance._set(false);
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

  void _set(bool lost) {
    if (lost == _lost) return;

    _lost = lost;
    notifyListeners();
  }
}
