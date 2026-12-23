import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/features/mail/mail_colors.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

/// Stands in for the platform's web view. It keeps the document it was given
/// and draws a rough version of it, enough to judge a layout and its colours.
class FakeMailWebView extends PlatformWebViewController {
  FakeMailWebView(super.params) : super.implementation() {
    last = this;
  }

  /// The most recently created web view.
  static FakeMailWebView? last;

  static void install() => WebViewPlatform.instance = _FakePlatform();

  final document = ValueNotifier('');
  void Function(ScrollPositionChange)? _onScroll;
  UrlChangeCallback? _onAddress;

  /// The page went to another address.
  void visit(String url) => _onAddress?.call(UrlChange(url: url));

  void scroll(double y) => _onScroll?.call(ScrollPositionChange(0, y));

  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) async =>
      document.value = html;

  @override
  Future<void> setOnScrollPositionChange(
    void Function(ScrollPositionChange)? onScrollPositionChange,
  ) async => _onScroll = onScrollPositionChange;

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {
    final delegate = handler as _FakeDelegate;
    _onAddress = (change) => delegate.address?.call(change);
    document.addListener(() => delegate.finished?.call('about:blank'));
  }

  @override
  Future<Offset> getScrollPosition() async => Offset.zero;

  @override
  Future<void> scrollTo(int x, int y) async {}

  @override
  Future<void> scrollBy(int x, int y) async {}

  @override
  Future<void> loadRequest(LoadRequestParams params) async {}

  @override
  Future<void> reload() async {}

  @override
  Future<void> enableZoom(bool enabled) async {}

  @override
  Future<void> setBackgroundColor(Color color) async {}

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}

  @override
  Future<void> setUserAgent(String? userAgent) async {}
}

class _FakePlatform extends WebViewPlatform {
  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) => FakeMailWebView(params);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => _FakeDelegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => _FakeWidget(params);
}

class _FakeDelegate extends PlatformNavigationDelegate {
  _FakeDelegate(super.params) : super.implementation();

  PageEventCallback? finished;
  UrlChangeCallback? address;

  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async =>
      finished = onPageFinished;

  @override
  Future<void> setOnNavigationRequest(
    NavigationRequestCallback onNavigationRequest,
  ) async {}

  @override
  Future<void> setOnPageStarted(PageEventCallback onPageStarted) async {}

  @override
  Future<void> setOnProgress(ProgressCallback onProgress) async {}

  @override
  Future<void> setOnUrlChange(UrlChangeCallback onUrlChange) async =>
      address = onUrlChange;

  @override
  Future<void> setOnWebResourceError(
    WebResourceErrorCallback onWebResourceError,
  ) async {}
}

class _FakeWidget extends PlatformWebViewWidget {
  _FakeWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: (params.controller as FakeMailWebView).document,
    builder: (context, html, _) {
      final paper = RegExp(r'html\{background:([^}]*)\}').allMatches(html);
      return ColoredBox(
        color: paper.isEmpty
            ? Colors.transparent
            : mailColor(paper.last[1]) ?? Colors.transparent,
        child: SizedBox.expand(
          child: html.isEmpty
              ? null
              : SingleChildScrollView(
                  child: HtmlWidget(html, buildAsync: false),
                ),
        ),
      );
    },
  );
}
