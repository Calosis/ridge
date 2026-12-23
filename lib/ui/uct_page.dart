import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../api/documents/public_pages.dart';
import '../core/uct_sso.dart';
import '../data/trouble.dart';
import 'common.dart';
import 'ridge_components.dart';
import 'ridge_navigation.dart';

/// A page that UCT publishes for everybody, inside Ridge. `openLink` opens it.
///
/// The web view shares its cookies with the student's sign-in, so only what
/// [PublicPages.has] accepts gets into it, by a link, a redirect, a new window
/// or a form. A file opens in `RidgeViewer`, anything else where `openLink`
/// takes it. The page has no way to talk to Ridge or to read a file.
///
/// Services go through UCT's sign-in and have `UctWebPage`.
class UctPage extends StatefulWidget {
  const UctPage({super.key, required this.address, this.title});

  final Uri address;

  /// Until the page says what it is called.
  final String? title;

  static Future<void> open(
    BuildContext context,
    Uri address, {
    String? title,
  }) => ridgePush<void>(context, UctPage(address: address, title: title));

  @override
  State<UctPage> createState() => _UctPageState();
}

class _UctPageState extends State<UctPage> {
  static const _native = MethodChannel('ridge/page');

  late final WebViewController controller;

  /// The page on the screen, or the first one while it is on its way.
  late Uri shown = widget.address;

  /// Where Back leads out. A page that sends people on by itself does so at
  /// once, so for a moment the next one still counts as the first.
  late Uri first = widget.address;
  bool arriving = true;
  Timer? _arrival;

  /// There is something to see.
  bool ready = false;
  bool loading = true;
  bool left = false;
  int progress = 0;
  String? title;
  String? failure;

  /// The last address that was asked for, and how often without a page.
  Uri? _asked;
  int _times = 0;

  @override
  void initState() {
    super.initState();
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(uctBrowserUserAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: _request,
          onPageStarted: _started,
          onUrlChange: (change) => _moved(Uri.tryParse(change.url ?? '')),
          onProgress: _progress,
          onPageFinished: (_) => _finished(),
          onWebResourceError: _failed,
        ),
      );
    if (controller.platform case final AndroidWebViewController android) {
      android
        ..setAllowFileAccess(false)
        ..setAllowContentAccess(false)
        ..setGeolocationEnabled(false)
        ..setMixedContentMode(MixedContentMode.neverAllow);
    }
    controller.loadRequest(widget.address);
  }

  @override
  void dispose() {
    _arrival?.cancel();
    if (loading) unawaited(_halt());
    super.dispose();
  }

  bool get _atFirst => shown.removeFragment() == first.removeFragment();

  /// Every address on the way comes by here before it is asked for, except the
  /// target of a form: see [_started].
  NavigationDecision _request(NavigationRequest request) {
    final address = Uri.tryParse(request.url);
    if (!request.isMainFrame) {
      return address?.scheme == 'http'
          ? NavigationDecision.prevent
          : NavigationDecision.navigate;
    }
    if (request.url == 'about:blank') return NavigationDecision.navigate;
    final uri = PublicPages.secure(address);
    if (uri == null || !mounted) return NavigationDecision.prevent;

    _times = uri == _asked ? _times + 1 : 1;
    _asked = uri;
    if (!PublicPages.has(uri)) {
      _leave(uri);
      return NavigationDecision.prevent;
    }
    // A download asks for its address again and again, and never is a page.
    if (_times > 2) {
      _leave(uri, asPage: true);
      return NavigationDecision.prevent;
    }
    if (!ready || uri.removeFragment() != shown.removeFragment()) {
      setState(() {
        loading = true;
        progress = 0;
      });
    }
    if (address!.scheme == 'http') {
      controller.loadRequest(uri);
      return NavigationDecision.prevent;
    }
    return NavigationDecision.navigate;
  }

  void _started(String url) {
    final uri = Uri.tryParse(url);
    if (!mounted ||
        uri == null ||
        !uri.isScheme('http') && !uri.isScheme('https')) {
      return;
    }
    if (!PublicPages.has(uri)) return _comeBack(uri);
    _times = 0;
    setState(() {
      loading = true;
      failure = null;
    });
    _moved(uri);
  }

  void _moved(Uri? uri) {
    if (!mounted || uri == null || !PublicPages.has(uri)) return;
    setState(() {
      shown = uri;
      if (arriving) first = uri;
    });
  }

  void _progress(int now) {
    if (!mounted) return;
    setState(() => progress = now);
    if (now >= 70) _show();
  }

  void _show() {
    if (failure != null || ready) return;
    setState(() => ready = true);
    _arrival ??= Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => arriving = false);
    });
  }

  Future<void> _finished() async {
    if (!mounted) return;
    setState(() {
      loading = false;
      progress = 100;
    });
    _show();
    // "Fees | University of Cape Town"
    final said = (await controller.getTitle())?.split('|').first.trim() ?? '';
    if (mounted && said.isNotEmpty) setState(() => title = said);
  }

  void _failed(WebResourceError error) {
    if (!mounted || error.isForMainFrame != true) return;
    setState(() {
      loading = false;
      failure = error.errorType == WebResourceErrorType.timeout
          ? Trouble.noAnswer.words()
          : Trouble.offline.words('this page');
    });
  }

  /// Opens [uri] where it belongs. When the way in already led there, there is
  /// no page to come back to, and the frame goes.
  void _leave(Uri uri, {bool asPage = false}) {
    if (left) return;
    final navigator = Navigator.of(context);
    if (ready) {
      setState(() => loading = false);
    } else {
      left = true;
      navigator.pop();
    }
    unawaited(openLink(navigator.context, '$uri', asPage: asPage));
  }

  /// A form went somewhere else, which nobody asks about before it happens.
  void _comeBack(Uri uri) {
    unawaited(_halt());
    if (ready) {
      unawaited(
        controller.canGoBack().then((can) {
          if (can && mounted) controller.goBack();
        }),
      );
    }
    _leave(uri, asPage: true);
  }

  /// Ends what is still on its way. On Android the page cannot do it itself.
  Future<void> _halt() async {
    try {
      if (controller.platform case final AndroidWebViewController android) {
        await _native.invokeMethod<void>('stop', android.webViewIdentifier);
      } else {
        await controller.runJavaScript('window.stop()');
      }
    } on Exception {
      // Then it arrives after all, by the same rules.
    }
  }

  void _stop() {
    unawaited(_halt());
    setState(() {
      loading = false;
      _times = 0;
    });
  }

  void _again() {
    setState(() {
      failure = null;
      loading = true;
      progress = 0;
    });
    ready ? controller.reload() : controller.loadRequest(shown);
  }

  Future<void> _back() async {
    if (!_atFirst && await controller.canGoBack()) {
      await controller.goBack();
    } else if (mounted) {
      Navigator.pop(context);
    }
  }

  void _browse() => openLink(context, '$shown', outside: true);

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _atFirst,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: RidgeWebPage(
      title: title ?? widget.title ?? 'UCT',
      host: shown.host,
      progress: loading ? progress / 100 : null,
      onBack: _atFirst ? null : _back,
      onReload: _again,
      onStop: ready ? _stop : null,
      actions: [
        RidgeRoundButton(
          icon: PhosphorIconsRegular.arrowUpRight,
          label: 'Open in browser',
          onTap: _browse,
        ),
      ],
      child: WebPageStage(
        waiting: !ready,
        failure: failure,
        onRetry: _again,
        onBrowser: _browse,
        onStop: () => Navigator.pop(context),
        child: ridgeWebView(controller),
      ),
    ),
  );
}
