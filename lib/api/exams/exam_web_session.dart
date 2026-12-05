import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/uct_sso.dart';
import '../../data/exams/exam_sync.dart';
import '../../data/exams/exam_timetable.dart';
import 'exam_http_session.dart';

// Use the site's own controls so Web Forms postbacks keep their session state.
const _advanceExamPage = r'''
(path, opened, accepted) => {
  const origin = 'https://examtimetable.uct.ac.za';
  if (location.origin !== origin || location.pathname.toLowerCase() !== path) {
    return 'pending';
  }
  const list = '/studenttimetable_list.aspx';
  const entry = '/studenttimetable.aspx';
  const normalize = text => text.toLowerCase().replace(/\s+/g, ' ').trim();
  const controls = [...document.querySelectorAll(
    'a[href], button, input[type=submit], input[type=button]'
  )].filter(el => el.getClientRects().length && !el.closest('[hidden]'));
  const label = el => normalize(el.textContent || el.value || el.getAttribute('aria-label') || '');
  const isExamTarget = (el, paths) => {
    const href = el.getAttribute('href');
    if (href && !href.startsWith('#') && !href.startsWith('javascript:__doPostBack(')) {
      const target = new URL(href, location.href);
      return target.origin === origin && paths.includes(target.pathname.toLowerCase());
    }
    const form = el.form || el.closest('form');
    if (!form) return false;
    const target = new URL(el.getAttribute('formaction') || form.action, location.href);
    return target.origin === origin && paths.includes(target.pathname.toLowerCase());
  };
  if (document.documentElement.dataset.uctExamAdvance) return 'pending';
  const click = (el, action) => {
    document.documentElement.dataset.uctExamAdvance = action;
    if (el.target) el.target = '_self';
    el.click();
    return action;
  };
  if (path === list && document.querySelector('.card .card-header')) {
    return document.documentElement.outerHTML;
  }
  const policy = /\b(?:terms|policy|rules and regulations)\b/.test(
    normalize(document.body?.textContent || '')
  );
  if (!accepted && (path === entry || path === list) && policy) {
    const accept = controls.filter(el =>
      /^(?:(?:i )?(?:accept|agree)(?: (?:to )?(?:the )?(?:terms(?: (?:and|&) conditions)?|(?:exam(?:ination)?s? )?policy))?|accept (?:&|and) continue)$/.test(label(el)) &&
      isExamTarget(el, [entry, list])
    );
    const checks = [...document.querySelectorAll('input[type=checkbox]')]
      .filter(el => !el.disabled && el.getClientRects().length);
    const acknowledgement = checks.filter(el =>
      /\b(?:accept|agree|acknowledge|terms|policy)\b/.test(
        normalize([...el.labels].map(label => label.textContent).join(' '))
      )
    );
    const submit = accept.length === 1 ? accept[0] : null;
    if (submit && checks.length <= 1) {
      const check = checks[0];
      if (check && !check.checked) check.click();
      if (!submit.disabled) return click(submit, 'accepted');
    }
    if (acknowledgement.length === 1 && checks.length === 1) {
      const check = acknowledgement[0];
      const next = controls.filter(el =>
        /^(?:continue|view (?:your )?(?:exam )?timetable|your exam timetable)$/.test(label(el)) &&
        isExamTarget(el, [entry, list])
      );
      if (next.length === 1) {
        if (!check.checked) check.click();
        if (!next[0].disabled) return click(next[0], 'accepted');
      }
    }
  }
  if (!opened && path !== list) {
    const links = controls.filter(el =>
      !el.disabled && /^(?:view )?your (?:personal )?exam timetable$/.test(label(el)) &&
      isExamTarget(el, [entry, list])
    );
    if (links.length === 1) return click(links[0], 'opened');
  }
  return 'interaction';
}
''';

