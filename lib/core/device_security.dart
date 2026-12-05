import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Optional device gate for an existing UCT session. Passwords stay in SSO.
class DeviceSecurity extends ChangeNotifier {
  DeviceSecurity(this.preferences, {LocalAuthentication? auth})
    : auth = auth ?? LocalAuthentication() {
    locked = enabled;
  }

  final SharedPreferences preferences;
  final LocalAuthentication auth;
  bool _disposed = false;
  bool available = false;
  bool face = false;
  bool busy = false;
  bool locked = false;

  bool get enabled => preferences.getBool('biometricUnlock') ?? false;

  bool get asked => preferences.getBool('biometricAsked') ?? false;

  Future<void> check() async {
    if (_disposed) return;
    try {
      final types = await auth.getAvailableBiometrics();
      if (_disposed) return;
      available = types.isNotEmpty;
      face = types.contains(BiometricType.face);
    } catch (_) {
      available = false;
    }
    _notify();
  }

  Future<bool> authenticate() async {
    if (busy || _disposed) return false;

    busy = true;
    notifyListeners();
    try {
      final success = await auth.authenticate(
        localizedReason: 'Unlock your UCT results, mail and timetable',
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
      if (_disposed) return false;
      if (success) locked = false;
      return success;
    } catch (_) {
      return false;
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<bool> enable() async {
    if (!await authenticate()) return false;

    await preferences.setBool('biometricUnlock', true);
    await preferences.setBool('biometricAsked', true);
    _notify();
    return true;
  }

  Future<void> decline() async {
    await preferences.setBool('biometricAsked', true);
    _notify();
  }

  Future<void> disable() async {
    await preferences.setBool('biometricUnlock', false);
    locked = false;
    _notify();
  }

  void lock() {
    if (!_disposed && enabled && !locked) {
      locked = true;
      notifyListeners();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
