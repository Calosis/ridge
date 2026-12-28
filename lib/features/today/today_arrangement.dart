import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/campus_store.dart';
import 'today_moment.dart';

/// How a student wants Today, kept on this phone. It says nothing about the
/// student, so it stays when somebody signs out, like the pins in the Hub.
class TodayArrangement extends ChangeNotifier {
  TodayArrangement(this._preferences) {
    _read();
  }

  /// One for the page and its sheet.
  static TodayArrangement of(CampusStore store) =>
      _known[store] ??= TodayArrangement(store.preferences);

  static final _known = Expando<TodayArrangement>();
  static const _key = 'today.arrangement.v1';

  /// The student card was a tile until it became a pin.
  static const _card = 'card';

  final SharedPreferences _preferences;

  /// The student's own order. Null while Ridge decides by the time of day.
  List<TodayTile>? _order;
  final _off = <TodayTile>{};

  /// The card had been hidden on this phone. Kept for good, because it still
  /// says that nobody wants it on Home: see `TodayShelf`.
  bool get hidCard => _hidCard;
  bool _hidCard = false;

  bool get isOwnOrder => _order != null;
  bool get isUntouched => !isOwnOrder && _off.isEmpty;

  bool shows(TodayTile tile) => !_off.contains(tile);

  /// Every tile, shown or not: in the student's order, or in [suggested]. One
  /// that is new in this version of Ridge comes where Ridge suggests it.
  List<TodayTile> all(List<TodayTile> suggested) => switch (_order) {
    null => suggested,
    final own => [...own, ...suggested.where((tile) => !own.contains(tile))],
  };

  Future<void> show(TodayTile tile, bool value) {
    value ? _off.remove(tile) : _off.add(tile);
    return _save();
  }

  Future<void> setOrder(List<TodayTile> order) {
    _order = List.unmodifiable(order);
    return _save();
  }

  /// Back to how Ridge arranges it.
  Future<void> reset() {
    _order = null;
    _off.clear();
    return _save();
  }

  void _read() {
    try {
      final saved = jsonDecode(_preferences.getString(_key) ?? '{}');
      if (saved is! Map) return;
      List<TodayTile> tiles(Object? ids) => [
        if (ids is List)
          for (final id in ids) ?TodayTile.byId('$id'),
      ];
      final order = tiles(saved['order']);
      _order = order.isEmpty ? null : {...order}.toList();
      final off = saved['off'];
      _off.addAll(tiles(off));
      _hidCard = off is List && off.contains(_card);
    } on FormatException {
      // Ridge’s own order is always a good one.
    }
  }

  Future<void> _save() async {
    notifyListeners();
    List<String> ids(Iterable<TodayTile> tiles) => [
      for (final tile in tiles) tile.id,
    ];
    await (isUntouched && !_hidCard
        ? _preferences.remove(_key)
        : _preferences.setString(
            _key,
            jsonEncode({
              if (_order case final order?) 'order': ids(order),
              'off': [...ids(_off), if (_hidCard) _card],
            }),
          ));
  }
}
