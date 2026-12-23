import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'mark_plan.dart';

/// A short id for something the student added.
String newStudyId([Random? random]) {
  final source = random ?? Random();
  return [
    DateTime.now().microsecondsSinceEpoch.toRadixString(36),
    source.nextInt(1 << 30).toRadixString(36),
  ].join('-');
}

/// The mark plans of one account, encrypted on this device.
///
/// They never leave it: nothing here is sent, notified or shown on a
/// home-screen widget. Released Amathuba marks are not part of them.
class MarkPlanStore extends ChangeNotifier {
  MarkPlanStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  /// The scope of someone who is not signed in.
  static const visitor = 'visitor';

  String? _scope;
  int _turn = 0;

  /// Changes when another account comes into use. A screen that was opened
  /// before that must not show or save anything any more.
  int get turn => _turn;
  bool _disposed = false;
  Future<void> _writes = Future.value();
  Future<void>? _opening;

  List<MarkPlan> _plans = const [];
  List<MarkPlan> get plans => _plans;

  List<MarkPlan> _fromVisitor = const [];

  /// Courses that were typed in before signing in. They stay with the visitor
  /// until [bringFromVisitor].
  List<MarkPlan> get fromVisitor => _fromVisitor;

  bool _loaded = false;

  /// The plans have been read, or could not be.
  bool get loaded => _loaded;

  bool _unreadable = false;

  /// The device could not open or save the plans. Changes last until Ridge
  /// closes, and what was saved before is left alone.
  bool get unreadable => _unreadable;

  static String _key(String scope) => 'study.marks.v1.$scope';

  /// Shows the plans of another account, or of the visitor. They are read when
  /// a screen asks for them with [open].
  void use(String scope) {
    if (_scope == scope) return;
    _scope = scope;
    _turn++;
    _plans = const [];
    _fromVisitor = const [];
    _loaded = false;
    _unreadable = false;
    _opening = null;
    if (hasListeners) open();
    _changed();
  }

  /// Reads the plans once. Call it again to retry after [unreadable].
  Future<void> open() {
    if (_loaded && !_unreadable) return Future.value();
    return _opening ??= _read(_turn);
  }

  Future<void> _read(int turn) async {
    final scope = _scope;
    if (scope == null) return;
    List<MarkPlan>? found;
    var waiting = const <MarkPlan>[];
    try {
      await _writes;
      found = _parse(await _storage.read(key: _key(scope)));
      if (scope != visitor) {
        waiting = _parse(await _storage.read(key: _key(visitor)));
      }
    } on Exception {
      found = null;
    }
    if (_disposed || turn != _turn) return;
    _fromVisitor = waiting;
    _opening = null;
    // What was typed while the device refused is newer than what it holds.
    if (found != null && _plans.isEmpty) _plans = found;
    _unreadable = found == null;
    _loaded = true;
    _changed();
  }

  static List<MarkPlan> _parse(String? text) {
    if (text == null) return const [];
    try {
      final data = jsonDecode(text);
      return [
        for (final plan in data is List ? data : const [])
          if (plan is Map) MarkPlan.fromJson(Map<String, dynamic>.from(plan)),
      ];
    } on FormatException {
      return const [];
    }
  }

  MarkPlan? byId(String id) =>
      _plans.where((plan) => plan.id == id).firstOrNull;

  /// The plan of an Amathuba course. A course that was typed in with the same
  /// code counts as the same one, until it belongs to another Amathuba course.
  MarkPlan? forCourse(String amathubaId, String code) =>
      _plans.where((plan) => plan.amathubaId == amathubaId).firstOrNull ??
      _plans
          .where(
            (plan) =>
                plan.amathubaId == null &&
                code.isNotEmpty &&
                plan.code.toUpperCase() == code.toUpperCase(),
          )
          .firstOrNull;

  Future<void> save(MarkPlan plan) {
    final at = _plans.indexWhere((known) => known.id == plan.id);
    _plans = at < 0 ? [..._plans, plan] : ([..._plans]..[at] = plan);
    return _write();
  }

  /// Moves [fromVisitor] to this account. They are saved here before they are
  /// taken away there.
  Future<void> bringFromVisitor() async {
    final waiting = _fromVisitor, turn = _turn;
    if (waiting.isEmpty) return;
    final known = {for (final plan in _plans) plan.id};
    _plans = [
      ..._plans,
      for (final plan in waiting)
        if (!known.contains(plan.id)) plan,
    ];
    _fromVisitor = const [];
    await _write();
    if (_unreadable || turn != _turn) return;
    try {
      await _storage.delete(key: _key(visitor));
    } on Exception {
      // They are offered again, and adding them twice changes nothing.
    }
  }

  Future<void> remove(String id) {
    _plans = [
      for (final plan in _plans)
        if (plan.id != id) plan,
    ];
    return _write();
  }

  Future<void> _write() {
    _changed();
    final scope = _scope, turn = _turn;
    if (scope == null || _unreadable) return Future.value();
    final text = jsonEncode([for (final plan in _plans) plan.toJson()]);
    return _writes = _writes.then((_) async {
      try {
        await _storage.write(key: _key(scope), value: text);
      } on Exception {
        if (_disposed || turn != _turn) return;
        _unreadable = true;
        _changed();
      }
    });
  }

  /// Whether an account has plans on this device.
  Future<bool> hasFor(String scope) async {
    if (scope == _scope && _loaded && !_unreadable) return _plans.isNotEmpty;
    await _writes;
    return _parse(await _storage.read(key: _key(scope))).isNotEmpty;
  }

  /// Deletes everything one account added on this device. Throws when the
  /// device does not do it.
  Future<void> deleteFor(String scope) async {
    await _writes;
    await _storage.delete(key: _key(scope));
    if (_disposed || scope != _scope) return;
    _turn++;
    _plans = const [];
    _loaded = true;
    _unreadable = false;
    _opening = null;
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
