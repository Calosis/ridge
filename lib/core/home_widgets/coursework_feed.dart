import 'package:flutter/foundation.dart';

import '../../data/amathuba/amathuba_activity.dart';

/// The coursework Amathuba last returned, for what lives outside its tab:
/// Today and the home-screen widgets.
///
/// Amathuba looks 14 days back and [reach] ahead of [synced], so an older list
/// knows less than a week ahead. Completed work and work without a due date are
/// in here too.
class CourseworkFeed extends ChangeNotifier {
  static final instance = CourseworkFeed();

  static const reach = Duration(days: 7);

  /// The week that follows [items], for the week ahead. It stands apart,
  /// because "due soon" means one week everywhere else. Null when Amathuba
  /// didn't give it.
  List<AmathubaActivity>? get later => _later;
  List<AmathubaActivity>? _later;

  /// Up to when [items] and [later] together have everything that is due.
  DateTime? get knownUntil => _synced?.add(_later == null ? reach : reach * 2);

  /// Null while nothing has loaded since the app started. That never means
  /// that nothing is due.
  List<AmathubaActivity>? get items => _items;
  List<AmathubaActivity>? _items;

  /// When [items] came from Amathuba.
  DateTime? get synced => _synced;
  DateTime? _synced;

  /// What the widgets still know from the last time Ridge ran, for the Amathuba
  /// tab alone, and only until Amathuba has answered. It is no part of [items],
  /// because Home, the notices and the reminders need to know, not to remember.
  final remembered = ValueNotifier<RememberedWork?>(null);

  /// Amathuba is not connected, which has been found out since Ridge started.
  /// What the widgets saved before that is about nobody then.
  bool get ended => _ended;
  bool _ended = false;

  void publish(
    List<AmathubaActivity> items,
    DateTime synced, {
    List<AmathubaActivity>? later,
  }) {
    _ended = false;
    _items = List.unmodifiable(items);
    _later = later == null ? null : List.unmodifiable(later);
    _synced = synced;
    remembered.value = null;
    notifyListeners();
  }

  /// Amathuba is not connected any more, or belongs to somebody else now.
  void clear() {
    _ended = true;
    remembered.value = null;
    _items = _later = null;
    _synced = null;
    notifyListeners();
  }
}
