import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/uct_sso.dart';
import '../../data/amathuba/course_address.dart';
import '../transport/request_log.dart';

/// What Amathuba answered to its own web sign-in. [ended] is the last address
/// on the way, or null when that way left Amathuba.
typedef AmathubaWebAnswer = ({
  int status,
  Uri? ended,
  String type,
  Uint8List? body,
  bool tooBig,
});

/// Removes the sign-in the student made on Amathuba's own pages, also at the
/// service Ridge gets its token from, and nothing of UCT's. Answers whether it
/// is gone from both for certain.
Future<bool> removeAmathubaWebSignIn() async {
  try {
    final left = await const MethodChannel('ridge/session')
        .invokeListMethod<String>('clearAmathubaSession');
    if (left == null) return false;
    logAnswer(
      'web sign-in removed',
      left.isEmpty ? 'yes' : 'left at ${left.join(' and ')}',
    );
    return left.isEmpty;
  } catch (error) {
    // Without a browser there is none, but nobody can say so for certain.
    logAnswer('web sign-in removed', error);
    return false;
  }
}

/// Reads one address of Amathuba after another with the sign-in the student
/// made on Amathuba's own pages.
abstract interface class AmathubaWebFiles {
  Future<AmathubaWebAnswer> read(Uri address, {required int maxBytes});
  void close();
}

/// Asks from an empty page that belongs to Amathuba, so that the browser itself
/// adds the sign-in it has. Ridge never sees that sign-in, and no page of
/// Amathuba is opened. The browser refuses every address outside Amathuba, also
/// one it is sent on to, and keeps no copy.
class HiddenAmathubaPage implements AmathubaWebFiles {
  HiddenAmathubaPage();

  static const _patience = Duration(seconds: 30);

  static const _read = r'''
async (id, address, most) => {
  const say = answer => RidgeFiles.postMessage(JSON.stringify({id, ...answer}));
  try {
    const answer = await fetch(address, {
      mode: 'same-origin', credentials: 'same-origin', redirect: 'follow',
      cache: 'no-store', referrerPolicy: 'no-referrer',
    });
    const facts = {
      status: answer.status, ended: answer.url,
      type: answer.headers.get('content-type') || '',
    };
    const stop = more => {
      if (answer.body) answer.body.cancel();
      say({...facts, ...more});
    };
    if (answer.status !== 200 || facts.type.includes('text/html')) return stop({});
    if (Number(answer.headers.get('content-length') || 0) > most) {
      return stop({tooBig: true});
    }
    const parts = [], reader = answer.body.getReader();
    for (let size = 0; ;) {
      const {done, value} = await reader.read();
      if (done) break;
      size += value.length;
      if (size > most) {
        reader.cancel();
        return say({...facts, tooBig: true});
      }
      parts.push(value);
    }
    const file = new FileReader();
    file.onload = () => say({...facts, body: file.result.split(',')[1] || ''});
    file.onerror = () => say({});
    file.readAsDataURL(new Blob(parts));
  } catch (_) {
    say({});
  }
}
''';

  WebViewController? _controller;
  Completer<void>? _ready;
  Completer<Map<String, dynamic>>? _answer;
  Future<void> _before = Future.value();
  int _id = 0;
  bool _closed = false;

  Future<WebViewController> _open() async {
    if (_controller case final controller?) {
      await _ready!.future;
      return controller;
    }

    final ready = _ready = Completer<void>();
    final controller = _controller = WebViewController();
    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await controller.setUserAgent(uctBrowserUserAgent);
    await controller.addJavaScriptChannel(
      'RidgeFiles',
      onMessageReceived: (message) => _said(message.message),
    );
    await controller.setNavigationDelegate(
      NavigationDelegate(
        // Nothing is ever opened here.
        onNavigationRequest: (request) =>
            request.url == 'about:blank' ||
                request.url == '${CourseAddress.origin}'
            ? NavigationDecision.navigate
            : NavigationDecision.prevent,
        onPageFinished: (_) {
          if (!ready.isCompleted) ready.complete();
        },
      ),
    );
    await controller.loadHtmlString(
      '<!doctype html><title>Ridge</title>',
      baseUrl: '${CourseAddress.origin}',
    );
    await ready.future.timeout(_patience);
    return controller;
  }

  void _said(String message) {
    final Object? said;
    try {
      said = jsonDecode(message);
    } on FormatException {
      return;
    }
    final answer = _answer;
    if (said is Map<String, dynamic> &&
        said['id'] == _id &&
        answer != null &&
        !answer.isCompleted) {
      answer.complete(said);
    }
  }

  @override
  Future<AmathubaWebAnswer> read(Uri address, {required int maxBytes}) async {
    if (!CourseAddress.allows(address)) {
      throw ArgumentError.value(address.host, 'address', 'Not Amathuba');
    }

    // One at a time.
    final before = _before, done = Completer<void>();
    _before = done.future;
    await before;
    try {
      if (_closed) throw TimeoutException('The page closed');
      final controller = await _open();
      final answer = _answer = Completer();
      final id = ++_id;
      await controller.runJavaScript(
        'void ($_read)($id, ${jsonEncode('$address')}, $maxBytes)',
      );
      final said = await answer.future.timeout(_patience);
      final ended = Uri.tryParse(said['ended'] as String? ?? '');
      return (
        status: said['status'] as int? ?? 0,
        ended: ended != null && CourseAddress.isAmathuba(ended) ? ended : null,
        type: said['type'] as String? ?? '',
        body: switch (said['body']) {
          final String body => base64Decode(body),
          _ => null,
        },
        tooBig: said['tooBig'] == true,
      );
    } finally {
      _answer = null;
      done.complete();
    }
  }

  @override
  void close() {
    if (_closed) return;

    _closed = true;
    if (_answer case final answer? when !answer.isCompleted) {
      answer.completeError(TimeoutException('The page closed'));
    }
    unawaited(
      _controller
          ?.loadRequest(Uri.parse('about:blank'))
          .catchError((Object _) {}),
    );
    _controller = null;
  }
}
