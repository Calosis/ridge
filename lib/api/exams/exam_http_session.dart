import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../core/uct_sso.dart';
import '../../data/exams/exam_entry.dart';
import '../../data/exams/exam_sync.dart';
import '../../data/exams/exam_timetable.dart';
import '../../data/portal/portal_exception.dart';
import '../transport/buffered_request.dart';
import '../transport/reading.dart';
import '../transport/request_log.dart';

/// Reads the student's list with plain requests: the list itself, or UCT's page
/// in front of it first, whose box Ridge ticks for a student who agreed.
///
/// Uses only cookies scoped to the exam site, and sends them nowhere else: a
/// redirect is followed only to one of that site's own two pages.
class ExamHttpSession implements ExamSession, ExamAgreeing {
  ExamHttpSession({
    http.Client? client,
    Future<String> Function()? cookieReader,
  }) : _client = client ?? keptBriefly(),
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
  Future<String?> Function()? agreed;

  /// The list, the entry page, its answer and where that leads. More than this
  /// is a circle.
  static const _mostRequests = 6;

  @override
  Future<String> readTimetable() async {
    final cookies = _Cookies(await _cookieReader());
    _check();
    if (cookies.isEmpty) throw const ExamInteractionRequired();

    final list = Uri.parse(examListUrl), entry = Uri.parse(examStudentUrl);
    var request = (address: list, form: null as Map<String, String>?);
    var askedEntry = false, sent = false;
    String? unknown;
    for (var i = 0; i < _mostRequests; i++) {
      final response = await _send(request.address, request.form, cookies);
      _check();

      final Uri at;
      if (_moved.contains(response.statusCode)) {
        at = _own(request.address, response.headers['location']);
        request = (address: at, form: null);
        askedEntry |= at.path.toLowerCase() == entry.path.toLowerCase();
        continue;
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const ExamInteractionRequired();
      }
      if (response.statusCode != 200) {
        throw PortalException.of(
          Trouble.noAnswer,
          who: ExamSync.who,
          detail: 'Status ${response.statusCode}',
        );
      }

      final source = utf8.decode(response.bodyBytes, allowMalformed: true);
      if (_isList(source)) return source;

      if (ExamEntry.read(source, request.address) case final page?) {
        if (sent && !page.isTicked) {
          logAnswer('exams', 'entry page came back');
          throw const ExamInteractionRequired();
        }
        if (page.agreement.sentence != await agreed?.call()) {
          logAnswer('exams', 'entry page, nothing sent, asks the student');
          throw ExamAgreementRequired(page.agreement);
        }
        _check();
        logAnswer('exams', 'entry page, sends what the student agreed to');
        final target = _own(request.address, '${page.action}');
        sent = true;
        request = (address: target, form: page.agreed);
        continue;
      }
      if (asksForStep(source)) {
        logAnswer('exams', 'a step Ridge does not know');
        throw const ExamInteractionRequired();
      }

      // UCT wants to be entered through its first page, or shows the list only
      // to those who come from there.
      unknown = source;
      if (!askedEntry) {
        askedEntry = true;
        request = (address: entry, form: null);
      } else if (sent && request.address != list) {
        request = (address: list, form: null);
      } else {
        return unknown;
      }
    }
    throw const ExamInteractionRequired();
  }

  static const _moved = {301, 302, 303, 307, 308};

  void _check() {
    if (_closed) throw StateError('Exam session closed');
  }

  static bool _isList(String source) {
    if (hasExamCards(source)) return true;
    try {
      return parseExamTimetable(source).isEmpty;
    } on FormatException {
      return false;
    }
  }

  /// [link] on the exam site's own two pages. Anywhere else is a sign-in page,
  /// or one that has no business with the student's cookies.
  static Uri _own(Uri from, String? link) {
    final target = link == null ? null : Uri.tryParse(link);
    final address = target == null ? null : from.resolveUri(target);
    if (address == null || !isExamAddress(address)) {
      throw const ExamInteractionRequired();
    }
    return address;
  }

  Future<http.Response> _send(
    Uri address,
    Map<String, String>? form,
    _Cookies cookies,
  ) async {
    final response = await sendBufferedRequest(
      _client,
      form == null ? 'GET' : 'POST',
      address,
      timeout: const Duration(seconds: 25),
      configure: (request) {
        request.headers.addAll({
          'Cookie': cookies.header,
          'Accept': 'text/html',
          'User-Agent': uctBrowserUserAgent,
          'Cache-Control': 'no-cache',
        });
        if (form != null) {
          request.headers['Origin'] = address.origin;
          request.headers['Referer'] = '$address';
          request.bodyFields = form;
        }
      },
    );
    cookies.keep(response.headersSplitValues['set-cookie'] ?? const []);
    return response;
  }

  @override
  void close() {
    _closed = true;
    _client.close();
  }
}

/// The exam site's cookies during one look. Kept in memory only.
class _Cookies {
  _Cookies(String header) {
    for (final part in header.split(';')) {
      _set(part);
    }
  }

  final _values = <String, String>{};

  bool get isEmpty => _values.isEmpty;

  String get header =>
      _values.entries.map((entry) => '${entry.key}=${entry.value}').join('; ');

  void _set(String pair) {
    final split = pair.indexOf('=');
    if (split <= 0) return;
    _values[pair.substring(0, split).trim()] = pair.substring(split + 1).trim();
  }

  /// Takes over what the site just set, or took back.
  void keep(List<String> lines) {
    for (final line in lines) {
      final parts = line.split(';');
      final name = parts.first.split('=').first.trim();
      final value = parts.first.substring(parts.first.indexOf('=') + 1).trim();
      final over =
          value.isEmpty ||
          parts.skip(1).any((part) {
            final about = part.trim().toLowerCase();
            return about == 'max-age=0' ||
                about.startsWith('expires=') &&
                    about.contains(RegExp(r'\b19\d\d\b'));
          });
      over ? _values.remove(name) : _set(parts.first);
    }
  }
}
