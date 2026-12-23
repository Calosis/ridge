import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/core/screen_privacy.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late List<bool> told;

  setUp(() {
    told = [];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ScreenPrivacy.channel,
      (call) async {
        expect(call.method, 'setPrivate');
        told.add(call.arguments as bool);
        return null;
      },
    );
  });
  tearDown(
    () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ScreenPrivacy.channel,
      null,
    ),
  );

  Route<void> signIn() => MaterialPageRoute(
    builder: (_) => const PrivateScreen(child: Scaffold(body: Text('Form'))),
  );

  testWidgets('Only a page with a password on it hides the screen', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: navigator, home: const Text('Today')),
    );
    await tester.pumpAndSettle();
    expect(told, isEmpty);

    navigator.currentState!.push(signIn());
    await tester.pump();
    expect(told, [true], reason: 'before the page has slid in');
    await tester.pumpAndSettle();

    navigator.currentState!.pop();
    await tester.pump(const Duration(milliseconds: 50));
    expect(told, [true], reason: 'the page is still on its way out');
    await tester.pumpAndSettle();
    expect(told, [true, false]);
  });

  testWidgets('One sign-in page over another keeps the screen hidden', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: navigator, home: const Text('Today')),
    );
    navigator.currentState!.push(signIn());
    await tester.pumpAndSettle();
    navigator.currentState!.pushReplacement(signIn());
    await tester.pumpAndSettle();
    expect(told, [true]);

    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(told, [true, false]);
  });

  testWidgets('A sign-in page that fails to build does not stay hidden', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PrivateScreen(
          child: Builder(builder: (_) => throw StateError('broken page')),
        ),
      ),
    );
    expect(tester.takeException(), isStateError);
    await tester.pumpWidget(const MaterialApp(home: Text('Today')));
    await tester.pump();
    expect(told, [true, false]);
  });

  testWidgets('Follows a web view to and from the password page', (
    tester,
  ) async {
    Future<void> at(String host) async {
      await tester.pumpWidget(
        PrivateScreen(active: isPasswordAddress(host), child: const SizedBox()),
      );
      await tester.pump();
    }

    await at('outlook.office.com');
    expect(told, isEmpty);
    await at('login.microsoftonline.com');
    expect(told, [true]);
    await at('outlook.office.com');
    expect(told, [true, false]);
    await tester.pumpWidget(const SizedBox());
    expect(told, [true, false]);
  });

  test('Password addresses are the sign-in hosts and nothing behind them', () {
    for (final host in [
      'login.microsoftonline.com',
      'login.live.com',
      'adfs.uct.ac.za',
    ]) {
      expect(isPasswordAddress(host), isTrue, reason: host);
    }
    for (final host in [
      '',
      'uct.ac.za',
      'amathuba.uct.ac.za',
      'outlook.office.com',
      'evilmicrosoftonline.com',
      'login.microsoftonline.com.example.org',
    ]) {
      expect(isPasswordAddress(host), isFalse, reason: host);
    }
  });

  test('A slow answer from Android cannot undo a newer one', () async {
    final privacy = ScreenPrivacy();
    final answers = <Completer<void>>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ScreenPrivacy.channel,
      (call) async {
        told.add(call.arguments as bool);
        answers.add(Completer());
        await answers.last.future;
        return null;
      },
    );
    privacy.enter();
    await pumpEventQueue();
    privacy.leave();
    await pumpEventQueue();
    expect(told, [true], reason: 'one message at a time');
    answers.last.complete();
    await pumpEventQueue();
    expect(told, [true, false]);
    answers.last.complete();
  });

  test('Tries again when Android could not clear the flag', () async {
    final privacy = ScreenPrivacy();
    var refusals = 1;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ScreenPrivacy.channel,
      (call) async {
        final private = call.arguments as bool;
        told.add(private);
        if (!private && refusals-- > 0) throw PlatformException(code: 'window');
        return null;
      },
    );
    privacy.enter();
    await pumpEventQueue();
    privacy.leave();
    await pumpEventQueue();
    expect(told, [true, false, false]);
  });
}
