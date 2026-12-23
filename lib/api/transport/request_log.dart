/// Switched on only for a build that looks for the cause of a failure:
/// `--dart-define=RIDGE_LOG=true`. No released Ridge contains it.
const requestLogging = bool.fromEnvironment('RIDGE_LOG');

/// Which service, how long and how it ended. Never a query, a header, a body or
/// the end of a path, because those can name a person.
void logRequest(String method, Uri uri, Duration time, String result) {
  if (!requestLogging) return;

  final place = uri.pathSegments.take(3).join('/');
  final said = result
      .replaceAll(RegExp(r'https?://\S+'), '<address>')
      .replaceAll(RegExp(r',?\s*uri\s*=.*$', dotAll: true), '');
  // ignore: avoid_print
  print('RIDGE $method ${uri.host}/$place ${time.inMilliseconds}ms $said');
}

/// The same for an answer that arrived and could not be used.
void logAnswer(String what, Object problem) {
  if (!requestLogging) return;

  final kind = problem is String ? problem : problem.runtimeType;
  // ignore: avoid_print
  print('RIDGE answer $what: $kind');
}
