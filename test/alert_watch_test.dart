import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/features/student/alert_notification_settings.dart';
import 'package:ridge/features/student/alert_watch.dart';
import 'package:ridge/theme/ridge_theme.dart';

import 'support/notices_fixtures.dart';

const _on = {
  'enabled': true,
  'allowed': true,
  'restricted': false,
  'paused': false,
  'scheduled': true,
  'failing': false,
  'lastSuccess': 1792483200000,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  AlertWatchState state(Map<String, Object> changes, {bool ended = false}) =>
      AlertWatchStatus.fromMap({..._on, ...changes}).state(ended: ended);

  test('the state says why nothing would arrive', () {
    expect(state({}), AlertWatchState.on);
    expect(state({'enabled': false}), AlertWatchState.off);
    expect(state({'allowed': false}), AlertWatchState.blocked);
    expect(state({'paused': true}), AlertWatchState.paused);
    expect(state({}, ended: true), AlertWatchState.paused);
    expect(state({'restricted': true}), AlertWatchState.restricted);
    // Android dropped the job, for example after "Force stop".
    expect(state({'scheduled': false}), AlertWatchState.restricted);
    expect(AlertWatchStatus.unavailable.state(), AlertWatchState.unavailable);
  });

  test('a check that never ran has no time', () {
    expect(
      AlertWatchStatus.fromMap({..._on, 'lastSuccess': 0}).lastSuccess,
      isNull,
    );
  });

  Future<NoticesDesk> pump(
    WidgetTester tester,
    Map<String, Object> watch,
  ) async {
    final desk = (await tester.runAsync(
      () => NoticesDesk.open(watch: watch, connected: false),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(
          body: SingleChildScrollView(
            child: AlertNotificationSettings(portal: desk.portal),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return desk;
  }

  testWidgets('a paused check stays on and offers the sign-in', (tester) async {
    await pump(tester, {..._on, 'paused': true});
    expect(find.text('Paused. Your UCT sign-in ended.'), findsOneWidget);
    expect(find.text('Sign in with UCT'), findsOneWidget);
  });

  testWidgets('a session that ends in front of the student pauses it', (
    tester,
  ) async {
    final desk = await pump(tester, _on);
    expect(find.textContaining('Checked'), findsOneWidget);
    desk.portal.sessionEnds();
    await tester.pumpAndSettle();
    expect(find.text('Paused. Your UCT sign-in ended.'), findsOneWidget);
  });

  testWidgets('no signal does not pause a check that may well be running', (
    tester,
  ) async {
    final desk = await pump(tester, _on);
    desk.portal
      ..authenticated = false
      ..unconfirmed = true
      ..notifyListeners();
    await tester.pumpAndSettle();
    expect(find.textContaining('Checked'), findsOneWidget);
    expect(find.text('Sign in with UCT'), findsNothing);
  });

  testWidgets('blocked notifications lead to Android settings', (tester) async {
    final desk = await pump(tester, {..._on, 'allowed': false});
    await tester.tap(find.text('Open phone settings'));
    await tester.pump();
    expect(desk.calls.last.method, 'openAlertSettings');
  });

  testWidgets('switching on reports what is already in the inbox', (
    tester,
  ) async {
    final desk = await pump(tester, {..._on, 'enabled': false});
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    final call = desk.calls.lastWhere(
      (c) => c.method == 'setAlertNotifications',
    );
    expect(call.arguments, {
      'enabled': true,
      'owner': '1234567',
      'codes': ['1', '2', '3', '4', '5'],
    });
  });

  testWidgets('nothing shows where the check does not exist', (tester) async {
    final desk = (await tester.runAsync(
      () => NoticesDesk.open(connected: false),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: AlertNotificationSettings(portal: desk.portal),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNothing);
    expect(find.byType(Text), findsNothing);
  });
}
