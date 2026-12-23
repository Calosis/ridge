import '../amathuba/amathuba_account.dart';

/// Overdue work the student has put aside, per student. Amathuba only knows
/// whether it is done.
class OverdueSeen extends AccountMemory {
  OverdueSeen({super.account}) : super('notices.overdueSeen');

  Set<String> _ids = {};
  bool _disposed = false;

  bool contains(String id) => _ids.contains(id);

  @override
  void read(Map<String, dynamic>? saved) => _ids = {
    if (saved?['ids'] case final List<dynamic> ids) ...ids.whereType<String>(),
  };

  @override
  Map<String, dynamic> write() => {'ids': _ids.toList()};

  /// Waits until what was saved for this student is in memory.
  Future<void> ready() => loaded();

  /// Puts [ids] aside. Of the earlier ones, only those still in [listed] stay:
  /// work that is done or long past does not come back.
  Future<void> add(Iterable<String> ids, {required Set<String> listed}) async {
    _ids = {..._ids.where(listed.contains), ...ids};
    notifyListeners();
    await save();
  }

  @override
  void notifyListeners() {
    // Amathuba can still be saying who is connected while Ridge closes.
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Another connection. What was put aside before anyone knew who it was
  /// belongs to nobody.
  void connectionChanged() {
    if (known) return;
    read(null);
    notifyListeners();
  }
}
