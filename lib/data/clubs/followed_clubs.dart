import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../personal/personal_calendar.dart';

/// The clubs a student keeps at the top. On this phone only: a faith or a
/// political society says a lot about somebody.
///
/// Every account has a list of its own, and so has a visitor, in the same
/// spaces as the student's own calendar.
class FollowedClubs extends ChangeNotifier {
  FollowedClubs(this.preferences, this._personal) {
    _space = _personal.space;
    _read();
    _personal.addListener(_moved);
  }

  final SharedPreferences preferences;
  final PersonalCalendar _personal;
  late String _space;
  List<String> _ids = const [];

  static String keyOf(String space) => 'clubs.followed.$space';

  /// The newest last.
  List<String> get ids => _ids;

  bool contains(String id) => _ids.contains(id);

  Future<void> set(String id, {required bool followed}) async {
    if (contains(id) == followed) return;
    _ids = List.unmodifiable([
      for (final other in _ids)
        if (other != id) other,
      if (followed) id,
    ]);
    notifyListeners();
    await preferences.setStringList(keyOf(_space), _ids);
  }

  /// Whether [account], a `StudentPortal.personId`, follows any here, in words
  /// that fit after "your". Null is whoever uses Ridge now.
  Future<List<String>> find([String? account]) async => [
    if (preferences.getStringList(_keyFor(account))?.isNotEmpty ?? false)
      'followed clubs',
  ];

  /// Forgets what [account] follows, and nobody else's.
  Future<void> delete([String? account]) async {
    final key = _keyFor(account);
    if (!await preferences.remove(key)) {
      throw StateError('The followed clubs are still on this phone');
    }
    if (key == keyOf(_space)) {
      _read();
      notifyListeners();
    }
  }

  String _keyFor(String? account) =>
      keyOf(account == null ? _space : PersonalCalendar.spaceOf(account));

  void _moved() {
    if (_personal.space == _space) return;
    _space = _personal.space;
    _read();
    notifyListeners();
  }

  void _read() => _ids = List.unmodifiable(
    preferences.getStringList(keyOf(_space)) ?? const <String>[],
  );

  @override
  void dispose() {
    _personal.removeListener(_moved);
    super.dispose();
  }
}
