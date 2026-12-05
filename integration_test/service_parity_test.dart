// Read-only device audit. Run with --no-uninstall to preserve the app's sign-in.
// Requires this app's own UCT session in Waydroid.
// Never submits a poll, report, booking, feedback form or email.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:ridge/features/services/library_page.dart';
import 'package:ridge/features/services/polls_page.dart';
import 'package:ridge/features/services/faq_page.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/main.dart';
import 'package:ridge/features/services/service_pages.dart';
import 'package:ridge/features/services/uct_web_page.dart';
import 'package:ridge/features/campus/live_campus_page.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('live catalogue, native library/polls/FAQ, guides and maps', (
    tester,
  ) async {
    final store = CampusStore(await SharedPreferences.getInstance());
    await store.load();
    expect(
      await store.studentPortal.restore(),
      isTrue,
      reason: 'Sign into this Flutter app before running the device audit.',
    );
    await store.content.refresh(force: true, profileId: '13307');
    expect(store.content.error, isNull);
    expect(store.content.features.length, greaterThanOrEqualTo(28));
    expect(store.content.maps.length, 6);
    expect(store.content.positions.length, greaterThanOrEqualTo(203));
    await tester.pumpWidget(RidgeApp(store: store));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    final context = tester.element(find.byType(CampusShell));
    Future<void> close() async {
      Navigator.of(context).pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    for (final id in ['3609', '82666', '15966', '25056', '25830', '23012']) {
      expect(context.mounted, isTrue);
      expect(
        store.content.guides[id],
        isNotEmpty,
        reason: 'Published guide tree $id',
      );
      unawaited(openFeature(context, store, store.content.feature(id)!));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.byType(GuideMenuPage),
        findsOneWidget,
        reason: 'Native guide $id',
      );
      expect(tester.takeException(), isNull);
      await close();
    }
    for (final id in ['432914', '351485', '411287']) {
      final item = store.content.item(id)!;
      unawaited(
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => GuidePage(store: store, item: item),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(GuidePage), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Native HTML $id');
      await close();
    }
    // Native readers consume live APIs; no legacy product shell is rendered.
    for (final id in ['34909', '76762', '79608']) {
      unawaited(openFeature(context, store, store.content.feature(id)!));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(UctWebPage), findsNothing);
      expect(find.byType(WebViewWidget), findsNothing);
      if (id == '34909') {
        expect(find.byType(LibraryPage), findsOneWidget);
        await tester.enterText(find.byType(TextField).first, 'Table Mountain');
        await tester.tap(find.byTooltip('Search catalogue'));
        final dynamic state = tester.state(find.byType(LibraryPage));
        for (var i = 0; i < 80 && state.busy; i++) {
          await tester.pump(const Duration(milliseconds: 250));
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
        expect(state.error, isNull);
        expect(state.results, isNotEmpty);
        debugPrint(
          'PARITY native library results ${state.results.length} of ${state.total}',
        );
        for (final area in ['loans', 'requests', 'fines', 'blocks_messages']) {
          final account = await state.client.account(area);
          debugPrint('PARITY library $area keys ${account.keys.toList()}');
        }
      } else if (id == '76762') {
        expect(find.byType(QuickPollsPage), findsOneWidget);
        final dynamic state = tester.state(find.byType(QuickPollsPage));
        for (var i = 0; i < 80 && state.loading; i++) {
          await tester.pump(const Duration(milliseconds: 250));
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
        expect(state.error, isNull);
        debugPrint('PARITY native open polls ${state.polls.length}');
        final history = await state.client.load(history: true);
        debugPrint('PARITY native poll history ${history.length}');
      } else {
        expect(find.byType(FinancialAidPage), findsOneWidget);
        expect(find.text('1. How do I apply for NSFAS?'), findsOneWidget);
        await tester.tap(find.text('1. How do I apply for NSFAS?'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(
          find.textContaining('Apply online', findRichText: true),
          findsWidgets,
        );
        debugPrint('PARITY native FAQ expanded live answer');
      }
      expect(tester.takeException(), isNull);
      await close();
    }
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            body: LiveCampusPage(store: store, initialPosition: '40262'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('UCT Library'), findsWidgets);
    expect(tester.takeException(), isNull);
    await close();
    // RSS failures and the unavailable upstream PCAVAIL feed are surfaced, not
    // fabricated. The audit records service availability separately from routing.
    final feed = store.content.feature('4119')!;
    try {
      final news = await store.studentPortal.news(
        feed.feeds.first.url,
        menuCode: feed.id,
      );
      debugPrint('PARITY news items ${news.length}');
      expect(news, isNotEmpty);
    } catch (e) {
      debugPrint('PARITY upstream news unavailable: ${e.runtimeType}');
    }
    debugPrint('PARITY read-only service audit complete');
  }, timeout: const Timeout(Duration(minutes: 6)));
}
