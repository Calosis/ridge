import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../theme/ridge_theme.dart';
import '../campus_landscape.dart';
import 'ridge_adaptive.dart';
import 'ridge_buttons.dart';
import 'ridge_messages.dart';

/// The frame around every web view: UCT sign-in, Outlook, Amathuba and other
/// services, and around a document in `RidgeViewer`. A slim bar that says whose
/// page this is, and nothing that folds.
///
/// It only draws. The page that owns the web view keeps its host and redirect
/// checks and passes in the address it has verified.
class RidgeWebPage extends StatelessWidget {
  const RidgeWebPage({
    super.key,
    required this.title,
    required this.child,
    this.host,
    this.progress,
    this.onReload,
    this.onStop,
    this.actions = const [],
    this.onBack,
    this.close = false,
    this.bottom,
    this.titleLines = 1,
    this.toEdge = false,
  });

  final String title;
  final int titleLines;

  /// The verified host, such as "login.uct.ac.za". Shown with a lock.
  final String? host;

  /// 0 to 1 while loading. Null once the page has loaded.
  final double? progress;
  final VoidCallback? onReload;

  /// In the place of [onReload] while something is on its way.
  final VoidCallback? onStop;

  /// Extra [RidgeRoundButton]s before reload.
  final List<Widget> actions;

  /// Runs instead of leaving the page, for example to go back inside the site.
  final VoidCallback? onBack;
  final bool close;

  /// A note or button under the web view.
  final Widget? bottom;

  /// Lets [child] run to the edges of the screen, under the phone's own bars.
  /// It keeps what is read or tapped clear of them itself.
  final bool toEdge;

