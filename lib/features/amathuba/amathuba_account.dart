import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../data/amathuba/brightspace_json.dart';

/// Which student the Amathuba connection on this phone belongs to.
///
/// Amathuba's own user number. It is asked for once per connection and says
/// nothing until then. What Ridge remembers for a student is kept under it, see
/// [AccountMemory].
class AmathubaAccount extends ChangeNotifier {
  AmathubaAccount();

  static final instance = AmathubaAccount();
  static const _key = 'amathuba.account.v1';

  String? _id;

  /// Goes up whenever the connection changes, so that a late answer about the
  /// previous one is dropped.
  int _connection = 0;

  /// Null without a connection, and until Amathuba has said who it is.
  String? get id => _id;

  /// Reads who it was when Ridge last ran.
  Future<void> load() async {
    final connection = _connection;
    try {
      final preferences = await SharedPreferences.getInstance();
      if (connection == _connection) _set(preferences.getString(_key));
    } catch (_) {
      // Asked again by [identify].
    }
  }

  /// Asks Amathuba who is signed in, unless that is known. Set [again] right
  /// after a sign-in. Without an answer the student stays unknown and a later
  /// call tries again.
  Future<void> identify(AmathubaClient client, {bool again = false}) async {
    if (again) {
      await ended();
    } else {
      await load();
    }
    if (_id != null || !client.connected) return;
    final connection = _connection, session = client.sessionRevision;
    try {
      final data = brightspaceObject(
        await client.lms('GET', await client.lmsPath('lp', 'users/whoami')),
      );
      final id = brightspaceId(data['Identifier']);
      if (connection != _connection ||
          session != client.sessionRevision ||
          !client.connected) {
        return;
      }
      _set(id);
      await (await SharedPreferences.getInstance()).setString(_key, id);
    } catch (_) {
      // Unknown is safe: nothing is read or kept for an unknown student.
    }
  }

  /// The connection is gone. The next one can be a different student.
  Future<void> ended() async {
    _connection++;
    _set(null);
    try {
      await (await SharedPreferences.getInstance()).remove(_key);
    } catch (_) {
      // [identify] asks again after a sign-in, whatever is still stored.
    }
  }

  void _set(String? id) {
    if (id == _id) return;
    _id = id;
    notifyListeners();
  }
}

/// Something Ridge remembers on this phone for one student at a time.
///
/// Each account has its own copy. While it is not known who is connected there
/// is nothing to see and nothing is written, so one student's things never show
/// for another.
abstract class AccountMemory extends ChangeNotifier {
  AccountMemory(this._name, {AmathubaAccount? account})
    : _account = account ?? AmathubaAccount.instance {
    _owner = _account.id;
    _account.addListener(_accountChanged);
  }

  final String _name;
  final AmathubaAccount _account;

  /// Whose copy is in memory.
  String? _owner;
  Future<void>? _loading;

  /// Goes up when everything is forgotten. Reading or writing that began before
  /// then must not bring anything back.
  int _revision = 0;

  /// Whether it is known who is connected.
  @protected
  bool get known => _owner != null;

  /// Replaces what is in memory. Null means nothing is remembered.
  @protected
  void read(Map<String, dynamic>? saved);

  /// What to keep.
  @protected
  Map<String, dynamic> write();

  Future<void> load() => _loading = _load();

  /// Waits for a load that is running, or loads if nobody has.
  @protected
  Future<void> loaded() => _loading ?? load();

  Future<void> _load() async {
    final revision = _revision;
    await _account.load();
    _adopt();
    final owner = _owner;
    if (owner == null) return;
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = jsonDecode(
        preferences.getString('$_name.v2.$owner') ?? '{}',
      );
      if (revision != _revision ||
          owner != _owner ||
          saved is! Map<String, dynamic>) {
        return;
      }
      read(saved);
      notifyListeners();
    } catch (_) {
      // Nothing is remembered then.
    }
  }

  void _accountChanged() {
    if (_adopt()) unawaited(load());
  }

  /// Drops the previous student's copy at once, before anything is awaited.
  bool _adopt() {
    if (_owner == _account.id) return false;
    _owner = _account.id;
    read(null);
    notifyListeners();
    return true;
  }

  /// Keeps the current state for whoever is connected. False when it could not
  /// be kept and lasts only until Ridge closes.
  @protected
  Future<bool> save() async {
    final owner = _owner, revision = _revision;
    if (owner == null) return false;
    final value = jsonEncode(write());
    try {
      final preferences = await SharedPreferences.getInstance();
      if (revision != _revision) return false;
      return await preferences.setString('$_name.v2.$owner', value);
    } catch (_) {
      return false;
    }
  }

  /// After signing out: every account's copy on this phone goes.
  Future<void> forget() async {
    _clear();
    try {
      final preferences = await SharedPreferences.getInstance();
      await Future.wait([
        for (final key in preferences.getKeys().toList())
          if (key.startsWith('$_name.')) preferences.remove(key),
      ]);
    } catch (_) {
      // Nothing was kept.
    }
    // Also what was read while the copies were still there.
    _clear();
  }

  void _clear() {
    _revision++;
    read(null);
    notifyListeners();
  }

  @override
  void dispose() {
    _account.removeListener(_accountChanged);
    super.dispose();
  }
}
