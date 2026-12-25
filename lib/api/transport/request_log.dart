import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/scheduler.dart' show SchedulerBinding;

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

final _sinceStart = Stopwatch();

/// A step of the start is done, counted from [logStart]. [what] is a name from
/// the code, and [size] how much was read, never any of it.
void logStep(String what, {Duration? took, int? size}) {
  if (!requestLogging) return;

  // ignore: avoid_print
  print(
    'RIDGE start +${_sinceStart.elapsedMilliseconds}ms $what'
    '${took == null ? '' : ', took ${took.inMilliseconds}ms'}'
    '${size == null ? '' : ', ${size ~/ 1000}k'}',
  );
}

/// Counts from here, and tells which of the first frames came late.
void logStart() {
  if (!requestLogging) return;

  _sinceStart.start();
  logStep('main');
  int? first;
  void look(List<FrameTiming> timings) {
    for (final timing in timings) {
      final at = timing.timestampInMicroseconds(FramePhase.vsyncStart);
      final since = Duration(microseconds: at - (first ??= at));
      if (since > const Duration(seconds: 20)) {
        return SchedulerBinding.instance.removeTimingsCallback(look);
      }
      // How long something else kept the thread busy that draws.
      final waited = timing.vsyncOverhead.inMilliseconds;
      final build = timing.buildDuration.inMilliseconds;
      final raster = timing.rasterDuration.inMilliseconds;
      final late = waited >= 12 || build >= 12 || raster >= 12;
      if (since > Duration.zero && !late) continue;
      // ignore: avoid_print
      print(
        'RIDGE frame ${timing.frameNumber} +${since.inMilliseconds}ms: '
        'waited ${waited}ms, build ${build}ms, raster ${raster}ms',
      );
    }
  }

  SchedulerBinding.instance.addTimingsCallback(look);
}
