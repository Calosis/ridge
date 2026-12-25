import 'amathuba_exception.dart';

typedef LearningReadKey = (String, String?);

typedef _CachedRead = ({Object value, Duration fetchedAt});

/// Keeps recent reads and coalesces requests for the same resource.
class AmathubaReadCache {
  static const _maxEntries = 96;

  final _clock = Stopwatch()..start();
  final _entries = <LearningReadKey, _CachedRead>{};
  final _inFlight = <LearningReadKey, Future<Object>>{};
  final _refused = <LearningReadKey, AmathubaException>{};

  /// With [refusalStays], what Amathuba does not allow once is not asked for
  /// again until the student signs in anew.
  Future<T> read<T extends Object>(
    LearningReadKey key, {
    required bool preferCached,
    bool refusalStays = false,
    required Future<T> Function() fetch,
    required Duration maxAge,
    required void Function() checkSession,
  }) async {
    if (_refused[key] case final refusal?) throw refusal;
    final inFlight = _inFlight[key];
    if (inFlight != null) {
      final value = await inFlight;
      checkSession();
      return value as T;
    }

    final cached = _entries[key];
    if (preferCached &&
        cached != null &&
        _clock.elapsed - cached.fetchedAt < maxAge) {
      // What is used stays. What nobody asks for makes room first.
      _entries.remove(key);
      _entries[key] = cached;
      return cached.value as T;
    }

    final pending = _inFlight[key] = Future<T>.sync(fetch);
    try {
      final value = await pending;
      checkSession();
      // Forgotten while it was on its way.
      if (!identical(_inFlight[key], pending)) return value;
      _entries.remove(key);
      _entries[key] = (value: value, fetchedAt: _clock.elapsed);
      if (_entries.length > _maxEntries) _entries.remove(_entries.keys.first);
      return value;
    } on AmathubaException catch (error) {
      if (refusalStays && error.trouble == Trouble.notAllowed) {
        checkSession();
        _refused[key] = error;
      }
      rethrow;
    } finally {
      if (identical(_inFlight[key], pending)) _inFlight.remove(key);
    }
  }

  /// The next read asks again, and does not share one that is on its way.
  void forget(LearningReadKey key) {
    _entries.remove(key);
    _inFlight.remove(key);
  }

  void clear() {
    _entries.clear();
    _inFlight.clear();
    _refused.clear();
  }
}
