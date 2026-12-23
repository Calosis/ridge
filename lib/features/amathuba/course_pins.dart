import '../../data/amathuba/amathuba_learning.dart';
import 'amathuba_account.dart';

/// Pins a student made in Ridge, on top of the ones that come from Amathuba.
///
/// They stay on this phone: Ridge never changes pins on the Amathuba server.
class CoursePins extends AccountMemory {
  CoursePins({super.account}) : super('amathuba.coursePins');

  static final instance = CoursePins();

  Map<String, bool> _changes = {};

  bool contains(AmathubaCourse course) => _changes[course.id] ?? course.pinned;

  @override
  void read(Map<String, dynamic>? saved) => _changes = {
    for (final MapEntry(:key, :value) in (saved ?? const {}).entries)
      if (value is bool) key: value,
  };

  @override
  Map<String, dynamic> write() => _changes;

  /// Applies at once. Returns false when the phone could not keep the change.
  Future<bool> toggle(AmathubaCourse course) async {
    final pinned = !contains(course);
    _changes = {..._changes}..remove(course.id);
    if (pinned != course.pinned) _changes[course.id] = pinned;
    notifyListeners();
    return save();
  }

  /// This year's courses, pinned ones first, then pins from other years.
  List<AmathubaCourse> shelf(
    List<AmathubaCourse> current,
    List<AmathubaCourse> all,
  ) => [
    ...current.where(contains),
    ...current.where((course) => !contains(course)),
    ...all.where((course) => contains(course) && !current.contains(course)),
  ];
}
