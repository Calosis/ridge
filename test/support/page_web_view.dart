import 'package:material_ui/material_ui.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

/// Stands in for the phone's web view on a page of a website. A test says what
/// the site and the student do, and sees what was asked for.
class FakePageWebView extends PlatformWebViewController {
  FakePageWebView(super.params) : super.implementation() {
    last = this;
  }

  static FakePageWebView? last;

  static void install() {
    last = null;
    WebViewPlatform.instance = _Platform();
  }

  /// What was loaded, "reload", "back" and scripts.
  final asked = <String>[];
  final _visited = <String>[];
  String? title;
  late _Delegate _delegate;

  /// Follows a link, a redirect or a new window, as far as Ridge lets it. True
  /// when it does.
  Future<bool> goes(String url, {bool frame = false}) async =>
      await _delegate.request!(
        NavigationRequest(url: url, isMainFrame: !frame),
      ) ==
      NavigationDecision.navigate;

  /// The site begins to answer.
  void begins(String url) {
    _visited.add(url);
    _delegate.started?.call(url);
    _delegate.address?.call(UrlChange(url: url));
  }

  /// A page from its first byte to its last.
  void arrives(String url, {String title = ''}) {
    begins(url);
    this.title = title;
    _delegate.progress?.call(100);
    _delegate.finished!(url);
  }

  void fails(WebResourceErrorType type) => _delegate.error!(
    WebResourceError(
      errorCode: -1,
      description: 'no',
      errorType: type,
      isForMainFrame: true,
    ),
  );

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async => _delegate = handler as _Delegate;

  @override
  Future<void> loadRequest(LoadRequestParams params) async =>
      asked.add('${params.uri}');

  @override
  Future<void> reload() async => asked.add('reload');

  @override
  Future<String?> currentUrl() async => _visited.lastOrNull;

  @override
  Future<bool> canGoBack() async => _visited.length > 1;

  @override
  Future<void> goBack() async {
    asked.add('back');
    _visited.removeLast();
    _delegate.address!(UrlChange(url: _visited.last));
    _delegate.finished!(_visited.last);
  }

  @override
  Future<String?> getTitle() async => title;

  @override
  Future<void> runJavaScript(String javaScript) async => asked.add(javaScript);

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}

  @override
  Future<void> setUserAgent(String? userAgent) async {}
}

class _Platform extends WebViewPlatform {
  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) => FakePageWebView(params);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => _Delegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => _Widget(params);
}

class _Delegate extends PlatformNavigationDelegate {
  _Delegate(super.params) : super.implementation();

  NavigationRequestCallback? request;
  PageEventCallback? started;
  PageEventCallback? finished;
  ProgressCallback? progress;
  UrlChangeCallback? address;
  WebResourceErrorCallback? error;

  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback it) async =>
      request = it;

  @override
  Future<void> setOnPageStarted(PageEventCallback it) async => started = it;

  @override
  Future<void> setOnPageFinished(PageEventCallback it) async => finished = it;

  @override
  Future<void> setOnProgress(ProgressCallback it) async => progress = it;

  @override
  Future<void> setOnUrlChange(UrlChangeCallback it) async => address = it;

  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback it) async =>
      error = it;
}

class _Widget extends PlatformWebViewWidget {
  _Widget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Colors.white,
    child: Center(child: Text('the site’s own page')),
  );
}
