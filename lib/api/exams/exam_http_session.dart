import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;

import '../../core/uct_sso.dart';
import '../../data/exams/exam_sync.dart';
import '../transport/buffered_request.dart';

/// Uses only cookies scoped to the fixed exam URL. Never follows redirects with them.
class ExamHttpSession implements ExamSession {
  ExamHttpSession({
    http.Client? client,
    Future<String> Function()? cookieReader,
  }) : _client = client ?? http.Client(),
       _cookieReader =
           cookieReader ??
           (() async =>
               await const MethodChannel('ridge/session')
                   .invokeMethod<String>('examCookies') ??
               '');

  final http.Client _client;
  final Future<String> Function() _cookieReader;
  bool _closed = false;

  @override
  Future<String> readTimetable() async {
    final cookies = await _cookieReader();
    if (_closed) throw StateError('Exam session closed');
    if (cookies.isEmpty) throw const ExamInteractionRequired();

    final response = await sendBufferedRequest(
      _client,
      'GET',
      Uri.parse(examListUrl),
      timeout: const Duration(seconds: 25),
      configure: (request) => request.headers.addAll({
        'Cookie': cookies,
        'Accept': 'text/html',
        'User-Agent': uctBrowserUserAgent,
        'Cache-Control': 'no-cache',
      }),
    );
    if (_closed) throw StateError('Exam session closed');
    if ([301, 302, 303, 307, 308, 401, 403].contains(response.statusCode)) {
      throw const ExamInteractionRequired();
    }
    if (response.statusCode != 200) {
      throw StateError('Exam service unavailable');
    }

    final source = utf8.decode(response.bodyBytes);
    final doc = html.parse(source);
    if (doc.querySelector('.card') == null &&
        doc.querySelector('input[type=checkbox]') != null) {
      throw const ExamInteractionRequired();
    }

    return source;
  }

  @override
  void close() {
    _closed = true;
    _client.close();
  }
}
