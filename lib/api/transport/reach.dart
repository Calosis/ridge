import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import 'reading.dart';

/// What Ridge has seen of one host, from requests that somebody needed anyway.
/// Both are instants. [errorPage] when the last failure was their own word: an
/// error in place of what was asked for, and not silence.
typedef Sighting = ({DateTime? answered, DateTime? failed, bool errorPage});

/// Which services have answered since Ridge started, and which haven't. It asks
/// nothing itself, keeps nothing on the phone and knows only hosts and times.
class Reach extends ChangeNotifier {
  @visibleForTesting
  Reach();

  static final instance = Reach();

  final _answers = <String, DateTime>{};
  final _failures = <String, DateTime>{};
  final _errorPages = <String, DateTime>{};

  /// There was no way through at all, so it may be the phone.
  final _unreached = <String, DateTime>{};

  /// How near the answer of somebody else has to be to show that the phone had
  /// a connection.
  static const _near = Duration(minutes: 1);

  /// 401 or 404 is an answer: they are up. 502 is not.
  void answered(String host, int status) {
    if (status >= 500) {
      _errorPages[host] = clock.now();
    } else {
      _answers[host] = clock.now();
    }
    notifyListeners();
  }

  void failed(String host, Object error) {
    if (brokeOff(error)) {
      _unreached[host] = clock.now();
    } else if (error is TimeoutException) {
      _failures[host] = clock.now();
    } else {
      return;
    }
    notifyListeners();
  }

  /// Of every host for which [of] is true. A failure that may have been the
  /// phone's own is left out.
  Sighting sighting(bool Function(String host) of) {
    DateTime? newest(Iterable<DateTime> times) =>
        times.isEmpty ? null : times.reduce((a, b) => a.isAfter(b) ? a : b);
    final error = newest([
      for (final MapEntry(:key, :value) in _errorPages.entries)
        if (of(key)) value,
    ]);
    final failed = newest([
      ?error,
      for (final MapEntry(:key, :value) in _failures.entries)
        if (of(key)) value,
      for (final MapEntry(:key, :value) in _unreached.entries)
        if (of(key) && _throughNear(value, key)) value,
    ]);
    return (
      answered: newest([
        for (final MapEntry(:key, :value) in _answers.entries)
          if (of(key)) value,
      ]),
      failed: failed,
      errorPage: error != null && error == failed,
    );
  }

  bool _throughNear(DateTime time, String host) => _answers.entries.any(
    (answer) =>
        answer.key != host && answer.value.difference(time).abs() <= _near,
  );

  /// The last request found no way through, and nobody else has answered around
  /// then or since. So it is the phone, as far as anybody can tell.
  bool get phoneIsOffline {
    if (!Connection.instance.lost) return false;
    if (_unreached.isEmpty) return true;

    final MapEntry(key: host, value: time) = _unreached.entries.reduce(
      (a, b) => a.value.isAfter(b.value) ? a : b,
    );
    return !_throughNear(time, host) &&
        !_answers.values.any((answer) => answer.isAfter(time));
  }

  /// What the requests of a morning would have left behind, for tests.
  @visibleForTesting
  void seen({
    Map<String, DateTime> answered = const {},
    Map<String, DateTime> failed = const {},
    Map<String, DateTime> errorPages = const {},
  }) {
    _answers.addAll(answered);
    _failures.addAll(failed);
    _errorPages.addAll(errorPages);
    notifyListeners();
  }

  /// Between tests, which all share [instance].
  @visibleForTesting
  void forget() {
    _answers.clear();
    _failures.clear();
    _errorPages.clear();
    _unreached.clear();
  }
}
