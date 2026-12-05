import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../api/portal/student_portal.dart';
import '../../core/uct_sso.dart';

class StudentLoginPage extends StatefulWidget {
  const StudentLoginPage({super.key, required this.portal});

  final StudentPortal portal;

  @override
  State<StudentLoginPage> createState() => _StudentLoginPageState();
}

class _StudentLoginPageState extends State<StudentLoginPage> {
  late final WebViewController controller;
  Timer? poll;
  bool verifying = false;
  int progress = 0;
  String host = 'uct.ombiel.co.uk';
  String? error;

  @override
  void initState() {
    super.initState();
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      // CampusM's desktop portal supports the same institutional login.
      ..setUserAgent(uctBrowserUserAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (value) {
            if (mounted) setState(() => progress = value);
          },
          onUrlChange: (change) {
            final uri = Uri.tryParse(change.url ?? '');
            if (uri != null && mounted) setState(() => host = uri.host);
          },
          onNavigationRequest: (request) =>
              Uri.tryParse(request.url)?.scheme == 'https' ||
                  request.url == 'about:blank'
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onWebResourceError: (event) {
            if (event.isForMainFrame == true && mounted) {
              setState(
                () => error = 'The sign-in page could not load. Check your connection and retry.',
              );
            }
          },
          onPageFinished: (_) {
            verify();
          },
        ),
      )
      ..loadRequest(Uri.parse(studentLoginUrl));
    poll = Timer.periodic(const Duration(seconds: 3), (_) => verify());
  }

  Future<void> verify() async {
    if (verifying || !mounted || host != 'uct.ombiel.co.uk') return;

    verifying = true;
    try {
      final signedIn = await widget.portal.restore();
      if (!mounted) return;
      if (signedIn) {
        poll?.cancel();
        Navigator.pop(context, true);
      }
    } catch (_) {
      // Keep polling while the browser completes sign-in.
    } finally {
      verifying = false;
    }
  }

  @override
  void dispose() {
    poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('UCT sign-in'),
          Text(host, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Reload sign-in page',
          icon: const Icon(Icons.refresh),
          onPressed: () {
            setState(() => error = null);
            controller.reload();
          },
        ),
      ],
    ),
    body: Column(
      children: [
        if (progress < 100) LinearProgressIndicator(value: progress / 100),
        if (error != null)
          MaterialBanner(
            content: Text(error!),
            actions: [
              TextButton(
                onPressed: () => setState(() => error = null),
                child: const Text('Dismiss'),
              ),
            ],
          ),
        Expanded(
          child: SafeArea(
            top: false,
            child: WebViewWidget(controller: controller),
          ),
        ),
      ],
    ),
  );
}
