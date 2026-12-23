import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../core/screen_privacy.dart';
import '../../core/uct_sso.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_select.dart';
import 'amathuba_account.dart';
import 'learning_content.dart';

/// Lets the student sign in on Amathuba's own page. Answers whether they did.
/// Whose account it is then has to be asked with [AmathubaAccount.identify].
Future<bool> signInToAmathuba(
  BuildContext context,
  AmathubaClient client,
) async {
  // Nothing of the last student shows while the next one is signing in.
  unawaited(AmathubaAccount.instance.ended());
  final done = await ridgePush<bool>(context, _AmathubaSignIn(client: client));
  return done == true;
}

/// The same out of a text whose pictures or files Amathuba gives only to its
/// own web sign-in. They are asked for again afterwards.
Future<bool> signInAgain(BuildContext context, AmathubaClient client) async {
  final done = await signInToAmathuba(context, client);
  await AmathubaAccount.instance.identify(client, again: done);
  client.courseFiles.askAgain(signedIn: done);
  return done;
}

/// Web UI is used only for first-party interactive authentication. Assignment
/// data is fetched by the native API client, never scraped from the website.
class _AmathubaSignIn extends StatefulWidget {
  const _AmathubaSignIn({required this.client});

  final AmathubaClient client;

  @override
  State<_AmathubaSignIn> createState() => _AmathubaSignInState();
}

class _AmathubaSignInState extends State<_AmathubaSignIn> {
  final request = AmathubaAuthRequest();
  late final WebViewController controller;
  bool authorizing = false;
  bool exchanging = false;
  String? error;

  /// Of the page that is showing, not of one that is still on its way.
  String host = '';

  /// The site whose page has finished loading. Null while one is on its way.
  String? loadedHost;
  double? progress = 0;

  @override
  void initState() {
    super.initState();
    controller = WebViewController()
      ..setUserAgent(uctBrowserUserAgent)
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onUrlChange: (change) {
            final uri = Uri.tryParse(change.url ?? '');
            if (mounted) {
              setState(() => host = uri?.scheme == 'https' ? uri!.host : '');
            }
          },
          onProgress: (value) {
            if (mounted) {
              setState(() => progress = value >= 100 ? null : value / 100);
            }
          },
          onPageStarted: (_) {
            if (mounted) setState(() => loadedHost = null);
          },
          onPageFinished: (url) {
            final uri = Uri.tryParse(url);
            if (mounted && error == null && uri?.scheme == 'https') {
              setState(() => loadedHost = uri!.host);
            }
            if (!authorizing &&
                uri?.host == 'amathuba.uct.ac.za' &&
                uri!.path.startsWith('/d2l/home')) {
              authorize();
            }
          },
          onNavigationRequest: (navigation) {
            final uri = Uri.tryParse(navigation.url);
            if (uri == null) return NavigationDecision.prevent;
            if (request.isCallback(uri)) {
              if (!exchanging) unawaited(exchange(uri));
              return NavigationDecision.prevent;
            }
            return uri.scheme == 'https' || navigation.url == 'about:blank'
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onWebResourceError: (event) {
            if (mounted && event.isForMainFrame == true) {
              setState(() => error = learningError(Trouble.offline));
            }
          },
        ),
      );
    unawaited(_begin());
  }

  Future<void> _begin() async {
    await widget.client.forgetWebSignIn();
    if (!mounted) return;
    await controller.loadRequest(
      Uri.parse('https://amathuba.uct.ac.za/d2l/login'),
    );
  }

  void authorize() {
    authorizing = true;
    controller.loadRequest(request.url);
  }

  Future<void> exchange(Uri uri) async {
    setState(() {
      exchanging = true;
      error = null;
    });
    try {
      await widget.client.signIn(request, uri);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          exchanging = false;
          error = learningError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PrivateScreen(
    child: SignInHelp(
      account: RidgeAccount.amathuba,
      host: loadedHost,
      builder: _frame,
    ),
  );

  Widget _frame(BuildContext context, Widget? help) => RidgeWebPage(
    title: 'Sign in to Amathuba',
    close: true,
    host: host.isEmpty ? null : host,
    progress: exchanging ? .9 : progress,
    actions: [
      RidgeActionMenu<String>(
        label: 'Sign-in options',
        onSelected: (_) => authorize(),
        options: [
          if (!exchanging)
            const RidgeOption(
              'continue',
              'Continue signing in',
              icon: PhosphorIconsRegular.arrowRight,
            ),
        ],
      ),
    ],
    onReload: exchanging
        ? null
        : () {
            setState(() => error = null);
            controller.reload();
          },
    bottom: exchanging
        ? Text('Signed in. Opening Amathuba.', style: context.type.meta)
        : help,
    child: Column(
      children: [
        if (error case final message?)
          Padding(
            padding: const EdgeInsets.all(RidgeSpace.l),
            child: RidgeNote(message, tone: RidgeTone.error),
          ),
        Expanded(child: WebViewWidget(controller: controller)),
      ],
    ),
  );
}
