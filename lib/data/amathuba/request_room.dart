import 'dart:async';

/// Keeps it to about four requests at once.
///
/// What a page waits for goes ahead. What only fills in a detail takes the
/// room that is left, so it never slows the rest down.
class RequestRoom {
  static const size = 4;

  int _taken = 0;
  final _waiting = <Completer<void>>[];

  /// Goes ahead, whatever else is on its way. [requests] is how many [ask]
  /// makes at the same time.
  Future<T> first<T>(Future<T> Function() ask, {int requests = 1}) async {
    _taken += requests;
    try {
      return await ask();
    } finally {
      _taken -= requests;
      for (var free = size - _taken; free > 0 && _waiting.isNotEmpty; free--) {
        _waiting.removeAt(0).complete();
      }
    }
  }

  /// Waits its turn.
  Future<T> later<T>(Future<T> Function() ask) async {
    while (_taken >= size) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    return first(ask);
  }
}
