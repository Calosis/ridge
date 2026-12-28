import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;

import 'reach.dart';
import 'reading.dart';
import 'request_log.dart';

/// An answer to [PublicHttpClient.fetch], whatever its status. The names in
/// `headers` are in lower case, and `address` is where redirects ended.
typedef PublicReply = ({
  int status,
  Map<String, String> headers,
  Uint8List bytes,
  Uri address,
});

/// An address on the way to a page is not one the source may lead to.
class OutsideSourceException extends FormatException {
  const OutsideSourceException(String address)
    : super('Redirected outside the source', address);
}

/// The answer is bigger than whoever asked for it can use.
class TooBigException extends FormatException {
  const TooBigException(int most, String address)
    : super('More than $most bytes', address);
}

/// How long a page may stay silent before it is asked a second time.
const usualSecondAsk = Duration(seconds: 4);

/// Shorter in tests.
@visibleForTesting
Duration secondAsk = usualSecondAsk;

/// The beginning of an answer, with its body on the way. [stop] ends a body
/// that nobody wants: Dio reads it to its end otherwise.
typedef _Answer = ({
  int status,
  Map<String, String> headers,
  Stream<List<int>> body,
  void Function() stop,
});

/// One page on its way, over all its redirects and attempts.
class _Call {
  _Call({required this.mayAskTwice});

  final cancel = CancelToken();

  /// There is one extra request for a page, whatever becomes of it.
  bool mayAskTwice;

  /// Runs until the page starts to arrive.
  Timer? silence;
}

/// Transport for public feeds. Signed-in requests use their own session clients.
///
/// UCT's site lets a request wait for ten seconds and more now and then, and
/// answers the next one at once. So a page that has not started to arrive after
/// [secondAsk] is asked for once more, on a connection of its own beside the
/// first, and the first good answer counts. Never more than those two: a site
/// that struggles gets no more work. `askTwice: false` is for a host whose
/// robots.txt asks for a pause between requests.
class PublicHttpClient {
  PublicHttpClient({http.Client? client})
    : _client = client,
      _dio = client == null ? Dio() : null;

  final http.Client? _client;
  final Dio? _dio;

  /// For second requests. None of its connections is used again, so none can
  /// be the one that is stuck.
  late final _spare = Dio(BaseOptions(persistentConnection: false));
  final _deadlines = <CancelToken, Timer>{};
  bool _closed = false;

  Future<Uint8List> get(
    Uri uri, {
    required Duration timeout,
    required String unavailableMessage,
    int? maxBytes,
    Map<String, String>? headers,
    bool askTwice = true,
  }) async {
    if (_closed) throw StateError('Public HTTP client is closed');

    final call = _Call(mayAskTwice: askTwice);
    final cancel = call.cancel;
    _deadlines[cancel] = Timer(timeout, () {
      cancel.cancel(TimeoutException(unavailableMessage, timeout));
    });
    try {
      return await Future.any([
        _again(
          uri,
          cancel,
          () => _download(uri, headers, maxBytes, unavailableMessage, call),
          (_) => 'answered',
          status: (page) => _isOutage(page) ? 503 : 200,
        ),
        cancel.whenCancel.then<Uint8List>(
          (error) => throw error.error ?? error,
        ),
      ]);
    } finally {
      _deadlines.remove(cancel)?.cancel();
    }
  }

  /// Everything here only reads, so what breaks off is asked again.
  Future<T> _again<T>(
    Uri uri,
    CancelToken cancel,
    Future<T> Function() read,
    String Function(T answer) said, {
    int Function(T answer)? status,
  }) async {
    final started = Stopwatch()..start();
    try {
      final answer = await readAgain(
        read,
        stopped: () => _closed || cancel.isCancelled,
        onBroken: (error) =>
            logRequest('GET', uri, started.elapsed, 'again after $error'),
      );
      logRequest('GET', uri, started.elapsed, said(answer));
      Reach.instance.answered(uri.host, status?.call(answer) ?? 200);
      return answer;
    } catch (error) {
      logRequest('GET', uri, started.elapsed, '$error');
      Reach.instance.failed(uri.host, error);
      rethrow;
    }
  }

  static const _maxRedirects = 5;

