import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../api/portal/student_portal.dart';
import '../../core/screen_privacy.dart';
import '../../core/uct_sso.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';

/// How a visit to UCT's sign-in page ended.
enum SignInResult {
  signedIn,

  /// Closed by the student, which needs no comment.
  closed,

  /// Closed after the page did not load.
  unreachable,
}

/// UCT's own sign-in, for students and staff. Pops true when signed in, and
/// false when it was left because the page did not load.
class StudentLoginPage extends StatefulWidget {
  const StudentLoginPage({super.key, required this.portal});

  final StudentPortal portal;

  /// The way in from anywhere. Comes back to the page it was called from.
  static Future<SignInResult> open(
    BuildContext context,
    StudentPortal portal,
  ) async => switch (await ridgePush<bool>(
    context,
    StudentLoginPage(portal: portal),
  )) {
    true => SignInResult.signedIn,
    false => SignInResult.unreachable,
    null => SignInResult.closed,
  };

  @override
  State<StudentLoginPage> createState() => _StudentLoginPageState();
}

class _StudentLoginPageState extends State<StudentLoginPage> {
  late final WebViewController controller;
  Timer? poll;
  bool verifying = false;
  int progress = 0;
  String host = 'uct.ombiel.co.uk';

  /// The site whose page is on screen. Null until it has finished loading, so
  /// the lock never vouches for an address that was only asked for.
  String? loadedHost;
  String? error;

  /// Back at the portal for a while, and it still names no student or member
  /// of staff. The student may have to finish a step on the page.
  bool stalled = false;
  Timer? stall;

  static const _portalHost = 'uct.ombiel.co.uk';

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
              setState(() {
                loadedHost = null;
                stalled = false;
                error = Trouble.offline.words();
              });
            }
          },
          onPageStarted: (_) {
            stall?.cancel();
            if (mounted) {
              setState(() {
                loadedHost = null;
                stalled = false;
              });
            }
          },
          onPageFinished: (url) {
            final uri = Uri.tryParse(url);
            if (mounted && error == null && uri?.scheme == 'https') {
              setState(() => loadedHost = uri!.host);
              stall?.cancel();
              if (uri!.host == _portalHost) {
                stall = Timer(const Duration(seconds: 12), () {
                  if (mounted) setState(() => stalled = true);
                });
              }
            }
            verify();
          },
        ),
      )
      ..loadRequest(Uri.parse(studentLoginUrl));
    poll = Timer.periodic(const Duration(seconds: 3), (_) => verify());
  }

  Future<void> verify() async {
    if (verifying || !mounted || host != _portalHost) return;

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

  void reload() {
    setState(() => error = null);
    controller.reload();
  }

  void restart() {
    setState(() {
      error = null;
      stalled = false;
    });
    controller.loadRequest(Uri.parse(studentLoginUrl));
  }

  @override
  void dispose() {
    poll?.cancel();
    stall?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: error == null,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) Navigator.pop(context, false);
    },
    child: PrivateScreen(
      child: SignInFrame(
        host: loadedHost,
        progress: progress,
        error: error,
        onReload: reload,
        onRestart: stalled ? restart : null,
        child: WebViewWidget(controller: controller),
      ),
    ),
  );
}

/// What surrounds UCT's own sign-in page: whose page it is, and what to type
/// while it asks.
class SignInFrame extends StatelessWidget {
  const SignInFrame({
    super.key,
    required this.progress,
    required this.onReload,
    required this.child,
    this.host,
    this.error,
    this.onRestart,
  });

  final String? host;

  /// 0 to 100.
  final int progress;
  final String? error;
  final VoidCallback onReload;

  /// Set when UCT's page has finished without naming an account.
  final VoidCallback? onRestart;
  final Widget child;

  /// With a keyboard open on a small screen, the form needs every line.
  bool _tight(MediaQueryData media) =>
      media.viewInsets.bottom > 0 &&
      media.size.height - media.viewPadding.vertical - media.viewInsets.bottom <
          420;

  @override
  Widget build(BuildContext context) => SignInHelp(
    account: RidgeAccount.uct,
    host: error == null ? host : null,
    builder: (context, help) => _frame(context, switch (onRestart) {
      _ when error != null => null,
      // A page that got stuck has no form, so there the way out stays.
      final restart? when !_tight(MediaQuery.of(context)) => RidgeNote(
        'Finish the step above, or start again.',
        title: 'Not signed in yet',
        tone: RidgeTone.caution,
        action: 'Start again',
        onAction: restart,
      ),
      null => help,
      _ => null,
    }),
  );

  Widget _frame(BuildContext context, Widget? bottom) => RidgeWebPage(
    title: 'Sign in with UCT',
    host: host,
    close: true,
    progress: progress < 100 && error == null ? progress / 100 : null,
    onReload: onReload,
    bottom: bottom,
    child: Stack(
      children: [
        // Kept underneath so that reloading continues the same visit.
        Positioned.fill(
          child: Offstage(offstage: error != null, child: child),
        ),
        if (error != null)
          Positioned.fill(
            child: Center(
              child: SingleChildScrollView(
                child: RidgeEmpty(
                  title: 'Couldn’t load UCT’s sign-in page',
                  message: error!,
                  action: RidgeButton(label: 'Try again', onPressed: onReload),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
