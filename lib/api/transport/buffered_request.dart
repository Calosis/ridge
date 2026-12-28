import 'dart:async';

import 'package:http/http.dart' as http;

import 'field_log.dart';
import 'reach.dart';
import 'reading.dart';
import 'request_log.dart';

/// Reads the full response within one deadline, including the wait for headers.
/// Session clients handle redirects explicitly before sending credentials again.
///
/// A phone drops its connections while an app is in the background or changes
/// from Wi-Fi to mobile data, and the next request finds that out. Reading is
/// safe to repeat, so a GET that breaks off is asked again (see [readAgain]).
/// Anything that changes something is sent once and never again.
Future<http.Response> sendBufferedRequest(
  http.Client client,
  String method,
  Uri uri, {
  required Duration timeout,
  void Function(http.Request)? configure,
}) {
  final abort = Completer<void>();
  final started = Stopwatch()..start();

  Future<http.Response> send() {
    final request = http.AbortableRequest(
      method,
      uri,
      abortTrigger: abort.future,
    )..followRedirects = false;
    configure?.call(request);
    return client.send(request).then(http.Response.fromStream);
  }

  final answer = method == 'GET'
      ? readAgain(
          send,
          stopped: () => abort.isCompleted,
          onBroken: (error) =>
              logRequest(method, uri, started.elapsed, 'again after $error'),
        )
      : send();
  return answer
      .timeout(
        timeout,
        onTimeout: () {
          abort.complete();
          throw TimeoutException('HTTP request deadline exceeded', timeout);
        },
      )
      .then(
        (response) {
          logRequest(method, uri, started.elapsed, '${response.statusCode}');
          logFields(uri, response);
          Reach.instance.answered(uri.host, response.statusCode);
          return response;
        },
        onError: (Object error, StackTrace stack) {
          logRequest(method, uri, started.elapsed, '$error');
          Reach.instance.failed(uri.host, error);
          Error.throwWithStackTrace(error, stack);
        },
      );
}
