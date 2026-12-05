import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../core/uct_sso.dart';
import '../../data/amathuba/amathuba_overview.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_refresh.dart';
import '../../ui/ridge_select.dart';
import '../services/uct_web_page.dart';
import 'amathuba_overview.dart';
import 'amathuba_work_page.dart';

class AmathubaPage extends StatefulWidget {
  const AmathubaPage({
    super.key,
    this.embedded = false,
    this.preload = false,
    this.scrollController,
    this.client,
  });

  final bool embedded;
  final bool preload;
  final ScrollController? scrollController;
  final AmathubaClient? client;

  @override
  State<AmathubaPage> createState() => _AmathubaPageState();
}

class _AmathubaPageState extends State<AmathubaPage>
    with WidgetsBindingObserver {
  late final client = widget.client ?? AmathubaClient.instance;
  late final overview = AmathubaOverviewController(
    client,
    deferDetails: widget.preload,
  );
  bool restoring = true;
  String? connectionError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    restore();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    overview.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AmathubaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.preload && !widget.preload) {
      overview.showDetails();
      if (!restoring && client.connected && overview.needsRefresh) {
        unawaited(overview.refresh());
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        !widget.preload &&
        client.connected &&
        overview.needsRefresh) {
      overview.refresh();
    }
  }

  Future<void> restore() async {
    try {
      await client.restore();
      if (mounted && client.connected) unawaited(overview.refresh());
    } catch (_) {
      connectionError = 'Couldn’t restore your Amathuba connection. Please try connecting again.';
    }
    if (mounted) setState(() => restoring = false);
  }

  Future<void> connect() async {
    final result = await ridgePush<bool>(
      context,
      _AmathubaLogin(client: client),
    );
    if (mounted && result == true) {
      setState(() => connectionError = null);
      await overview.refresh();
    }
  }

  Future<void> openLearning(Widget page) async {
    await ridgePush(context, page);
    if (!mounted) return;
    if (!client.connected) {
      overview.clear();
      setState(() {});
    }
  }

  Future<void> disconnect() async {
    await client.disconnect();
    if (!mounted) return;

    overview.clear();
    setState(() => connectionError = null);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.preload) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: overview,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('Amathuba'),
          automaticallyImplyLeading: !widget.embedded,
          actions: [
            if (client.connected)
              IconButton(
                tooltip: 'Refresh learning overview',
                onPressed: overview.refreshing ? null : overview.refresh,
                icon: const Icon(Icons.sync),
              ),
            RidgeActionMenu<String>(
              label: 'Amathuba options',
              onSelected: (value) {
                if (value == 'website') {
                  openLearning(
                    const UctWebPage(
                      title: 'Amathuba',
                      url: 'https://amathuba.uct.ac.za/d2l/home',
                    ),
                  );
                } else if (value == 'disconnect') {
                  disconnect();
                }
              },
              options: [
                const RidgeOption(
                  'website',
                  'Open Amathuba website',
                  icon: Icons.open_in_new_rounded,
                ),
                if (client.connected)
                  const RidgeOption(
                    'disconnect',
                    'Disconnect Amathuba',
                    icon: Icons.link_off_rounded,
                    destructive: true,
                  ),
              ],
            ),
          ],
        ),
        body: _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final content = ListView(
      key: const PageStorageKey('amathuba-overview'),
      controller: widget.scrollController,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        widget.embedded ? 110 + MediaQuery.paddingOf(context).bottom : 28,
      ),
      children: [
        Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: restoring
                ? const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: RidgeLoader()),
                  )
                : !client.connected
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Your learning,\nin one place.',
                        style: RidgeType.display(38, color: context.rc.ink),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Courses, announcements, deadlines and conversations. Connect Amathuba to bring them together.',
                      ),
                      if (connectionError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Text(connectionError!),
                        ),
                      const SizedBox(height: 24),
                      RidgeButton(
                        label: 'Connect Amathuba',
                        icon: Icons.link,
                        onPressed: connect,
                      ),
                    ],
                  )
                : AmathubaOverview(
                    controller: overview,
                    open: openLearning,
                    openWork: (filter) => openLearning(
                      AmathubaWorkPage(
                        client: client,
                        initialItems: overview.workPreview,
                        pendingItems: overview.fullWork(),
                        initialFilter: filter,
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
    if (restoring || !client.connected) return content;

    return RidgeRefresh(
      onRefresh: overview.refresh,
      refreshing: overview.refreshing,
      progressPercent: overview.refreshPercent,
      refreshLabel: overview.lastSynced == null
          ? 'Loading Amathuba'
          : 'Refreshing Amathuba',
      child: content,
    );
  }
}

/// Web UI is used only for first-party interactive authentication. Assignment
/// data is fetched by the native API client, never scraped from the website.
class _AmathubaLogin extends StatefulWidget {
  const _AmathubaLogin({required this.client});

  final AmathubaClient client;

  @override
  State<_AmathubaLogin> createState() => _AmathubaLoginState();
}

class _AmathubaLoginState extends State<_AmathubaLogin> {
  final request = AmathubaAuthRequest();
  late final WebViewController controller;
  bool authorizing = false;
  bool exchanging = false;
  String? error;

  @override
  void initState() {
    super.initState();
    controller = WebViewController()
      ..setUserAgent(uctBrowserUserAgent)
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (url) {
            final uri = Uri.tryParse(url);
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
              setState(
                () =>
                    error = 'Sign-in couldn’t load. Retry when you’re online.',
              );
            }
          },
        ),
      )
      ..loadRequest(Uri.parse('https://amathuba.uct.ac.za/d2l/login'));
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
          error = e is AmathubaException
              ? e.message
              : 'Couldn’t complete sign-in. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Connect Amathuba'),
      actions: [
        PopupMenuButton<VoidCallback>(
          enabled: !exchanging,
          onSelected: (action) => action(),
          itemBuilder: (_) => [
            PopupMenuItem(
              value: authorize,
              child: const Text('Continue connection'),
            ),
          ],
        ),
      ],
    ),
    body: Column(
      children: [
        if (error case final message?)
          Padding(padding: const EdgeInsets.all(16), child: Text(message)),
        if (exchanging) const RidgeLoader(width: 31, height: 14),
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
