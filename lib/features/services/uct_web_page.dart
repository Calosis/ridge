import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../core/screen_privacy.dart';
import '../../core/uct_sso.dart';
import '../../data/exams/exam_sync.dart';
import '../../data/trouble.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';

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

  /// The page itself did not load, so there is nothing behind the message.
  String? failure;

  /// The page is there, but Ridge could not use what is on it.
  String? notice;
  String host = '';
  bool hasHistory = false;
  bool _shown = false;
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
            if (!mounted) return;
            setState(() {
              progress = p;
              if (p >= 70 && failure == null) _shown = true;
            });
          },
          onPageStarted: (_) {
            _pageTimeout?.cancel();
            if (mounted) {
              setState(() {
                failure = null;
                notice = null;
                progress = 0;
              });
            }
            if (widget.onPageHtml != null) {
              _pageTimeout = Timer(const Duration(seconds: 30), () {
                if (mounted) {
                  setState(() {
                    progress = 100;
                    failure = 'UCT’s exam site isn’t answering right now. Try again, or go back to your timetable.';
                  });
                }
              });
            }
          },
          onPageFinished: (url) async {
            _pageTimeout?.cancel();
            if (mounted) {
              setState(() {
                progress = 100;
                if (failure == null) _shown = true;
              });
            }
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
                    () => notice = 'Your exams didn’t load from this page.',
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
              setState(() {
                progress = 100;
                failure = Trouble.offline.words('this page');
              });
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

  @override
  void dispose() {
    _pageTimeout?.cancel();
    super.dispose();
  }

  Future<void> back() async {
    if (await controller.canGoBack()) {
      await controller.goBack();
    } else if (mounted && !RidgePane.isRoot(context)) {
      Navigator.pop(context);
    }
  }

  void reload() {
    setState(() {
      failure = null;
      notice = null;
      progress = 0;
    });
    controller.reload();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !hasHistory,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) back();
    },
    // Some services send people to UCT's sign-in on the way.
    child: PrivateScreen(
      active: isPasswordAddress(host),
      child: RidgeWebPage(
        title: widget.title,
        host: host,
        progress: progress < 100 ? progress / 100 : null,
        // Beside a list there is nothing to go back to but the site itself.
        onBack: hasHistory || !RidgePane.isRoot(context) ? back : null,
        onReload: reload,
        actions: [
          if (widget.onPageHtml != null)
            RidgeRoundButton(
              icon: PhosphorIconsRegular.x,
              label: 'Return to exam timetable',
              onTap: () => Navigator.pop(context),
            ),
          RidgeRoundButton(
            icon: PhosphorIconsRegular.arrowUpRight,
            label: 'Open in browser',
            onTap: () => openLink(context, widget.url, outside: true),
          ),
        ],
        bottom: notice == null
            ? null
            : RidgeNote(
                notice!,
                tone: RidgeTone.caution,
                action: 'Try again',
                onAction: reload,
              ),
        child: WebPageStage(
          waiting: !_shown,
          failure: failure,
          onRetry: reload,
          onBrowser: () => openLink(context, widget.url, outside: true),
          // Beside a list there is no page to go back to.
          onStop: RidgePane.isRoot(context)
              ? null
              : () => Navigator.pop(context),
          child: ridgeWebView(controller),
        ),
      ),
    ),
  );
}
