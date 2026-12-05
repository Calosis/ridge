import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../core/uct_sso.dart';
import '../../data/exams/exam_sync.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_refresh.dart';

/// The same first-party web applications used by the original app. Platform
/// cookies handle SSO normally; no tokens/passwords are injected or inspected.
class UctWebPage extends StatefulWidget {
  const UctWebPage({
    super.key,
    required this.title,
    required this.url,
    this.onCampusLink,
    this.onPageHtml,
  });

  final String title;
  final String url;
  final void Function(String)? onPageHtml;
  final Future<void> Function(String)? onCampusLink;

  @override
  State<UctWebPage> createState() => _UctWebPageState();
}

class _UctWebPageState extends State<UctWebPage> {
  late final WebViewController controller;
  int progress = 0;
  String? error;
  String host = '';
  bool hasHistory = false;
  bool _compactLoading = false;
  Timer? _pageTimeout;

  @override
  void initState() {
    super.initState();
    final uri = Uri.parse(widget.url);
    host = uri.host;
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(uctBrowserUserAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => progress = p);
          },
          onPageStarted: (_) {
            _pageTimeout?.cancel();
            if (mounted) {
              setState(() {
                error = null;
                progress = 0;
                _compactLoading = false;
              });
            }
            if (widget.onPageHtml != null) {
              _pageTimeout = Timer(const Duration(seconds: 30), () {
                if (mounted) {
                  setState(() {
                    progress = 100;
                    error = 'UCT’s exam page took too long to load. Retry or return to your timetable.';
                  });
                }
              });
            }
          },
          onPageFinished: (url) async {
            _pageTimeout?.cancel();
            if (mounted) setState(() => progress = 100);
            final uri = Uri.tryParse(url);
            if (widget.onPageHtml != null &&
                uri != null &&
                isExamListAddress(uri)) {
              try {
                final raw = await controller.runJavaScriptReturningResult(
                  "location.origin === 'https://examtimetable.uct.ac.za' && "
                  "location.pathname.toLowerCase() === '/studenttimetable_list.aspx' "
                  "? document.documentElement.outerHTML : ''",
                );
                final source = raw is String && raw.startsWith('"')
                    ? jsonDecode(raw) as String
                    : raw.toString();
                if (mounted) widget.onPageHtml!(source);
              } catch (_) {
                if (mounted) {
                  setState(
                    () => error = 'The exam timetable could not be imported. Reload to retry.',
                  );
                }
              }
            }
            if (!mounted) return;
            final value = await controller.canGoBack();
            if (mounted) setState(() => hasHistory = value);
          },
          onUrlChange: (u) {
            if (mounted) {
              setState(() => host = Uri.tryParse(u.url ?? '')?.host ?? host);
            }
          },
          onWebResourceError: (e) {
            if (mounted && e.isForMainFrame == true) {
              _pageTimeout?.cancel();
              progress = 100;
              setState(
                () => error = 'This service couldn’t load. Check your connection and retry.',
              );
            }
          },
          onNavigationRequest: (r) {
            final uri = Uri.tryParse(r.url);
            if (uri == null) return NavigationDecision.prevent;
            if (uri.scheme == 'campusm') {
              widget.onCampusLink?.call(r.url);
              return NavigationDecision.prevent;
            }
            if (['tel', 'mailto', 'sms', 'geo'].contains(uri.scheme)) {
              openLink(context, r.url);
              return NavigationDecision.prevent;
            }
            if (uri.scheme == 'http') {
              controller.loadRequest(uri.replace(scheme: 'https'));
              return NavigationDecision.prevent;
            }
            if (uri.scheme == 'https' &&
                uri.path.toLowerCase().endsWith('.pdf') &&
                r.isMainFrame) {
              openLink(context, r.url);
              return NavigationDecision.prevent;
            }
            return uri.scheme == 'https' || r.url == 'about:blank'
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
        ),
      )
      ..loadRequest(uri);
    unawaited(_observeWebScroll());
    if (controller.platform case final AndroidWebViewController android) {
      android.setOnShowFileSelector((params) async {
        final files = await FilePicker.pickFiles();
        return files
            .where((f) => f.path != null)
            .map((f) => Uri.file(f.path!).toString())
            .toList();
      });
    }
  }

  Future<void> _observeWebScroll() async {
    try {
      await controller.setOnScrollPositionChange((offset) {
        if (mounted && progress < 100 && !_compactLoading && offset.y >= 18) {
          setState(() => _compactLoading = true);
        }
      });
    } on UnimplementedError {
      // The WebView still renders normally on platforms without scroll events.
    }
  }

  @override
  void dispose() {
    _pageTimeout?.cancel();
    super.dispose();
  }

  Future<void> back() async {
    if (await controller.canGoBack()) {
      await controller.goBack();
    } else if (mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !hasHistory,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) back();
    },
    child: Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: back,
          icon: const Icon(Icons.arrow_back),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title),
            Text(host, style: TextStyle(fontSize: 11, color: context.rc.ink2)),
          ],
        ),
        actions: [
          if (widget.onPageHtml != null)
            IconButton(
              tooltip: 'Return to exam timetable',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          IconButton(
            tooltip: 'Open in browser',
            onPressed: () => openLink(context, widget.url),
            icon: const Icon(Icons.open_in_new, size: 20),
          ),
          IconButton(
            tooltip: 'Reload service',
            onPressed: () {
              setState(() => error = null);
              controller.reload();
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RidgeLoadingOverlay(
        visible: progress < 100,
        compact: _compactLoading,
        label: 'Loading ${widget.title}',
        child: Column(
          children: [
            if (error != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: RidgeNote(
                  error!,
                  action: 'Retry',
                  onAction: () {
                    setState(() => error = null);
                    controller.reload();
                  },
                ),
              ),
            Expanded(
              child: controller.platform is AndroidWebViewController
                  ? WebViewWidget.fromPlatformCreationParams(
                      params: AndroidWebViewWidgetCreationParams(
                        controller: controller.platform,
                        displayWithHybridComposition: true,
                      ),
                    )
                  : WebViewWidget(controller: controller),
            ),
          ],
        ),
      ),
    ),
  );
}
