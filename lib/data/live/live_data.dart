import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../api/transport/public_http_client.dart';
import '../../api/transport/reading.dart';
import '../../api/transport/request_log.dart';
import 'live_source.dart';
import 'live_state.dart';
import 'live_storage.dart';

/// Reads official sources while the app runs, and remembers what they said.
///
/// It asks only when a page is opened and its copy is no longer current, one
/// request at a time per source, with "has this changed?" where the server
/// supports that. Requests carry nothing about the student and no cookies.
class LiveData {
  LiveData({
    http.Client? client,
    LiveStorage? storage,
    this._now = DateTime.now,
  }) : _http = PublicHttpClient(client: client),
       _storage = storage ?? LiveStorage.files() {
    Connection.instance.addListener(_connection);
  }

  final PublicHttpClient _http;
  final LiveStorage _storage;
  final DateTime Function() _now;
  final _feeds = <String, LiveFeed>{};
  final _hosts = <String, DateTime>{};
  final _waiting = <Completer<void>>[];
  int _running = 0;
  bool _disposed = false;

  static const _together = 3;
  static final _validId = RegExp(r'^[a-z0-9][a-z0-9._-]{0,99}$');

  /// The one feed for [source]. The same id always gives the same feed.
  LiveFeed<T> feed<T extends Object>(LiveSource<T> source) {
    if (_feeds[source.id] case final LiveFeed<T> feed) return feed;

    if (!_validId.hasMatch(source.id) || source.id.contains('..')) {
      throw ArgumentError.value(source.id, 'id', 'Not a valid source id');
    }
    if (_feeds.containsKey(source.id)) {
      throw ArgumentError.value(source.id, 'id', 'Used by another source');
    }
    final feed = LiveFeed<T>._(this, source);
    _feeds[source.id] = feed;
    return feed;
  }

  Future<PublicReply> _fetch(LiveSource source, SavedReply? before) async {
    await _turn(source);
    try {
      return await _http.fetch(
        source.uri,
        allows: source.allows,
        timeout: before != null && source.timeout > LiveSource.timeoutWithCopy
            ? LiveSource.timeoutWithCopy
            : source.timeout,
        askTwice: source.crawlDelay == Duration.zero,
        maxBytes: source.maxBytes,
        headers: {
          'User-Agent': 'Mozilla/5.0 (compatible; CampusReader/1.0)',
          'Accept': 'text/html,application/json;q=0.9,*/*;q=0.8',
          'Accept-Language': 'en-ZA,en;q=0.8',
          'If-None-Match': ?before?.etag,
          'If-Modified-Since': ?before?.modified,
        },
      );
    } finally {
      _done();
    }
  }

  /// Waits until fewer than [_together] requests are open and the host's own
  /// robots.txt allows the next one.
  Future<void> _turn(LiveSource source) async {
    if (_running >= _together) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    } else {
      _running++;
    }
    if (source.crawlDelay == Duration.zero) return;

    final host = source.uri.host;
    final now = _now();
    final next = _hosts[host];
    final start = next == null || next.isBefore(now) ? now : next;
    _hosts[host] = start.add(source.crawlDelay);
    if (start.isAfter(now)) await Future<void>.delayed(start.difference(now));
  }

  void _done() {
    if (_waiting.isEmpty) {
      _running--;
    } else {
      _waiting.removeAt(0).complete();
    }
  }

  /// Whatever is on screen and could not be read before.
  void _connection() {
    if (Connection.instance.lost) return;
    for (final feed in _feeds.values.toList()) {
      feed._backOnline();
    }
  }

  void dispose() {
    _disposed = true;
    Connection.instance.removeListener(_connection);
    _http.close();
    for (final feed in _feeds.values) {
      feed.dispose();
    }
  }
}

