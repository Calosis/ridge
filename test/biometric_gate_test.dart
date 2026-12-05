import 'dart:async';

import 'package:ridge/core/device_security.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/features/welcome/biometric_gate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TestSecurity extends DeviceSecurity {
  TestSecurity(super.preferences);

  int prompts = 0;
  Completer<bool>? pending;

  @override
  Future<void> check() async {}

  @override
  Future<bool> authenticate() async {
    if (busy) return false;

    prompts++;
    busy = true;
    notifyListeners();
    final success = await (pending = Completer<bool>()).future;
    if (success) locked = false;
    busy = false;
    notifyListeners();
    return success;
  }
}

class _DelayedBiometrics extends LocalAuthentication {
  final available = Completer<List<BiometricType>>();

  @override
  Future<List<BiometricType>> getAvailableBiometrics() => available.future;
}

class TestStore extends CampusStore {
  TestStore(super.preferences);

  late final TestSecurity _security = TestSecurity(preferences);

  @override
  TestSecurity get security => _security;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Disposing device security ignores a late biometric result', () async {
    SharedPreferences.setMockInitialValues({});
    final auth = _DelayedBiometrics();
    final security = DeviceSecurity(
      await SharedPreferences.getInstance(),
      auth: auth,
    );
    var notifications = 0;
    security.addListener(() => notifications++);

    final pending = security.check();
    security.dispose();
    auth.available.complete([BiometricType.face]);
    await pending;

    expect(notifications, 0);
  });

  Future<TestStore> openGate(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'biometricUnlock': true});
    final store = TestStore(await SharedPreferences.getInstance());
    store.studentPortal.authenticated = true;
    store.security.locked = false;
    await tester.pumpWidget(
      MaterialApp(
        home: BiometricGate(store: store, child: const Text('Inside app')),
      ),
    );
    return store;
  }

  void resumeAfterTimeout(WidgetTester tester) {
    // Seed the elapsed background time without waiting five real minutes.
    final dynamic gate = tester.state(find.byType(BiometricGate));
    gate.backgrounded = DateTime.now().subtract(const Duration(minutes: 6));
    gate.didChangeAppLifecycleState(AppLifecycleState.resumed);
  }

  testWidgets('successful unlock survives subsequent prompt resume events', (
    tester,
  ) async {
    final store = await openGate(tester);
    resumeAfterTimeout(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(store.security.prompts, 1);
    store.security.pending!.complete(true);
    await tester.pump();

    final dynamic gate = tester.state(find.byType(BiometricGate));
    gate.didChangeAppLifecycleState(AppLifecycleState.inactive);
    gate.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(store.security.locked, isFalse);
    expect(store.security.prompts, 1);
    expect(find.text('Inside app'), findsOneWidget);

    // A later genuine timeout must still lock and prompt again.
    resumeAfterTimeout(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(store.security.locked, isTrue);
    expect(store.security.prompts, 2);
    store.security.pending!.complete(true);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'background lifecycle during authentication does not rearm lock',
    (tester) async {
      final store = await openGate(tester);
      resumeAfterTimeout(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final dynamic gate = tester.state(find.byType(BiometricGate));
      gate.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(gate.backgrounded, isNull);
      // A resume while authentication is pending must consume any old timeout.
      resumeAfterTimeout(tester);
      expect(gate.backgrounded, isNull);
      store.security.pending!.complete(true);
      await tester.pump();
      gate.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(store.security.locked, isFalse);
      expect(store.security.prompts, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
