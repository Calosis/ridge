import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../api/portal/student_portal.dart';
import 'focus_alerts.dart';
import 'focus_timer.dart';
import 'mark_plan_store.dart';

export 'focus_timer.dart';
export 'mark_plan_store.dart';

/// Everything the study tools keep on this device, for whoever is using it.
///
/// What a student adds belongs to their account and returns when that account
/// signs in again. Without an account it belongs to the visitor. An expired
/// session is not a sign-out: the last account stays in use until
/// [signedOut] or until someone else signs in.
class StudyDesk {
  StudyDesk(
    this.preferences,
    this.portal, {
    FlutterSecureStorage? storage,
    FocusAlerts? alerts,
    DateTime Function()? clock,
  }) : marks = MarkPlanStore(storage: storage),
       focus = FocusTimer(preferences, alerts: alerts, clock: clock) {
    portal.addListener(_account);
    _account();
  }

  final SharedPreferences preferences;
  final StudentPortal portal;
  final MarkPlanStore marks;
  final FocusTimer focus;

  static const _ownerKey = 'study.owner';
  static const visitor = MarkPlanStore.visitor;

  /// Accounts are told apart by a digest, never by a student number.
  static String _scope(String account) =>
      sha256.convert(utf8.encode('ridge-study|$account')).toString();

  void _account() {
    final account = portal.authenticated ? portal.personId : null;
    if (account != null && account.isNotEmpty) {
      final scope = _scope(account);
      if (preferences.getString(_ownerKey) != scope) {
        unawaited(preferences.setString(_ownerKey, scope));
      }
      _use(scope);
    } else {
      _use(preferences.getString(_ownerKey) ?? visitor);
    }
  }

  String _inUse = visitor;

  void _use(String scope) {
    _inUse = scope;
    marks.use(scope);
    focus.use(scope);
  }

  /// Hides what the account added and stops its timer, at once. Nothing is
  /// deleted.
  Future<void> signedOut() async {
    if (focus.current != null) focus.stop();
    _use(visitor);
    await preferences.remove(_ownerKey);
  }

  /// What an account has on this device, in words that follow "your". Without
  /// [account] it is about whoever is using Ridge, also when their session
  /// has expired.
  Future<List<String>> find([String? account]) async {
    final scope = account == null ? _inUse : _scope(account);
    return [
      if (await marks.hasFor(scope)) 'typed-in marks',
      if (focus.hasFor(scope)) 'study history',
    ];
  }

  /// Deletes what one account added, and stops its timer. Throws when the
  /// device does not do it. See [find] for [account].
  Future<void> delete([String? account]) async {
    final scope = account == null ? _inUse : _scope(account);
    await marks.deleteFor(scope);
    await focus.deleteFor(scope);
  }

  void dispose() {
    portal.removeListener(_account);
    marks.dispose();
    focus.dispose();
  }
}