/// One source, as it stands. Listen to it, or put it in a `LiveBuilder`.
class LiveFeed<T extends Object> extends ChangeNotifier
    implements ValueListenable<LiveState<T>> {
  LiveFeed._(this._data, this.source);

  final LiveData _data;
  final LiveSource<T> source;
  LiveState<T> _value = LiveWaiting<T>();
  SavedReply? _saved;
  Future<void>? _restoring;
  Future<void>? _checking;
  DateTime? _failedAt;

  /// Attempts in a row that failed.
  int _failures = 0;

  /// How many pages in view show this.
  int _shown = 0;
  Timer? _again;

  /// Before it asks again by itself, longer every time.
  static const _pauses = [
    Duration(seconds: 15),
    Duration(minutes: 1),
    Duration(minutes: 3),
    Duration(minutes: 10),
  ];

  Duration get _pause => _problem?.trouble.passes ?? true
      ? _pauses[(_failures - 1).clamp(0, _pauses.length - 1)]
      : _pauses.last;

  LiveProblem? get _problem => switch (_value) {
    LiveCopy(:final problem) => problem,
    LiveMissing(:final problem) => problem,
    LiveWaiting() => null,
  };

  /// A page over this size is parsed in another isolate.
  static const _parseHere = 16 * 1024;

  @override
  LiveState<T> get value => _value;

  void _show(LiveState<T> value) {
    if (_data._disposed) return;
    _value = value;
    notifyListeners();
  }

  /// Call it when this comes on screen with Ridge in the foreground, and
  /// [hidden] when either ends. In between, what failed is tried again.
  void shown() {
    _shown++;
    open();
  }

  void hidden() {
    assert(_shown > 0, 'More pages went than came');
    if (--_shown == 0) _again?.cancel();
  }

  void _backOnline() {
    if (_shown > 0 && (_problem?.trouble.passes ?? false)) _check();
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  /// Shows the saved copy and asks the source when that has aged. `LiveBuilder`
  /// does this for whatever is on screen. Never throws.
  Future<void> open() async {
    await (_restoring ??= _restore());
    if (_data._disposed) return;

    final now = _data._now();
    final failedAt = _failedAt;
    if (failedAt != null && now.difference(failedAt) < _pause) {
      return _askLater(_pause - now.difference(failedAt));
    }
    if (_value case LiveCopy<T>(:final checkedAt)
        when now.difference(checkedAt) <= source.freshFor) {
      return;
    }
    await _check();
  }

  /// Asks the source now, because the student wants to know. Never throws.
  Future<void> refresh() async {
    await (_restoring ??= _restore());
    if (!_data._disposed) await _check();
  }

  /// Shows the saved copy, however old, and asks nobody.
  Future<void> restore() => _restoring ??= _restore();

  Future<void> _restore() async {
    final saved = await _data._storage.read(source.id);
    if (saved == null || _data._disposed) return;

    try {
      final value = source.accept(await _parse(saved), null);
      _saved = saved;
      _show(
        LiveCopy(value, checkedAt: saved.checkedAt, goodFor: source.goodFor),
      );
    } catch (_) {
      // This version of Ridge cannot read it. Ask for the whole page again.
    }
  }

  Future<void> _check() {
    _again?.cancel();
    return _checking ??= _ask().whenComplete(() => _checking = null);
  }

  void _askLater(Duration pause) {
    _again?.cancel();
    if (_shown == 0 || _data._disposed) return;
    if (_problem?.trouble.passes ?? false) _again = Timer(pause, open);
  }

  Future<void> _ask() async {
    if (_value case LiveCopy<T>(
      :final value,
      :final checkedAt,
      :final problem,
    )) {
      _show(
        LiveCopy(
          value,
          checkedAt: checkedAt,
          goodFor: source.goodFor,
          checking: true,
          problem: problem,
        ),
      );
    } else {
      _show(LiveWaiting<T>());
    }

    try {
      final before = _saved;
      final reply = await _data._fetch(source, before);
      if (_data._disposed) return;

      final now = _data._now().toUtc();
      SavedReply next;
      if (reply.status == 304 && before != null) {
        next = before.checkedAgain(now);
      } else if (reply.status == 200) {
        next = SavedReply(
          address: reply.address,
          checkedAt: now,
          bytes: reply.bytes,
          etag: reply.headers['etag'],
          modified: reply.headers['last-modified'],
        );
      } else {
        return _failed(switch (reply.status) {
          404 || 410 => LiveProblem.changed,
          _ => LiveProblem.down,
        });
      }

      final T value;
      try {
        if (reply.status == 200) next = await _keep(next);
        value = source.accept(await _parse(next), _value.valueOrNull);
      } catch (_) {
        // Whatever a parser trips over, it did not understand this page.
        return _failed(LiveProblem.changed);
      }
      if (_data._disposed) return;

      _saved = next;
      _failedAt = null;
      _failures = 0;
      _show(LiveCopy(value, checkedAt: now, goodFor: source.goodFor));
      await _data._storage.write(source.id, next);
      if (source.keep case final keep?) {
        final group = source.id.substring(0, source.id.lastIndexOf('.') + 1);
        await _data._storage.trim(group, keep);
      }
    } on FormatException {
      // Too big, or it now leads somewhere else.
      _failed(LiveProblem.changed);
    } on TimeoutException {
      _failed(LiveProblem.down);
    } catch (_) {
      _failed(LiveProblem.offline);
    }
  }

  void _failed(LiveProblem problem) {
    if (_data._disposed) return;
    logAnswer(source.id, problem.name);
    _failedAt = _data._now();
    _failures++;
    _show(switch (_value) {
      LiveCopy(:final value, :final checkedAt) => LiveCopy(
        value,
        checkedAt: checkedAt,
        goodFor: source.goodFor,
        problem: problem,
      ),
      _ => LiveMissing(problem),
    });
    _askLater(_pause);
  }

  /// Only the part of a new reply that the source asks for.
  Future<SavedReply> _keep(SavedReply reply) async {
    final cut = source.keepOnly;
    if (cut == null) return reply;

    return SavedReply(
      address: reply.address,
      checkedAt: reply.checkedAt,
      bytes: reply.bytes.length <= _parseHere
          ? cut(reply.bytes)
          : await compute(cut, reply.bytes),
      etag: reply.etag,
      modified: reply.modified,
    );
  }

  Future<T> _parse(SavedReply saved) async {
    final reply = LiveReply(
      address: saved.address,
      checkedAt: saved.checkedAt,
      bytes: saved.bytes,
    );
    return saved.bytes.length <= _parseHere
        ? source.parse(reply)
        : compute(source.parse, reply);
  }
}
