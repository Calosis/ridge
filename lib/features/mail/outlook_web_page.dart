import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../api/mail/outlook_client.dart';
import '../../api/portal/student_portal.dart';
import '../../core/uct_sso.dart';
import '../../ui/common.dart';

/// Uses the same platform cookie store as UCT sign-in. No credentials or form
/// contents are read; OAuth callback tokens remain in memory.
class OutlookWebPage extends StatefulWidget {
  const OutlookWebPage({
    super.key,
    required this.portal,
    this.connection,
    this.url,
  });

  final StudentPortal portal;
  final OutlookClient? connection;
  final String? url;

  @override
  State<OutlookWebPage> createState() => _OutlookWebPageState();
}

class _OutlookWebPageState extends State<OutlookWebPage> {
  late final WebViewController controller;
  late final int generation;
  final nonce = List.generate(
    24,
    (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  Timer? timer;
  bool checking = false;
  bool complete = false;
  int progress = 0;
  String host = 'uct.ombiel.co.uk';
  String? error;

  bool get connecting => widget.connection != null;

  bool get valid =>
      mounted &&
      widget.portal.authenticated &&
      generation == widget.portal.generation;

  @override
  void initState() {
    super.initState();
    generation = widget.portal.generation;
    widget.portal.addListener(sessionChanged);
    final callback = Uri.parse('$portalOrigin/campusm/dlcallback/oauth')
        .replace(
          queryParameters: {
            'uct_mail_state': nonce,
            'sec_auth_context': jsonEncode({
              'orgCode': '283',
              'integrationProfileId': widget.portal.outlookIntegrationProfile,
            }),
          },
        );
    final initial = connecting
        ? Uri.parse(
            '$portalOrigin/cmauth/services/login/283/${widget.portal.outlookIntegrationProfile}',
          ).replace(queryParameters: {'redirect': callback.toString()})
        : mailboxWebUri(widget.url);
    host = initial.host;
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(uctBrowserUserAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (v) {
            if (mounted) setState(() => progress = v);
          },
          onUrlChange: (v) {
            final uri = Uri.tryParse(v.url ?? '');
            if (mounted && uri != null) setState(() => host = uri.host);
          },
          onNavigationRequest: (r) {
            final uri = Uri.tryParse(r.url);
            if (!valid) return NavigationDecision.prevent;
            if (connecting &&
                uri != null &&
                uri.scheme == 'https' &&
                uri.host == 'uct.ombiel.co.uk' &&
                uri.port == 443 &&
                uri.userInfo.isEmpty &&
                uri.path == '/campusm/dlcallback/oauth' &&
                uri.queryParameters['uct_mail_state'] == nonce) {
              final token = uri.queryParameters['access_token'];
              if (token != null && token.isNotEmpty) {
                widget.connection!.useAuthorization(
                  Map<String, dynamic>.from(uri.queryParameters),
                );
                finish();
                return NavigationDecision.prevent;
              }
            }
            if (r.url == 'about:blank') return NavigationDecision.navigate;
            if (uri?.scheme != 'https') return NavigationDecision.prevent;
            final h = uri!.host;
            final allowed =
                h == 'uct.ombiel.co.uk' ||
                h == 'uct.ac.za' ||
                h.endsWith('.uct.ac.za') ||
                h == 'microsoftonline.com' ||
                h.endsWith('.microsoftonline.com') ||
                h == 'microsoft.com' ||
                h.endsWith('.microsoft.com') ||
                h == 'office.com' ||
                h.endsWith('.office.com') ||
                h == 'office365.com' ||
                h.endsWith('.office365.com') ||
                h == 'live.com' ||
                h.endsWith('.live.com') ||
                h.endsWith('.msauth.net') ||
                h.endsWith('.msftauth.net');
            if (allowed) return NavigationDecision.navigate;
            if (!connecting && r.isMainFrame) openLink(context, r.url);
            return NavigationDecision.prevent;
          },
          onPageFinished: (_) => verify(),
          onWebResourceError: (e) {
            if (e.isForMainFrame == true && mounted) {
              setState(() => error = 'The page could not load. Please retry.');
            }
          },
        ),
      )
      ..loadRequest(initial);
    if (connecting) {
      timer = Timer.periodic(const Duration(seconds: 3), (_) => verify());
    }
  }

  void sessionChanged() {
    if (!valid && !complete) {
      timer?.cancel();
      controller.loadRequest(Uri.parse('about:blank'));
      if (mounted) {
        setState(
          () => error =
              'Your UCT session changed. Close this page and sign in again.',
        );
      }
    }
  }

  void finish() {
    if (!valid || complete) return;

    complete = true;
    timer?.cancel();
    Navigator.pop(context, true);
  }

  Future<void> verify({bool manual = false}) async {
    if (!connecting ||
        !valid ||
        checking ||
        complete ||
        host != 'uct.ombiel.co.uk') {
      return;
    }

    checking = true;
    try {
      final value = await widget.portal.outlookAuthorization();
      if (valid) {
        widget.connection!.useAuthorization(value);
        finish();
      }
    } catch (_) {
      if (manual && valid) {
        setState(
          () => error = 'Complete Microsoft sign-in and any requested mailbox permission, then retry. Outlook web is also available.',
        );
      }
    } finally {
      checking = false;
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    widget.portal.removeListener(sessionChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(connecting ? 'Connect Outlook' : 'Outlook web'),
          Text(host, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Reload',
          onPressed: () => controller.reload(),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: Column(
      children: [
        if (progress < 100) LinearProgressIndicator(value: progress / 100),
        if (error != null)
          Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
        Expanded(
          child: valid
              ? WebViewWidget(controller: controller)
              : const Center(child: Text('Sign in to UCT again to continue.')),
        ),
        if (connecting)
          SafeArea(
            top: false,
            child: TextButton(
              onPressed: () => verify(manual: true),
              child: const Text('Done connecting'),
            ),
          ),
      ],
    ),
  );
}

/// Only Outlook message links may be used as an initial web destination.
Uri mailboxWebUri(String? value) {
  final uri = Uri.tryParse(value ?? '');
  if (uri != null &&
      uri.scheme == 'https' &&
      uri.port == 443 &&
      uri.userInfo.isEmpty &&
      (uri.host == 'outlook.office.com' ||
          uri.host == 'outlook.office365.com' ||
          uri.host == 'outlook.cloud.microsoft')) {
    return uri;
  }

  return Uri.parse('https://outlook.office.com/mail/');
}
