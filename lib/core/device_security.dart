import 'dart:ui' show AppLifecycleState;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screen_privacy.dart';

const _screenLock = 'your phone’s PIN or pattern';
const _passcode = 'your passcode';

/// What the phone recognises its owner by, in the words its owner knows.
///
/// A finger or a face comes first where there is one. Behind it, and alone
/// without it, stands the lock of the phone itself.
enum UnlockWay {
  fingerprint('your fingerprint', _screenLock),
  face('your face', _screenLock),

  /// Android with both, or that does not say. Its own prompt takes either.
  either('your fingerprint or face', _screenLock),

  /// Android without a finger or face that apps may use.
  screenLock(_screenLock, _screenLock),
  touchId('Touch ID', _passcode),
  faceId('Face ID', _passcode),
  passcode(_passcode, _passcode);

  const UnlockWay(this.words, this.backup);

  /// As after "Unlock with".
  final String words;

  /// What works as well, for whoever knows it. Android does not tell apps
  /// which kind of screen lock it has.
  final String backup;

  bool get onlyBackup => words == backup;
}

/// Why the last question did not open Ridge, when it was not the student who
/// closed it.
enum UnlockTrouble {
  tooManyTries('Too many tries. Wait a moment, then try again.'),
  failed('That didn’t work. Try again.');

  const UnlockTrouble(this.words);

  final String words;
}

/// Optional device gate for an existing UCT session. Passwords stay in SSO.
///
/// The phone asks, in its own dialog: for a finger or a face first, and for its
/// own screen lock behind that. Ridge only learns whether it was the owner.
///
/// Only being away locks it: Ridge in the background for longer than
/// [patience], or than [errand] when Ridge itself sent the person elsewhere. A
/// screenshot, the notification shade or a permission question leaves Ridge in
/// the foreground and does nothing here.
class DeviceSecurity extends ChangeNotifier {
  DeviceSecurity(
    this.preferences, {
    LocalAuthentication? auth,
    DateTime Function()? now,
  }) : auth = auth ?? LocalAuthentication(),
       _now = now ?? DateTime.now {
    locked = enabled;
  }

  final SharedPreferences preferences;
  final LocalAuthentication auth;
  final DateTime Function() _now;

  /// How long Ridge may be out of sight before it asks again.
  static const patience = Duration(minutes: 5);

  /// The same for a trip that Ridge started: long enough to find a file or
  /// read a page, short enough that a phone left lying in the browser locks.
  static const errand = Duration(minutes: 30);

  /// How soon Ridge leaves the screen after opening something else. A slow
  /// phone needs a few seconds for a file picker.
  static const _hop = Duration(seconds: 10);

  DateTime? _leftAt;
  DateTime? _openedAt;
  bool _outside = false;
  bool _disposed = false;
  bool _leftWhileBusy = false;

  /// Whether the phone has a screen lock. Null until it has said so.
  bool? available;
  UnlockWay way = UnlockWay.either;
  bool busy = false;
  bool locked = false;

  UnlockTrouble? trouble;

  /// The phone took its question back because Ridge went out of sight. It is
  /// asked again when Ridge returns.
  bool interrupted = false;

  static const _enabled = 'biometricUnlock';
  static const _asked = 'biometricAsked';
  static const _told = 'unlockTakesScreenLock';
  static const _lost = 'unlockLostScreenLock';

  bool get enabled => preferences.getBool(_enabled) ?? false;

  bool get asked => preferences.getBool(_asked) ?? false;

  /// The lock was switched on when only a finger or a face opened it, and the
  /// student has not read yet that the phone's own lock does too.
  bool get widened => enabled && !(preferences.getBool(_told) ?? false);

  /// The phone had no screen lock any more when Ridge had to ask. Whoever holds
  /// it could set a new one, so from here only signing in with UCT leads back.
  bool get lost => enabled && (preferences.getBool(_lost) ?? false);

  Future<void> check() async {
    if (_disposed) return;
    try {
      final types = await auth.getAvailableBiometrics();
      final secured = types.isNotEmpty || await auth.isDeviceSupported();
      final way = types.contains(BiometricType.face)
          ? UnlockWay.faceId
          : types.contains(BiometricType.fingerprint)
          ? UnlockWay.touchId
          : defaultTargetPlatform == TargetPlatform.iOS
          ? UnlockWay.passcode
          : types.isEmpty
          ? UnlockWay.screenLock
          : await _androidWay();
      if (_disposed) return;
      available = secured;
      this.way = way;
    } catch (_) {
      // Nothing was learnt, so what was known before still holds.
    }
    _notify();
  }

