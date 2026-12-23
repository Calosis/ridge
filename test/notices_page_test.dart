import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/portal/student_models.dart' show parseAlerts;
import 'package:ridge/features/notices/notices_bell.dart';
import 'package:ridge/features/notices/notice_row.dart';
import 'package:ridge/features/notices/notices_card.dart';
import 'package:ridge/features/notices/notices_page.dart';
import 'package:ridge/features/student/alert_detail_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';

import 'support/notices_fixtures.dart';
import 'support/spoken.dart';

void main() {
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 3)),
      );
    }
    await tester.pumpAndSettle();
  }

  Future<NoticesDesk> show(
    WidgetTester tester,
    Widget Function(NoticesDesk desk) page, {
    Future<NoticesDesk> Function()? open,
    Size size = const Size(412, 892),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final desk = (await tester.runAsync(open ?? NoticesDesk.open))!;
    await tester.runAsync(desk.feed.refresh);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: ClockScope(clock: desk.clock, child: page(desk)),
      ),
    );
    await settle(tester);
    return desk;
  }

  Widget page(NoticesDesk desk) => NoticesPage(store: desk.store);
  const water = 'Water interruption on Upper Campus on Thursday';

  testWidgets('opening a notice marks it as read at UCT', (tester) async {
    final desk = await show(tester, page);
    expect(find.text('5 new'), findsOneWidget);
    await tester.tap(find.text(water));
    await settle(tester);

    expect(find.byType(AlertDetailPage), findsOneWidget);
    expect(desk.portal.inbox.first['read'], 'Y');
    expect(desk.feed.summary.unread, 4);
  });

  testWidgets('a screen reader goes through a notice piece by piece', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final desk = await show(
      tester,
      (desk) => AlertDetailPage(
        portal: desk.portal,
        alert: parseAlerts({
          'alerts': [longNotice],
        }).single,
      ),
      size: const Size(412, 2400),
    );
    expect(desk.portal.authenticated, isTrue);
    expectApart(tester, text: ['Dear students', 'Your student card']);
    expectApart(tester, headings: ['When and where', 'If you owe fees']);
    // A number belongs to its words.
    expectApart(tester, buttons: [RegExp(r'Curriculum advice form[^]*')]);
    expect(
      spoken(tester).map((stop) => stop.words.replaceAll(RegExp(r'\s+'), ' ')),
      contains('1. Log in to PeopleSoft and check the amount.'),
    );
    semantics.dispose();
  });

  testWidgets('a notice can be put aside without opening it', (tester) async {
    final semantics = tester.ensureSemantics();
    final desk = await show(tester, page);
    await tester.tap(find.bySemanticsLabel('Mark as read: $water'));
    await settle(tester);

    expect(find.byType(AlertDetailPage), findsNothing);
    expect(desk.feed.find('official:1')!.unread, isFalse);
    expect(find.bySemanticsLabel('Mark as read: $water'), findsNothing);
    semantics.dispose();
  });

  testWidgets('marking all says what UCT did not record', (tester) async {
    final semantics = tester.ensureSemantics();
    final desk = await show(tester, page);
    desk.portal.refused.add('3');
    await tester.tap(find.bySemanticsLabel('Mark all as read'));
    await settle(tester);

    expect(find.text('1 new'), findsOneWidget);
    expect(find.text('One notice isn’t marked as read yet.'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a filter shows one sender', (tester) async {
    await show(tester, page);
    await tester.tap(find.text('Unread'));
    await tester.pumpAndSettle();
    expect(find.text('Eduroam maintenance tonight'), findsNothing);
    expect(find.text(water), findsOneWidget);
  });

  testWidgets('a refresh in vain leaves the list and says so once', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final desk = await show(tester, page);
    desk.portal.failing = true;
    // Looking by itself in vain is nothing to tell anybody.
    await tester.runAsync(() => desk.feed.refresh(force: true));
    await settle(tester);
    expect(find.text(water), findsOneWidget);
    expect(find.textContaining('didn’t load'), findsNothing);
    expect(find.textContaining('Not updated'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Refresh notices'));
    await settle(tester);
    expect(find.text(water), findsOneWidget);
    expect(
      find.text('Not updated. UCT isn’t answering right now.'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.textContaining('Updated '),
      300,
      // The filters scroll as well, sideways.
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .first,
    );
    semantics.dispose();
  });

  testWidgets('silence is said, and nothing is called empty', (tester) async {
    await show(
      tester,
      page,
      open: () => NoticesDesk.open(
        jammie: false,
        before: (portal, amathuba) {
          portal.failing = true;
          amathuba
            ..updatesFail = true
            ..workFails = true;
        },
      ),
    );
    expect(find.text('Couldn’t load your notices'), findsOneWidget);
    expect(find.text('No notices'), findsNothing);
    expect(find.text('All read'), findsNothing);
  });

  testWidgets('a visitor sees the Jammie and one way to sign in', (
    tester,
  ) async {
    await show(
      tester,
      page,
      open: () => NoticesDesk.open(signedIn: false, connected: false),
    );
    expect(find.textContaining('Exam timetable'), findsOneWidget);
    expect(find.text('Sign in with UCT'), findsOneWidget);
    expect(find.text(water), findsNothing);
  });

  testWidgets('without a signal nobody is asked to sign in', (tester) async {
    await show(
      tester,
      page,
      open: () => NoticesDesk.open(
        signedIn: false,
        connected: false,
        before: (portal, _) => portal.unconfirmed = true,
      ),
    );
    expect(
      find.text('Notices from UCT didn’t load, so some may be missing here.'),
      findsOneWidget,
    );
    // Amathuba has a sign-in of its own, and it is only offered.
    expect(
      find.textContaining(RegExp('[Ss]ign in(?! to Amathuba to see them)')),
      findsNothing,
    );
    expect(find.textContaining('Exam timetable'), findsOneWidget);
  });

  testWidgets('a session that ends takes the notices with it', (tester) async {
    final desk = await show(tester, page);
    desk.portal.sessionEnds();
    await settle(tester);
    expect(find.text(water), findsNothing);
    expect(find.text('Your UCT sign-in ended'), findsOneWidget);
  });

  testWidgets('a tapped notification opens its notice', (tester) async {
    await show(tester, (desk) => NoticesPage(store: desk.store, openId: '3'));
    expect(
      find.descendant(
        of: find.byType(AlertDetailPage),
        // Once in the page and once in the bar it folds into.
        matching: find.text('Your student card is ready for collection'),
      ),
      findsWidgets,
    );
  });

  testWidgets('a notice that is gone is explained', (tester) async {
    await show(
      tester,
      (desk) => NoticesPage(store: desk.store, openId: 'gone'),
    );
    expect(find.byType(AlertDetailPage), findsNothing);
    expect(
      find.text('That notice is no longer in your UCT inbox.'),
      findsOneWidget,
    );
  });

  testWidgets('an open notice survives turning the tablet', (tester) async {
    final desk = await show(tester, page, size: const Size(1280, 800));
    await tester.tap(find.text(water));
    await settle(tester);
    // Beside the list, not over it.
    expect(
      tester.getTopLeft(find.byType(AlertDetailPage)).dx,
      greaterThan(300),
    );

    tester.view.physicalSize = const Size(600, 1000);
    await settle(tester);
    expect(find.byType(AlertDetailPage), findsOneWidget);

    // Deleting it leads back to the list, without it.
    final semantics = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel('Delete notice'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(RidgeButton, 'Delete notice'));
    await settle(tester);
    expect(find.byType(AlertDetailPage), findsNothing);
    expect(find.text(water), findsNothing);
    expect(desk.portal.inbox, hasLength(4));
    semantics.dispose();
  });

  testWidgets('deleting the notice beside the list empties that side', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final desk = await show(tester, page, size: const Size(1280, 800));
    expect(find.text('Nothing open'), findsOneWidget);
    await tester.tap(find.text(water));
    await settle(tester);
    expect(find.text('Nothing open'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Delete notice'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(RidgeButton, 'Delete notice'));
    await settle(tester);
    expect(find.text('Nothing open'), findsOneWidget);
    expect(find.text(water), findsNothing);
    expect(desk.portal.inbox, hasLength(4));
    semantics.dispose();
  });

  testWidgets('a second notice opens after the first is closed', (
    tester,
  ) async {
    await show(tester, page);
    for (final title in [water, 'Eduroam maintenance tonight']) {
      await tester.tap(find.text(title));
      await settle(tester);
      expect(find.byType(AlertDetailPage), findsOneWidget, reason: title);
      await tester.pageBack();
      await settle(tester);
      expect(find.byType(AlertDetailPage), findsNothing, reason: title);
    }
  });

  testWidgets('the bell counts, and says so', (tester) async {
    final semantics = tester.ensureSemantics();
    final desk = await show(
      tester,
      (desk) => Scaffold(
        body: Center(
          child: Builder(
            builder: (context) =>
                NoticesBell(store: desk.store, color: context.rc.ink),
          ),
        ),
      ),
    );
    expect(find.text('5'), findsOneWidget);
    expect(find.bySemanticsLabel('Notices, 5 new'), findsOneWidget);
    expect(
      tester.getSize(find.byType(RidgeRoundButton)).shortestSide,
      greaterThanOrEqualTo(44),
    );

    await tester.runAsync(() => desk.feed.markAllRead(desk.feed.all));
    await settle(tester);
    expect(find.bySemanticsLabel('Notices, nothing new'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the card is one line until something is new', (tester) async {
    final desk = await show(
      tester,
      (desk) => Scaffold(
        body: SingleChildScrollView(child: NoticesCard(store: desk.store)),
      ),
    );
    expect(find.text('Notices'), findsOneWidget);
    expect(find.textContaining('See all'), findsOneWidget);
    expect(find.byType(NoticeRow), findsWidgets);
    // Overdue work belongs to the day on the same page.
    expect(find.text('Tutorial 6 write-up'), findsNothing);

    await tester.runAsync(
      () => desk.feed.markAllRead(
        desk.feed.all.where((notice) => !notice.urgent),
      ),
    );
    await settle(tester);
    expect(find.text('Notices'), findsOneWidget);
    expect(find.textContaining('See all'), findsNothing);
    expect(find.byType(NoticeRow), findsNothing);
    expect(find.text('1 overdue'), findsOneWidget);
  });
}
