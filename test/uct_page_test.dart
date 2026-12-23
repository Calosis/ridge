import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/documents/public_pages.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/common.dart';
import 'package:ridge/ui/ridge_viewer.dart';
import 'package:ridge/ui/uct_page.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart'
    show WebResourceErrorType;

import 'support/page_web_view.dart';

void main() {
  const fees = 'https://uct.ac.za/students/fees';
  const launcher = MethodChannel('plugins.flutter.io/url_launcher');
  late List<Map<Object?, Object?>> launched;

  FakePageWebView site() => FakePageWebView.last!;
  Iterable<Object?> opened() => launched.map((how) => how['url']);

  /// Taps a link to [address] on a page of Ridge.
  Future<void> open(WidgetTester tester, [String address = fees]) async {
    FakePageWebView.install();
    launched = [];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(launcher, (call) async {
      launched.add(call.arguments as Map<Object?, Object?>);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => openLink(context, address, title: 'Fees page'),
              child: const Text('Ridge'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ridge'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));
  }

  /// The student reads the first page.
  Future<void> read(WidgetTester tester) async {
    await open(tester);
    site().arrives(fees, title: 'Fees | University of Cape Town');
    await settle(tester);
  }

  test('only public pages of UCT are for the frame', () {
    for (final (address, inside) in [
      (fees, true),
      ('https://www.uct.ac.za/', true),
      ('https://sport.uct.ac.za/about-us', true),
      ('https://www.uct.ac.za/search?search_api_fulltext=fees', true),
      ('https://examtimetable.uct.ac.za/Exams%20Policy%20Manual.htm', true),
      ('https://examtimetable.uct.ac.za/', false),
      ('https://examtimetable.uct.ac.za/StudentTimeTable_List.aspx', false),
      ('https://amathuba.uct.ac.za/d2l/home', false),
      ('https://login.uct.ac.za/adfs/ls', false),
      ('https://studentsonline.uct.ac.za/psp/public', false),
      ('https://uct.ac.za.libcal.com/calendar', false),
      ('https://notuct.ac.za/', false),
      ('https://uct.ac.za@example.test/', false),
      ('https://uct.ac.za:8443/', false),
      ('http://uct.ac.za/', false),
      ('https://uct.ac.za/media/819597', false),
      ('https://uct.ac.za/files/form.pdf', false),
      ('https://uct.ac.za/files/forms.zip', false),
      ('javascript:alert(1)', false),
      ('file:///data/data/a.html', false),
    ]) {
      expect(PublicPages.has(Uri.parse(address)), inside, reason: address);
    }
  });

  test('nothing is asked for by http', () {
    String? secure(String address) =>
        PublicPages.secure(Uri.parse(address))?.toString();
    expect(secure('http://uct.ac.za/a?b=c'), 'https://uct.ac.za/a?b=c');
    expect(secure('http://uct.ac.za:8080/'), isNull);
    expect(secure('tel:0210000000'), 'tel:0210000000');
    for (final address in [
      'javascript:alert(1)',
      'intent://x#Intent;end',
      'file:///sdcard/a.html',
      'content://a/b',
      'data:text/html,a',
      'ridge://open/mail',
    ]) {
      expect(secure(address), isNull, reason: address);
    }
  });

  testWidgets('a page opens in Ridge, with its address and its own name', (
    tester,
  ) async {
    await open(tester);
    expect(site().asked, [fees]);
    expect(launched, isEmpty);
    expect(find.text('Fees page'), findsOneWidget);
    expect(find.text('uct.ac.za'), findsOneWidget);

    site().arrives(fees, title: 'Fees | University of Cape Town');
    await settle(tester);
    expect(find.text('Fees'), findsOneWidget);
    expect(find.byType(UctPage), findsOneWidget);
  });

  testWidgets('links to UCT’s pages stay, and say where they are', (
    tester,
  ) async {
    await read(tester);
    const sport = 'https://sport.uct.ac.za/about-us';
    expect(await site().goes(sport), isTrue);
    site().arrives(sport, title: 'Sport');
    await settle(tester);
    expect(find.text('sport.uct.ac.za'), findsOneWidget);
    expect(find.text('Sport'), findsOneWidget);
    expect(launched, isEmpty);
  });

  testWidgets('what is not a public page of UCT opens over Ridge', (
    tester,
  ) async {
    await read(tester);
    for (final address in [
      'https://www.nsfas.org.za/',
      'https://login.uct.ac.za/adfs/ls',
      'https://amathuba.uct.ac.za/d2l/home',
      'https://uct.ac.za.example.test/',
      'https://uct.ac.za/files/forms.zip',
    ]) {
      launched.clear();
      expect(await site().goes(address), isFalse, reason: address);
      await settle(tester);
      expect(opened(), [address]);
      expect(launched.single['useWebView'], isTrue, reason: address);
      expect(find.byType(UctPage), findsOneWidget);
      expect(find.byTooltip('Stop loading'), findsNothing);
    }
    expect(site().asked, [fees]);
  });

  testWidgets('a file opens in the viewer, a number in the phone', (
    tester,
  ) async {
    await read(tester);
    expect(await site().goes('tel:0216500000'), isFalse);
    await settle(tester);
    expect(opened(), ['tel:0216500000']);

    expect(await site().goes('https://uct.ac.za/files/form.pdf'), isFalse);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(RidgeViewer), findsOneWidget);
    expect(launched, hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('http becomes https, or nothing', (tester) async {
    await read(tester);
    expect(await site().goes('http://uct.ac.za/contacts'), isFalse);
    expect(site().asked.last, 'https://uct.ac.za/contacts');

    final before = site().asked.length;
    for (final address in [
      'http://uct.ac.za:8080/a',
      'javascript:alert(1)',
      'intent://x#Intent;end',
      'file:///sdcard/a.html',
      'ridge://open/mail',
    ]) {
      expect(await site().goes(address), isFalse, reason: address);
    }
    expect(await site().goes('http://example.test/a', frame: true), isFalse);
    expect(await site().goes('https://example.test/a', frame: true), isTrue);
    await settle(tester);
    expect(site().asked, hasLength(before));
    expect(launched, isEmpty);
  });

  testWidgets('a first address that leads elsewhere leaves no empty frame', (
    tester,
  ) async {
    for (final (to, viewer) in [
      ('https://www.nsfas.org.za/', false),
      ('https://uct.ac.za/files/form.pdf', true),
    ]) {
      await open(tester);
      expect(await site().goes(to), isFalse);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.byType(UctPage), findsNothing, reason: to);
      expect(opened(), viewer ? isEmpty : [to]);
      expect(find.byType(RidgeViewer), viewer ? findsOneWidget : findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a form that goes elsewhere does not stay in the frame', (
    tester,
  ) async {
    await read(tester);
    site().begins('https://example.test/thanks');
    await settle(tester);
    expect(site().asked, [fees, 'window.stop()', 'back']);
    expect(opened(), ['https://example.test/thanks']);
    expect(find.text('uct.ac.za'), findsOneWidget);
    expect(find.text('example.test'), findsNothing);
  });

  testWidgets('a download under the name of a page does not go in circles', (
    tester,
  ) async {
    await read(tester);
    const export = 'https://uct.ac.za/export/dates';
    expect(await site().goes(export), isTrue);
    // The phone reports the download as the same address again.
    expect(await site().goes(export), isTrue);
    expect(await site().goes(export), isFalse);
    await settle(tester);
    expect(opened(), [export]);
    expect(launched.single['useWebView'], isTrue);
  });

  testWidgets('Back goes a page back, and from the first page to Ridge', (
    tester,
  ) async {
    await read(tester);
    for (final page in ['one', 'two']) {
      expect(await site().goes('https://uct.ac.za/$page'), isTrue);
      site().arrives('https://uct.ac.za/$page');
      await settle(tester);
    }
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    expect(site().asked, [fees, 'back', 'back']);
    expect(find.byType(UctPage), findsOneWidget);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(UctPage), findsNothing);
    expect(site().asked, [fees, 'back', 'back']);
  });

  testWidgets('Back leaves at once from a page that sent the student on', (
    tester,
  ) async {
    await open(tester);
    site().arrives(fees);
    await tester.pump(const Duration(milliseconds: 200));
    // By a script on it, so the web view keeps both.
    expect(await site().goes('https://uct.ac.za/new-fees'), isTrue);
    site().arrives('https://uct.ac.za/new-fees');
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(UctPage), findsNothing);
  });

  testWidgets('Back leaves at once while nothing has come', (tester) async {
    await open(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(UctPage), findsNothing);
    expect(site().asked, [fees, 'window.stop()']);
  });

  testWidgets('a page that stays away says so, with two ways on', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('This page is taking its time.'), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('This page is taking its time.'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(site().asked, [fees, fees]);
    expect(find.text('This page is taking its time.'), findsNothing);
    await tester.pump(const Duration(seconds: 7));
    await tester.tap(find.text('Stop'));
    await settle(tester);
    expect(find.byType(UctPage), findsNothing);
    expect(site().asked.last, 'window.stop()');
  });

  testWidgets('the next page can be stopped, and this one stays', (
    tester,
  ) async {
    await read(tester);
    expect(find.byTooltip('Stop loading'), findsNothing);
    expect(await site().goes('https://uct.ac.za/slow'), isTrue);
    await tester.pump();
    expect(find.byTooltip('Reload'), findsNothing);
    await tester.tap(find.byTooltip('Stop loading'));
    await settle(tester);
    expect(site().asked, [fees, 'window.stop()']);
    expect(find.byTooltip('Reload'), findsOneWidget);
    expect(find.text('the site’s own page'), findsOneWidget);
  });

  testWidgets('says why a page did not come, and leads to the browser', (
    tester,
  ) async {
    await open(tester);
    site().fails(WebResourceErrorType.timeout);
    await settle(tester);
    expect(find.textContaining('UCT isn’t answering'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(site().asked, [fees, fees]);

    site().fails(WebResourceErrorType.hostLookup);
    await settle(tester);
    expect(find.textContaining('Check your connection'), findsOneWidget);
    await tester.tap(find.byTooltip('Open in browser'));
    await settle(tester);
    expect(opened(), [fees]);
    expect(launched.single['useWebView'], isFalse);
  });

  testWidgets('the browser gets the page that is on the screen', (
    tester,
  ) async {
    await read(tester);
    await site().goes('https://uct.ac.za/contacts');
    site().arrives('https://uct.ac.za/contacts');
    await settle(tester);
    await tester.tap(find.byTooltip('Open in browser'));
    await settle(tester);
    expect(opened(), ['https://uct.ac.za/contacts']);
  });

  testWidgets('the whole address stays readable on a narrow phone', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const long = 'https://www.commerce-advice-and-funding.uct.ac.za/a';
    await open(tester, long);
    final host = tester.renderObject<RenderBox>(
      find.text('www.commerce-advice-and-funding.uct.ac.za'),
    );
    expect(host, isA<RenderBox>());
    expect(tester.takeException(), isNull);
    final words = tester.widget<Text>(
      find.text('www.commerce-advice-and-funding.uct.ac.za'),
    );
    expect(words.maxLines, isNull);
    expect(words.overflow, isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