  /// Reads a page that may have moved or not changed, and says which.
  ///
  /// Every address on the way has to be https, without a port of its own, on a
  /// host that [allows]. Throws an [OutsideSourceException] when one is not, and
  /// a [TooBigException] when the page is over [maxBytes]. Both are
  /// [FormatException]s.
  ///
  /// A page has [timeout] to arrive as a whole, and [silence], when that is
  /// shorter, to begin. A site's own page about an outage counts as status 503,
  /// also when the site calls it a success.
  ///
  /// [onProgress] hears how many bytes are here, and of how many when the
  /// server says so.
  Future<PublicReply> fetch(
    Uri uri, {
    required bool Function(String host) allows,
    required Duration timeout,
    required int maxBytes,
    Map<String, String>? headers,
    void Function(int received, int? total)? onProgress,
    Duration? silence,
    bool askTwice = true,
  }) async {
    if (_closed) throw StateError('Public HTTP client is closed');

    final call = _Call(mayAskTwice: askTwice);
    final cancel = call.cancel;
    Timer limit(Duration time) => Timer(time, () {
      cancel.cancel(TimeoutException('No answer from ${uri.host}', time));
    });
    _deadlines[cancel] = limit(timeout);
    if (silence != null) call.silence = limit(silence);
    var hops = 0;
    try {
      return await Future.any([
        _again(
          uri,
          cancel,
          () => _follow(
            uri,
            allows,
            headers,
            maxBytes,
            call,
            onProgress,
            onRedirect: () => hops++,
          ),
          (reply) =>
              'answered ${reply.status} ${reply.headers['content-type']}, '
              '$hops redirects, ${reply.bytes.length} bytes',
          status: (reply) => reply.status,
        ),
        cancel.whenCancel.then<PublicReply>(
          (error) => throw error.error ?? error,
        ),
      ]);
    } catch (_) {
      // Whichever of the two fails first, a missed deadline is what happened.
      if (cancel.cancelError?.error case final TimeoutException late) {
        throw late;
      }
      rethrow;
    } finally {
      call.silence?.cancel();
      _deadlines.remove(cancel)?.cancel();
    }
  }

  Future<PublicReply> _follow(
    Uri uri,
    bool Function(String host) allows,
    Map<String, String>? headers,
    int maxBytes,
    _Call call,
    void Function(int received, int? total)? onProgress, {
    required void Function() onRedirect,
  }) async {
    var address = uri;
    for (var hop = 0; hop <= _maxRedirects; hop++) {
      if (address.scheme != 'https' ||
          address.userInfo.isNotEmpty ||
          address.hasPort ||
          !allows(address.host)) {
        throw OutsideSourceException('$address');
      }

      final (:status, headers: answered, :body, :stop) = await _open(
        address,
        headers,
        call,
      );
      final location = answered['location'];
      if (const {301, 302, 303, 307, 308}.contains(status) &&
          location != null) {
        await body.listen(null).cancel();
        address = address.resolve(location);
        onRedirect();
        continue;
      }

      call.silence?.cancel();
      final total = int.tryParse(answered['content-length'] ?? '');
      if (total != null && total > maxBytes) {
        await body.listen(null).cancel();
        stop();
        throw TooBigException(maxBytes, '$address');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in body) {
        if (bytes.length + chunk.length > maxBytes) {
          stop();
          throw TooBigException(maxBytes, '$address');
        }
        bytes.add(chunk);
        onProgress?.call(bytes.length, total);
      }
      final page = bytes.takeBytes();
      return (
        status: status == 200 && _isOutage(page) ? 503 : status,
        headers: answered,
        bytes: page,
        address: address,
      );
    }
    throw FormatException('Too many redirects', '$uri');
  }

  /// UCT's site sends "503 | University of Cape Town" with status 200.
  static bool _isOutage(Uint8List page) =>
      RegExp(
        r'<title>\s*50[0234]\s*([|<–-]|error|internal|bad|service|gateway)',
        caseSensitive: false,
      ).hasMatch(
        latin1.decode(
          Uint8List.sublistView(page, 0, page.length.clamp(0, 8000)),
        ),
      );