  /// Android says how strong the recognition is, never whether it is a finger
  /// or a face. What the phone was built with narrows that down.
  static Future<UnlockWay> _androidWay() async {
    try {
      final ways = await ScreenPrivacy.channel.invokeListMethod<String>(
        'unlockWays',
      );
      return switch (ways) {
        ['fingerprint'] => UnlockWay.fingerprint,
        ['face'] => UnlockWay.face,
        _ => UnlockWay.either,
      };
    } catch (_) {
      return UnlockWay.either;
    }
  }

  /// The phone shows [reason] above its own question.
  Future<bool> authenticate({String reason = 'Unlock Ridge'}) async {
    if (busy || _disposed || lost) return false;

    busy = true;
    trouble = null;
    interrupted = false;
    _leftWhileBusy = false;
    notifyListeners();
    try {
      final success = await auth.authenticate(
        localizedReason: reason,
        // The phone's own screen lock stands behind the finger or the face.
        biometricOnly: false,
        // A recognised face opens Ridge as it opens the phone, without a
        // second tap on "Confirm".
        sensitiveTransaction: false,
        // Up to Android 10 the screen lock is a page of its own over Ridge.
        // With this on, coming back from it asks for the PIN a second time.
        // [interrupted] does the same work without that.
        persistAcrossBackgrounding: false,
      );
      if (_disposed) return false;
      if (success) {
        locked = false;
      } else {
        trouble = UnlockTrouble.failed;
      }
      return success;
    } on LocalAuthException catch (error) {
      if (_disposed) return false;
      switch (error.code) {
        case LocalAuthExceptionCode.noCredentialsSet:
          available = false;
          if (enabled && locked) await preferences.setBool(_lost, true);
        case LocalAuthExceptionCode.temporaryLockout ||
            LocalAuthExceptionCode.biometricLockout:
          trouble = UnlockTrouble.tooManyTries;
        case LocalAuthExceptionCode.systemCanceled:
          interrupted = _leftWhileBusy;
        case LocalAuthExceptionCode.userCanceled ||
            LocalAuthExceptionCode.userRequestedFallback ||
            LocalAuthExceptionCode.timeout:
          break;
        default:
          trouble = UnlockTrouble.failed;
      }
      return false;
    } catch (_) {
      trouble = UnlockTrouble.failed;
      return false;
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<bool> enable() async {
    if (!await authenticate(reason: 'Lock Ridge')) return false;

    await preferences.setBool(_enabled, true);
    await preferences.setBool(_asked, true);
    await preferences.setBool(_told, true);
    _notify();
    return true;
  }

  Future<void> decline() async {
    await preferences.setBool(_asked, true);
    _notify();
  }

  Future<void> disable() async {
    // Someone who lost the lock did not choose to be without it.
    if (lost) await preferences.setBool(_asked, false);
    await preferences.setBool(_enabled, false);
    await preferences.remove(_lost);
    locked = false;
    trouble = null;
    _notify();
  }

  /// The student has read what [widened] is about.
  Future<void> understood() async {
    await preferences.setBool(_told, true);
    _notify();
  }

  /// iPhone has no address for the page where a passcode is set.
  static bool get canOpenSettings =>
      defaultTargetPlatform == TargetPlatform.android;

  /// Opens the phone's page for a new screen lock. False when it has none.
  Future<bool> openSettings() async {
    try {
      return await ScreenPrivacy.channel.invokeMethod<bool>('setScreenLock') ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Ridge itself opened a file picker, the share sheet, the browser or
  /// another app. The time spent there is part of using Ridge. False when
  /// nothing opened after all.
  void openedOutside(bool opened) => _openedAt = opened ? _now() : null;

  /// Follows the app between foreground and background. Returns whether coming
  /// back asks for the lock.
  bool follow(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive || AppLifecycleState.hidden:
        final opened = _openedAt;
        _openedAt = null;
        if (opened != null && _now().difference(opened) <= _hop) {
          _outside = true;
        }
      case AppLifecycleState.paused:
        // An unlock prompt can also put Ridge in the background.
        if (busy) {
          _leftWhileBusy = true;
        } else {
          _leftAt ??= _now();
        }
      case AppLifecycleState.resumed:
        final left = _leftAt, limit = _outside ? errand : patience;
        _leftAt = null;
        _openedAt = null;
        _outside = false;
        if (left == null || busy || !enabled) return false;

        final away = _now().difference(left);
        // A clock that went back cannot say how long it was.
        if (away <= limit && !away.isNegative) return false;
        lock();
        return true;
      case AppLifecycleState.detached:
        break;
    }
    return false;
  }

  void lock() {
    if (!_disposed && enabled && !locked) {
      locked = true;
      trouble = null;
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
