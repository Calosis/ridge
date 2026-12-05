import 'dart:async';

import 'package:http/http.dart' as http;

/// Reads the full response within one deadline, including the wait for headers.
/// Session clients handle redirects explicitly before sending credentials again.
Future<http.Response> sendBufferedRequest(
  http.Client client,
  String method,
  Uri uri, {
  required Duration timeout,
  void Function(http.Request)? configure,
}) {
  final abort = Completer<void>();
  final request = http.AbortableRequest(method, uri, abortTrigger: abort.future)
    ..followRedirects = false;
  configure?.call(request);

  return client
      .send(request)
      .then(http.Response.fromStream)
      .timeout(
        timeout,
        onTimeout: () {
          abort.complete();
          throw TimeoutException('HTTP request deadline exceeded', timeout);
        },
      );
}