  /// Asks for [uri], and once more when nothing comes. Only [get] follows
  /// redirects here: [fetch] looks at each.
  Future<_Answer> _open(
    Uri uri,
    Map<String, String>? headers,
    _Call call, {
    bool follow = false,
  }) async {
    final client = _client;
    if (client != null) {
      final request = http.Request('GET', uri)..followRedirects = follow;
      if (headers != null) request.headers.addAll(headers);
      final response = await client.send(request);
      return (
        status: response.statusCode,
        headers: response.headers,
        body: response.stream,
        stop: () {},
      );
    }

    final started = Stopwatch()..start();
    final first = Completer<_Answer>();
    final running = <CancelToken>{};
    _Answer? poor;
    Object? problem;
    Timer? later;

    void settle(CancelToken token, {_Answer? answer, Object? error}) {
      running.remove(token);
      if (first.isCompleted) return;

      problem ??= error;
      final good = answer != null && answer.status < 500;
      if (!good) {
        poor ??= answer;
        // The other one may still do better.
        if (running.isNotEmpty) return;
      }
      later?.cancel();
      for (final other in running) {
        other.cancel();
      }
      final result = good ? answer : poor;
      if (result == null) return first.completeError(problem!);
      if (good) poor?.stop();
      first.complete(result);
    }

    void ask(Dio dio) {
      final token = CancelToken();
      running.add(token);
      _send(dio, uri, headers, token, follow: follow).then((answer) {
        logRequest(
          'GET',
          uri,
          started.elapsed,
          '${dio == _dio ? 'first' : 'second'} request answered '
              '${answer.status}',
        );
        settle(token, answer: answer);
      }, onError: (Object error) => settle(token, error: error));
      call.cancel.whenCancel.then((_) => token.cancel());
    }

    ask(_dio!);
    if (call.mayAskTwice) {
      later = Timer(secondAsk, () {
        if (_closed || call.cancel.isCancelled) return;
        call.mayAskTwice = false;
        logRequest('GET', uri, started.elapsed, 'silent, asked again');
        ask(_spare);
      });
      unawaited(call.cancel.whenCancel.then((_) => later?.cancel()));
    }
    return first.future;
  }

  Future<_Answer> _send(
    Dio dio,
    Uri uri,
    Map<String, String>? headers,
    CancelToken token, {
    required bool follow,
  }) async {
    final response = await dio.getUri<ResponseBody>(
      uri,
      options: Options(
        headers: headers,
        responseType: ResponseType.stream,
        followRedirects: follow,
        validateStatus: (_) => true,
      ),
      cancelToken: token,
    );
    return (
      status: response.statusCode ?? 0,
      headers: {
        for (final MapEntry(:key, :value) in response.headers.map.entries)
          key.toLowerCase(): value.join(', '),
      },
      body: response.data!.stream,
      stop: () => token.cancel(),
    );
  }

  Future<Uint8List> _download(
    Uri uri,
    Map<String, String>? headers,
    int? maxBytes,
    String unavailableMessage,
    _Call call,
  ) async {
    final client = _client;
    if (client != null) {
      // Keep the caller-provided HTTP client usable for offline fixtures.
      final response = await client.get(uri, headers: headers);
      if (response.statusCode != 200 ||
          (maxBytes != null && response.bodyBytes.length > maxBytes)) {
        throw FormatException(unavailableMessage);
      }
      return response.bodyBytes;
    }

    final (:status, headers: _, :body, :stop) = await _open(
      uri,
      headers,
      call,
      follow: true,
    );
    if (status != 200) {
      await body.listen(null).cancel();
      stop();
      throw FormatException(unavailableMessage);
    }

    final bytes = BytesBuilder(copy: false);
    await for (final chunk in body) {
      if (maxBytes != null && bytes.length + chunk.length > maxBytes) {
        stop();
        throw FormatException(unavailableMessage);
      }
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }

  void close() {
    if (_closed) return;

    _closed = true;
    for (final MapEntry(key: request, value: deadline) in _deadlines.entries) {
      deadline.cancel();
      if (!request.isCancelled) request.cancel();
    }
    _deadlines.clear();
    _client?.close();
    _dio?.close(force: true);
    if (_dio != null) _spare.close(force: true);
  }
}
