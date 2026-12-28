import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/api/transport/reach.dart';
import 'package:ridge/api/transport/reading.dart';

/// Runs around every test file below this folder.
///
/// A read that breaks off is asked again after a pause. Tests have no network
/// that comes back, and a page under test would have to wait for it, so here it
/// is asked again once and at once. `buffered_request_test` has the real pauses.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  readPauses = const [Duration.zero];
  setUp(Connection.instance.forget);
  setUp(Reach.instance.forget);
  await testMain();
}
