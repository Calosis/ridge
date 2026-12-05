import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:http/http.dart' as http;

/// Transport for public feeds. Signed-in requests use their own session clients.
class PublicHttpClient {
  PublicHttpClient({http.Client? client})
    : _client = client,
      _dio = client == null ? Dio() : null;

  final http.Client? _client;
  final Dio? _dio;
  final _deadlines = <CancelToken, Timer>{};
  bool _closed = false;

  Future<Uint8List> get(
    Uri uri, {
    required Duration timeout,
    required String unavailableMessage,
    int? maxBytes,
    Map<String, String>? headers,
  }) async {
    if (_closed) throw StateError('Public HTTP client is closed');

    final cancel = CancelToken();
    _deadlines[cancel] = Timer(timeout, () {
      cancel.cancel(TimeoutException(unavailableMessage, timeout));
    });
    try {
      return await Future.any([
        _download(uri, headers, maxBytes, unavailableMessage, cancel),
        cancel.whenCancel.then<Uint8List>(
          (error) => throw error.error ?? error,
        ),
      ]);
    } finally {
      _deadlines.remove(cancel)?.cancel();
    }
  }

  Future<Uint8List> _download(
    Uri uri,
    Map<String, String>? headers,
    int? maxBytes,
    String unavailableMessage,
    CancelToken cancel,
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

    final response = await _dio!.getUri<ResponseBody>(
      uri,
      options: Options(
        headers: headers,
        responseType: ResponseType.stream,
        validateStatus: (_) => true,
      ),
      cancelToken: cancel,
    );
    final stream = response.data!.stream;
    if (response.statusCode != 200) {
      await stream.listen(null).cancel();
      throw FormatException(unavailableMessage);
    }

    final bytes = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (maxBytes != null && bytes.length + chunk.length > maxBytes) {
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
  }
}
