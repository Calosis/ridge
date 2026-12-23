import '../../data/amathuba/amathuba_learning.dart';
import 'amathuba_account.dart';

/// Remembers on this phone, per student, which course updates were seen.
///
/// Amathuba does not report read state. An update is new when it arrived after
/// the last visit to the updates list and has not been opened. Until a first
/// visit there is nothing to compare with, so nothing is called new.
class UpdatesSeen extends AccountMemory {
  UpdatesSeen({super.account}) : super('amathuba.updatesSeen');

  static final instance = UpdatesSeen();
  static const _keep = 200;

  DateTime? _since;
  List<String> _opened = [];

  /// The newest update of the last visit.
  DateTime? get since => _since;

  bool isNew(AmathubaUpdate update) {
    final since = _since, date = update.date;
    return since != null &&
        date != null &&
        date.isAfter(since) &&
        !_opened.contains(update.id);
  }

  @override
  void read(Map<String, dynamic>? saved) {
    _since = DateTime.tryParse('${saved?['since']}');
    final opened = saved?['opened'];
    _opened = [
      if (opened is List)
        for (final id in opened)
          if (id is String) id,
    ];
  }

  @override
  Map<String, dynamic> write() => {
    'since': _since?.toIso8601String(),
    'opened': _opened,
  };

  /// Starts counting from the first list this student receives here.
  Future<void> begin(Iterable<AmathubaUpdate> updates, DateTime now) async {
    // Starting over before this is known would call everything read.
    await loaded();
    if (_since == null) await _seenUntil(_newest(updates) ?? now);
  }

  Future<void> open(AmathubaUpdate update) => markOpened([update]);

  Future<void> markOpened(Iterable<AmathubaUpdate> updates) async {
    final ids = [
      for (final update in updates)
        if (isNew(update)) update.id,
    ];
    if (ids.isEmpty) return;
    final all = [..._opened, ...ids];
    _opened = all.sublist(all.length > _keep ? all.length - _keep : 0);
    await _changed();
  }

  /// The whole list was on screen: everything up to its newest item is seen.
  Future<void> markAllSeen(Iterable<AmathubaUpdate> updates) async {
    final newest = _newest(updates);
    if (newest != null) await _seenUntil(newest);
  }

  Future<void> _seenUntil(DateTime date) async {
    if (!known || _since != null && !date.isAfter(_since!)) return;
    _since = date;
    _opened = [];
    await _changed();
  }

  Future<void> _changed() async {
    notifyListeners();
    // Without room to keep it, it is remembered until Ridge closes.
    await save();
  }

  static DateTime? _newest(Iterable<AmathubaUpdate> updates) => updates
      .map((update) => update.date)
      .nonNulls
      .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
}
