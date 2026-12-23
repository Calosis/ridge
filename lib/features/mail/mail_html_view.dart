import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';

/// An inert email document: scripts are disabled and all images are embedded.
/// It has no Graph credentials, JavaScript channel or access to the login DOM.
class MailHtmlView extends StatefulWidget {
  const MailHtmlView({
    super.key,
    required this.document,
    required this.paper,
    this.onScroll,
  });

  final String document;

  /// Shows before the document does, and past its ends.
  final Color paper;

  /// How far down the message the reader is, in logical pixels.
  final ValueChanged<double>? onScroll;

  @override
  State<MailHtmlView> createState() => _MailHtmlViewState();
}

class _MailHtmlViewState extends State<MailHtmlView> {
  late final WebViewController controller;
  Offset? pendingScroll;
  int revision = 0;
  bool ready = false;

  void reveal() {
    if (mounted && !ready) setState(() => ready = true);
  }

  @override
  void initState() {
    super.initState();
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.disabled)
      ..setBackgroundColor(widget.paper)
      ..enableZoom(true)
      ..setOnScrollPositionChange((change) => widget.onScroll?.call(change.y))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (!mounted) return;
            reveal();
            final position = pendingScroll;
            pendingScroll = null;
            if (position != null) {
              controller.scrollTo(position.dx.round(), position.dy.round());
            }
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true) reveal();
          },
          onNavigationRequest: (request) {
            if (request.url == 'about:blank' ||
                request.url.startsWith('data:text/html')) {
              return NavigationDecision.navigate;
            }
            final uri = Uri.tryParse(request.url);
            if (request.isMainFrame &&
                uri != null &&
                {'https', 'http', 'mailto', 'tel'}.contains(uri.scheme)) {
              openLink(context, request.url);
            }
            return NavigationDecision.prevent;
          },
        ),
      )
      ..loadHtmlString(widget.document);
  }

  @override
  void didUpdateWidget(covariant MailHtmlView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.paper != oldWidget.paper) {
      controller.setBackgroundColor(widget.paper);
    }
    if (widget.document != oldWidget.document) {
      updateDocument();
    }
  }

  Future<void> updateDocument() async {
    final version = ++revision;
    final position = await controller.getScrollPosition();
    if (!mounted || version != revision) return;

    pendingScroll = position;
    await controller.loadHtmlString(widget.document);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: ready ? 1 : 0,
      duration: context.reduceMotion ? RidgeMotion.quick : RidgeMotion.standard,
      curve: Curves.easeOutCubic,
      child: MailScrollRegion(
        pixelRatio: controller.platform is AndroidWebViewController
            ? MediaQuery.devicePixelRatioOf(context)
            : 1,
        onScroll: (x, y) => controller.scrollBy(x, y),
        child: controller.platform is AndroidWebViewController
            ? WebViewWidget.fromPlatformCreationParams(
                params: AndroidWebViewWidgetCreationParams(
                  controller: controller.platform,
                  displayWithHybridComposition: true,
                  gestureRecognizers: {
                    Factory<OneSequenceGestureRecognizer>(
                      () => EagerGestureRecognizer(),
                    ),
                  },
                ),
              )
            : WebViewWidget(
                controller: controller,
                gestureRecognizers: {
                  Factory<OneSequenceGestureRecognizer>(
                    () => EagerGestureRecognizer(),
                  ),
                },
              ),
      ),
    );
  }
}

/// Flutter's Android platform-view pointer forwarding does not forward wheel
/// signals. Resolve them here so a Waydroid mouse scrolls in either direction.
class MailScrollRegion extends StatelessWidget {
  const MailScrollRegion({
    super.key,
    required this.child,
    required this.onScroll,
    this.pixelRatio = 1,
  });

  final Widget child;
  final void Function(int, int) onScroll;
  final double pixelRatio;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerSignal: (event) {
      if (event is PointerScrollEvent) {
        GestureBinding.instance.pointerSignalResolver.register(event, (
          resolved,
        ) {
          final scroll = resolved as PointerScrollEvent;
          onScroll(
            (scroll.scrollDelta.dx * pixelRatio).round(),
            (scroll.scrollDelta.dy * pixelRatio).round(),
          );
        });
      }
    },
    child: child,
  );
}