  /// The web view, or a RidgeEmpty when it failed.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final loading = progress != null;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          (context.isNight
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              ),
      child: Scaffold(
        body: SafeArea(
          left: !toEdge,
          right: !toEdge,
          bottom: !toEdge,
          child: Column(
            children: [
              SafeArea(
                top: false,
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: Row(
                    children: [
                      if (onBack != null || !RidgePane.isRoot(context)) ...[
                        RidgeRoundButton(
                          icon: close
                              ? PhosphorIconsRegular.x
                              : PhosphorIconsRegular.arrowLeft,
                          label: close ? 'Close' : 'Back',
                          onTap: onBack ?? () => Navigator.maybePop(context),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                title,
                                maxLines: titleLines,
                                overflow: TextOverflow.ellipsis,
                                style: context.type.lead,
                              ),
                            ),
                            if (host != null)
                              Row(
                                children: [
                                  Icon(
                                    PhosphorIconsFill.lockSimple,
                                    size: 12,
                                    color: c.ink3,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      host!,
                                      style: context.type.micro,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                      for (final action in actions) ...[
                        const SizedBox(width: RidgeSpace.s),
                        action,
                      ],
                      if (loading && onStop != null) ...[
                        const SizedBox(width: RidgeSpace.s),
                        RidgeRoundButton(
                          icon: PhosphorIconsRegular.x,
                          label: 'Stop loading',
                          onTap: onStop,
                        ),
                      ] else if (onReload != null) ...[
                        const SizedBox(width: RidgeSpace.s),
                        RidgeRoundButton(
                          icon: PhosphorIconsRegular.arrowClockwise,
                          // plain: what every browser calls this button
                          label: 'Reload',
                          onTap: loading ? null : onReload,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Semantics(
                label: loading ? 'Loading page' : null,
                child: SizedBox(
                  height: 2,
                  width: double.infinity,
                  child: Stack(
                    children: [
                      Positioned.fill(child: ColoredBox(color: c.line)),
                      AnimatedOpacity(
                        opacity: loading ? 1 : 0,
                        duration: RidgeMotion.standard,
                        child: AnimatedFractionallySizedBox(
                          duration: context.reduceMotion
                              ? Duration.zero
                              : RidgeMotion.standard,
                          curve: RidgeMotion.curve,
                          alignment: AlignmentDirectional.centerStart,
                          widthFactor: (progress ?? 1).clamp(.06, 1).toDouble(),
                          heightFactor: 1,
                          child: ColoredBox(color: c.link),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(child: child),
              if (bottom != null)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: RidgeSpace.gutter,
                      vertical: RidgeSpace.m,
                    ),
                    child: bottom,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Covers a web view until it has something to show, so that opening a service
/// at night does not flash white, and again if the page fails.
class WebPageStage extends StatelessWidget {
  const WebPageStage({
    super.key,
    required this.waiting,
    required this.failure,
    required this.onRetry,
    required this.onBrowser,
    this.onStop,
    required this.child,
  });

  final bool waiting;
  final String? failure;
  final VoidCallback onRetry;
  final VoidCallback onBrowser;

  /// Leaves a page that does not come. Offered with [onRetry] when it is slow:
  /// UCT's site lets a request wait now and then, and answers the next one.
  final VoidCallback? onStop;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ExcludeSemantics(excluding: waiting || failure != null, child: child),
      IgnorePointer(
        ignoring: !waiting && failure == null,
        child: AnimatedSwitcher(
          duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
          child: failure != null
              ? ColoredBox(
                  key: const ValueKey('failed'),
                  color: context.rc.canvas,
                  child: Center(
                    child: SingleChildScrollView(
                      child: RidgeEmpty(
                        title: 'This page didn’t load',
                        message: failure!,
                        action: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            RidgeButton(label: 'Try again', onPressed: onRetry),
                            const SizedBox(height: 4),
                            RidgeButton(
                              label: 'Open in browser',
                              icon: PhosphorIconsRegular.arrowUpRight,
                              variant: RidgeButtonStyle.quiet,
                              onPressed: onBrowser,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              : waiting
              ? ColoredBox(
                  key: const ValueKey('waiting'),
                  color: context.rc.canvas,
                  child: onStop == null
                      ? const Center(child: RidgeLoader())
                      : _Waiting(onRetry: onRetry, onStop: onStop!),
                )
              : const SizedBox.shrink(),
        ),
      ),
    ],
  );
}

/// The wait for a page. After a while it says so, with two ways on.
class _Waiting extends StatefulWidget {
  const _Waiting({required this.onRetry, required this.onStop});

  final VoidCallback onRetry;
  final VoidCallback onStop;

  @override
  State<_Waiting> createState() => _WaitingState();
}

class _WaitingState extends State<_Waiting> {
  bool slow = false;
  Timer? _patience;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  void _wait() {
    _patience?.cancel();
    _patience = Timer(
      const Duration(seconds: 6),
      () => setState(() => slow = true),
    );
  }

  @override
  void dispose() {
    _patience?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(RidgeSpace.gutter),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const RidgeLoader(),
          if (slow) ...[
            const SizedBox(height: RidgeSpace.l),
            Semantics(
              liveRegion: true,
              child: Text(
                'This page is taking its time.',
                textAlign: TextAlign.center,
                style: context.type.body.copyWith(color: context.rc.ink2),
              ),
            ),
            const SizedBox(height: RidgeSpace.m),
            RidgeButton(
              label: 'Try again',
              variant: RidgeButtonStyle.tonal,
              onPressed: () {
                setState(() => slow = false);
                _wait();
                widget.onRetry();
              },
            ),
            const SizedBox(height: 4),
            RidgeButton(
              label: 'Stop',
              variant: RidgeButtonStyle.quiet,
              onPressed: widget.onStop,
            ),
          ],
        ],
      ),
    ),
  );
}

/// The platform's web view for [controller], as it has to be drawn on Android.
Widget ridgeWebView(WebViewController controller) =>
    controller.platform is AndroidWebViewController
    ? WebViewWidget.fromPlatformCreationParams(
        params: AndroidWebViewWidgetCreationParams(
          controller: controller.platform,
          displayWithHybridComposition: true,
        ),
      )
    : WebViewWidget(controller: controller);
