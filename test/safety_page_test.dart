import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/features/safety/safety_page.dart';
import 'package:ridge/theme/ridge_theme.dart';

import 'support/page_web_view.dart';
import 'support/spoken.dart';

const launcher = MethodChannel('plugins.flutter.io/url_launcher');
const protection = 'tel:0216502222';

void main() {
  late List<String> haptics;
  late List<String> calls;

  setUp(() {
    haptics = [];
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(launcher, (call) async {
          if (call.method == 'launch') {
            calls.add((call.arguments as Map)['url'] as String);
          }
          return true;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add('${call.arguments}'.split('.').last);
          }
          return null;
        });
  });
  tearDown(() {
    for (final channel in [SystemChannels.platform, launcher]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    }
  });

  Future<void> open(WidgetTester tester, {bool screenReader = false}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(accessibleNavigation: screenReader),
          child: child!,
        ),
        home: const SafetyPage(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Holding for 1.2 seconds calls Campus Protection once', (
    tester,
  ) async {
    await open(tester);
    final finger = await tester.startGesture(
      tester.getCenter(find.text('Hold to call')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));
    expect(find.text('Keep holding'), findsOneWidget);
    expect(calls, isEmpty);
    expect(haptics, ['lightImpact', 'mediumImpact', 'mediumImpact']);

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 100));
    expect(calls, [protection]);
    expect(haptics.last, 'heavyImpact');
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.text('Hold to call'), findsOneWidget);
    expect(haptics.where((haptic) => haptic == 'heavyImpact'), hasLength(1));
  });

  testWidgets('Letting go early or sliding off does not call', (tester) async {
    await open(tester);
    final center = tester.getCenter(find.text('Hold to call'));

    final early = await tester.startGesture(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    await early.up();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);

    final away = await tester.startGesture(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await away.moveTo(center + const Offset(0, 320));
    await tester.pump(const Duration(seconds: 2));
    expect(calls, isEmpty);
    await away.up();
    await tester.pumpAndSettle();
    expect(haptics, isNot(contains('heavyImpact')));
  });

  testWidgets('A tap asks first, and Cancel does not call', (tester) async {
    await open(tester);
    final tap = find.text('Or tap to call');
    await tester.ensureVisible(tap);
    await tester.tap(tap);
    await tester.pumpAndSettle();
    expect(find.text('Call Campus Protection?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);

    await tester.tap(tap);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open phone app'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(calls, [protection]);
    await tester.pumpAndSettle();
  });

  testWidgets('The other numbers are one tap from the dialler', (tester) async {
    await open(tester);
    for (final number in ['112', '021 480 7700']) {
      await tester.ensureVisible(find.text(number));
      await tester.tap(find.text(number));
      await tester.pumpAndSettle();
      expect(calls.last, 'tel:${number.replaceAll(' ', '')}');
    }
    // A landline number is information, never a button.
    final asked = calls.length;
    for (final landline in ['From a landline', '10177', '10111']) {
      final words = find.textContaining(landline);
      await tester.ensureVisible(words);
      await tester.tap(words);
      await tester.pumpAndSettle();
    }
    expect(calls, hasLength(asked));
  });

  testWidgets('Support opens the numbers and the page that UCT gives', (
    tester,
  ) async {
    await open(tester);
    for (final (title, link) in [
      ('UCT Student Careline', 'tel:0800242526'),
      ('Or let the Careline call you', 'sms:31393'),
      ('Sexual assault support', 'tel:0723937824'),
    ]) {
      await tester.ensureVisible(find.text(title));
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      expect(calls.last, link);
    }

    // UCT's page opens inside Ridge, and Back leads here again.
    FakePageWebView.install();
    final before = calls.length;
    await tester.ensureVisible(find.text('Student Wellness Service'));
    await tester.tap(find.text('Student Wellness Service'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(FakePageWebView.last!.asked, [
      'https://www.uct.ac.za/dsa/health-and-wellbeing',
    ]);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SafetyPage), findsOneWidget);
    expect(calls, hasLength(before));
  });

  testWidgets('Without a dialler it says which number to call', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(launcher, (_) async => false);
    await open(tester);
    await tester.ensureVisible(find.text('112'));
    await tester.tap(find.text('112'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('The number is 112'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('A screen reader hears the way out apart from the title', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expectApart(
      tester,
      headings: ['Campus Protection\nHere day and night, every day.'],
      buttons: ['Close safety', RegExp(r'Call Campus Protection\. [^\n]*')],
    );
    semantics.dispose();
  });

  testWidgets('With a screen reader the big control asks instead of timing', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester, screenReader: true);
    expect(
      find.bySemanticsLabel(RegExp(r'^Call Campus Protection\. Double tap')),
      findsOneWidget,
    );
    await tester.tap(find.text('Hold to call'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Call Campus Protection?'), findsOneWidget);
    expect(calls, isEmpty);
    semantics.dispose();
  });
}