/// A top-level WebView navigation shares SSO cookies without iframe cookie rules.
/// Reads HTML only on the exact exam origin; never reads Microsoft login forms.
class WebExamSession implements ExamSession {
  WebExamSession() {
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(uctBrowserUserAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (request.url == 'about:blank') {
              return NavigationDecision.navigate;
            }
            if (_closed) return NavigationDecision.prevent;
            final uri = Uri.tryParse(request.url);
            return uri != null && isUctSignInAddress(uri)
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onPageFinished: _finished,
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && !_result.isCompleted) {
              _result.completeError(StateError('Exam service unavailable'));
            }
          },
        ),
      );
  }

  late final WebViewController controller;
  final _result = Completer<String>();
  bool _closed = false;
  Timer? _timeout;
  Timer? _signInCheck;
  bool _openedTimetable = false;
  bool _acceptedPolicy = false;
  final ExamHttpSession _http = ExamHttpSession();

  @override
  Future<String> readTimetable() {
    _timeout = Timer(const Duration(seconds: 25), () {
      if (!_result.isCompleted) {
        _result.completeError(TimeoutException('Exam site did not respond'));
      }
    });
    unawaited(_read());
    return _result.future.whenComplete(() {
      _timeout?.cancel();
      _signInCheck?.cancel();
    });
  }

  Future<void> _read() async {
    try {
      try {
        final source = await _http.readTimetable();
        parseExamTimetable(source);
        if (!_closed && !_result.isCompleted) _result.complete(source);
        return;
      } on ExamInteractionRequired {
        // No exam session yet: try the shared Microsoft browser session.
      } on FormatException {
        // The list URL can also return an intermediary page with status 200.
      } on MissingPluginException {
        // Older native builds can still use the WebView path.
      }
      if (!_closed && !_result.isCompleted) {
        await controller.loadRequest(Uri.parse(examStudentUrl));
      }
    } catch (error) {
      if (!_closed && !_result.isCompleted) _result.completeError(error);
    }
  }

  Future<void> _finished(String address) async {
    if (_closed || _result.isCompleted) return;

    final uri = Uri.tryParse(address);
    if (uri == null || !isUctSignInAddress(uri)) {
      return;
    }

    _signInCheck?.cancel();
    final path = uri.path.toLowerCase();
    if (uri.host != 'examtimetable.uct.ac.za' ||
        !const {
          '/',
          '/default.aspx',
          '/studenttimetable.aspx',
          '/studenttimetable_list.aspx',
        }.contains(path)) {
      // Allow automatic SSO redirects to settle. A remaining sign-in page needs UI.
      _signInCheck = Timer(const Duration(seconds: 2), () async {
        try {
          if (!_closed &&
              !_result.isCompleted &&
              await controller.currentUrl() == address) {
            _result.completeError(const ExamInteractionRequired());
          }
        } catch (_) {
          if (!_closed && !_result.isCompleted) {
            _result.completeError(StateError('Could not check exam sign-in'));
          }
        }
      });
      return;
    }

    try {
      final raw = await controller.runJavaScriptReturningResult(
        '($_advanceExamPage)(${jsonEncode(path)}, $_openedTimetable, $_acceptedPolicy)',
      );
      if (_closed || _result.isCompleted) return;
      final result = raw is String && raw.startsWith('"')
          ? jsonDecode(raw) as String
          : raw.toString();
      switch (result) {
        case 'opened':
          _openedTimetable = true;
        case 'accepted':
          _acceptedPolicy = true;
        case 'pending':
          break;
        case 'interaction':
          _result.completeError(const ExamInteractionRequired());
        default:
          _result.complete(result);
      }
    } catch (error) {
      if (!_result.isCompleted) _result.completeError(error);
    }
  }

  @override
  void close() {
    if (_closed) return;

    _closed = true;
    _http.close();
    unawaited(
      controller
          .loadRequest(Uri.parse('about:blank'))
          .catchError((Object _) {}),
    );
    _timeout?.cancel();
    _signInCheck?.cancel();
    if (!_result.isCompleted) {
      _result.completeError(StateError('Session closed'));
    }
  }
}
