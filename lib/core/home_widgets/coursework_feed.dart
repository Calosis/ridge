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

  /// Null while nothing has loaded since the app started. That never means
  /// that nothing is due.
  List<AmathubaActivity>? get items => _items;
  List<AmathubaActivity>? _items;

  /// When [items] came from Amathuba.
  DateTime? get synced => _synced;
  DateTime? _synced;

  void publish(List<AmathubaActivity> items, DateTime synced) {
    _items = List.unmodifiable(items);
    _synced = synced;
    notifyListeners();
  }

  /// Amathuba is not connected any more, or belongs to somebody else now.
  void clear() {
    _items = null;
    _synced = null;
    notifyListeners();
  }
}
