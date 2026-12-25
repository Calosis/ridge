import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/uct_sso.dart';
import '../../data/exams/exam_entry.dart';
import '../../data/exams/exam_sync.dart';
import '../../data/exams/exam_timetable.dart';
import '../../data/portal/portal_exception.dart';
import '../transport/request_log.dart';
import 'exam_http_session.dart';

// Use the site's own controls so Web Forms postbacks keep their session state.
const _advanceExamPage = r'''
(path, opened, accepted, agreed) => {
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
  // UCT's page in front of the list. Only the student can say what stands
  // beside the box, so it is ticked for those who agreed to exactly that.
  const checks = [...document.querySelectorAll('input[type=checkbox]')]
    .filter(el => !el.disabled && el.getClientRects().length);
  if (checks.length) {
    const check = checks[0];
    const tidy = text => (text || '').replace(/\s+/g, ' ').trim();
    const words = [...(check.labels || []), check.parentElement]
      .find(el => el && tidy(el.textContent).length >= 10);
    const next = controls.filter(el =>
      label(el) === 'continue' && isExamTarget(el, [entry, list])
    );
    if (accepted || checks.length !== 1 || !words || next.length !== 1 ||
        words.querySelector('input:not([type=checkbox]), select')) {
      return 'interaction';
    }
    const sentence = tidy(words.textContent);
    if (sentence !== agreed) {
      const rules = words.querySelector('a[href]');
      return 'agreement ' + JSON.stringify({
        sentence, rules: rules ? rules.href : null,
      });
    }
    if (!check.checked) {
      check.click();
      // UCT may want to hear of the tick first, which loads the page again.
      if (next[0].disabled) return 'pending';
    }
    return next[0].disabled ? 'interaction' : click(next[0], 'accepted');
  }
  if (!opened && path !== list) {
    const links = controls.filter(el =>
      !el.disabled && /^(?:view )?your (?:personal )?exam timetable$/.test(label(el)) &&
      isExamTarget(el, [entry, list])
    );
    if (links.length === 1) return click(links[0], 'opened');
  }
  // Without cards it lists no exams, or it is another page. Dart tells which.
  if (path === list && !document.querySelector('input[type=password]')) {
    return document.documentElement.outerHTML;
  }
  return 'interaction';
}
''';

/// A top-level WebView navigation shares SSO cookies without iframe cookie rules.
/// Reads HTML only on the exact exam origin; never reads Microsoft login forms.
class WebExamSession implements ExamSession, ExamAgreeing {
  WebExamSession({ExamHttpSession? http}) : _http = http ?? ExamHttpSession();

  /// The page, once plain requests were not enough. Starting a web view holds
  /// up all of Ridge for a moment, and most of the time nobody needs it.
  ValueListenable<WebViewController?> get page => _page;
  final _page = ValueNotifier<WebViewController?>(null);

  WebViewController _open() {
    logStep('exam page needed');
    return WebViewController()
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
              _result.completeError(
                PortalException.of(
                  switch (error.errorType) {
                    WebResourceErrorType.hostLookup ||
                    WebResourceErrorType.connect ||
                    WebResourceErrorType.io => Trouble.offline,
                    _ => Trouble.noAnswer,
                  },
                  who: ExamSync.who,
                  detail: '${error.errorType}',
                ),
              );
            }
          },
        ),
      );
  }

  final _result = Completer<String>();
  bool _closed = false;
  Timer? _timeout;
  Timer? _signInCheck;
  bool _openedTimetable = false;
  bool _acceptedPolicy = false;
  final ExamHttpSession _http;

  /// The page has signed the student in again, and plain requests had their
  /// second chance.
  bool _renewed = false;

  @override
  Future<String?> Function()? get agreed => _http.agreed;
  @override
  set agreed(Future<String?> Function()? value) => _http.agreed = value;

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
      if (await _ask()) return;
      // Not signed in there yet, or not any more: the shared Microsoft session
      // can do that without the student.
      if (!_closed && !_result.isCompleted) {
        final controller = _page.value = _open();
        await controller.loadRequest(Uri.parse(examStudentUrl));
      }
    } catch (error) {
      if (!_closed && !_result.isCompleted) _result.completeError(error);
    }
  }

  /// Reads the list with plain requests. False when that is not enough.
  Future<bool> _ask() async {
    try {
      final source = await _http.readTimetable();
      parseExamTimetable(source);
      if (!_closed && !_result.isCompleted) _result.complete(source);
      return true;
    } on ExamAgreementRequired {
      rethrow;
    } on ExamInteractionRequired {
      return false;
    } on FormatException {
      return false;
    } on MissingPluginException {
      // An older native build can still use the page.
      return false;
    }
  }

  Future<void> _finished(String address) async {
    if (_closed || _result.isCompleted) return;

    final controller = _page.value;
    final uri = Uri.tryParse(address);
    if (controller == null || uri == null || !isUctSignInAddress(uri)) {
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
            // Anywhere else than on the exam site is a sign-in page.
            _result.completeError(
              ExamInteractionRequired(
                signIn: uri.host != 'examtimetable.uct.ac.za',
              ),
            );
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
      if (!_renewed) {
        _renewed = true;
        if (await _ask()) return;
        if (_closed || _result.isCompleted) return;
      }
      final sentence = jsonEncode(await agreed?.call());
      if (_closed || _result.isCompleted) return;
      final raw = await controller.runJavaScriptReturningResult(
        '($_advanceExamPage)(${jsonEncode(path)}, $_openedTimetable, $_acceptedPolicy, $sentence)',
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
        case _ when result.startsWith(_agreement):
          final asked = jsonDecode(result.substring(_agreement.length)) as Map;
          _result.completeError(
            ExamAgreementRequired(
              ExamAgreement(
                asked['sentence'] as String,
                rules: Uri.tryParse(asked['rules'] as String? ?? ''),
              ),
            ),
          );
        default:
          if (_isAnswer(result)) {
            _result.complete(result);
          } else {
            _result.completeError(const ExamInteractionRequired());
          }
      }
    } catch (error) {
      if (!_result.isCompleted) _result.completeError(error);
    }
  }

  static const _agreement = 'agreement ';

  /// Exams, or UCT's word that there are none. Cards that Ridge cannot read
  /// are an answer too, and are reported as such.
  static bool _isAnswer(String source) {
    if (hasExamCards(source)) return true;

    try {
      return parseExamTimetable(source).isEmpty;
    } on FormatException {
      return false;
    }
  }

  @override
  void close() {
    if (_closed) return;

    _closed = true;
    _http.close();
    if (_page.value case final controller?) {
      unawaited(
        controller
            .loadRequest(Uri.parse('about:blank'))
            .catchError((Object _) {}),
      );
    }
    _timeout?.cancel();
    _signInCheck?.cancel();
    if (!_result.isCompleted) {
      _result.completeError(StateError('Session closed'));
    }
  }
}
