import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../api/mail/outlook_client.dart';
import '../../api/portal/student_portal.dart';
import '../../core/screen_privacy.dart';
import '../../core/uct_sso.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart' show openLink;
import '../../ui/ridge_components.dart';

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
  String host = _portalHost;

  /// The site whose page has finished loading. Null while one is on its way.
  String? loadedHost;
  String? error;

  static const _portalHost = 'uct.ombiel.co.uk';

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
          onPageStarted: (_) {
            if (mounted) setState(() => loadedHost = null);
          },
          onPageFinished: (url) {
            if (mounted && error == null) {
              setState(() => loadedHost = Uri.tryParse(url)?.host);
            }
            verify();
          },
          onWebResourceError: (e) {
            if (e.isForMainFrame == true && mounted) {
              setState(
                () => error =
                    'Outlook didn’t load. Check your connection and try again.',
              );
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
          () => error = 'Your UCT sign-in ended or changed. Close this and sign in again.',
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
    if (!connecting || !valid || checking || complete || host != _portalHost) {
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
          () => error =
              'Finish signing in and allow Ridge to read your mail, then try '
              'again.',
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

  void reload() {
    setState(() => error = null);
    controller.reload();
  }

  @override
  Widget build(BuildContext context) => PrivateScreen(
    // Only while a password can be typed. Reading mail can be captured.
    active: connecting || isPasswordAddress(host),
    child: SignInHelp(
      account: RidgeAccount.outlook,
      host: connecting ? loadedHost : null,
      builder: _frame,
    ),
  );

  Widget _frame(BuildContext context, Widget? help) => RidgeWebPage(
    title: connecting ? 'Sign in to Outlook' : 'Outlook',
    host: valid ? host : null,
    progress: valid && progress < 100 ? progress / 100 : null,
    onReload: valid ? reload : null,
    bottom: !connecting || !valid
        ? null
        // Anywhere else there is nothing to continue with yet.
        : loadedHost == _portalHost
        ? RidgeButton(
            label: 'Continue',
            expand: true,
            onPressed: () => verify(manual: true),
          )
        : help,
    child: !valid
        ? RidgeEmpty(
            title: 'Sign in again',
            message: error ?? 'Sign in to UCT again to continue.',
            action: RidgeButton(
              label: 'Close this page',
              variant: RidgeButtonStyle.tonal,
              onPressed: () => Navigator.maybePop(context),
            ),
          )
        : Column(
            children: [
              if (error case final message?)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: RidgeSpace.gutter,
                    vertical: RidgeSpace.m,
                  ),
                  child: RidgeNote(
                    message,
                    tone: RidgeTone.caution,
                    action: 'Try again',
                    onAction: reload,
                  ),
                ),
              Expanded(child: WebViewWidget(controller: controller)),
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
