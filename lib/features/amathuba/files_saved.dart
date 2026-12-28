import 'amathuba_account.dart';

/// Which part of Amathuba a file belongs to. Each may count its files anew.
enum FileShelf { announcements, assignments }

/// Remembers on this phone, per student, on which day a file of Amathuba was
/// saved from Ridge. It keeps the file's number and the day, and no name.
///
/// Where a file went is the phone's business, and the student may have deleted
/// it since. So this only ever says when it was saved, and never that it is
/// there.
class FilesSaved extends AccountMemory {
  FilesSaved({super.account})
    : _account = account ?? AmathubaAccount.instance,
      super('amathuba.filesSaved');

  static final instance = FilesSaved();
  static const _keep = 300;

  final AmathubaAccount _account;

  /// Who is connected now. Ask before a file is fetched, and give it to [add].
  String? get student => _account.id;

  /// The file that was saved last comes last.
  Map<String, String> _days = {};

  static String _key(FileShelf shelf, String id) => '${shelf.name}/$id';

  /// The day on campus.
  DateTime? day(FileShelf shelf, String id) =>
      DateTime.tryParse(_days[_key(shelf, id)] ?? '');

  /// [now] is campus time, as ClockScope gives it. Nothing is kept when
  /// [student] is no longer the one who is connected.
  Future<void> add(
    FileShelf shelf,
    String id,
    DateTime now, {
    required String? student,
  }) async {
    if (id.isEmpty || student == null) return;
    // Reading what is kept must not come after this.
    await loaded();
    if (student != this.student) return;
    final key = _key(shelf, id);
    final days = {..._days}..remove(key);
    days[key] = now.toIso8601String().substring(0, 10);
    _days = Map.fromEntries(
      days.entries.skip(days.length > _keep ? days.length - _keep : 0),
    );
    notifyListeners();
    await save();
  }

  @override
  void read(Map<String, dynamic>? saved) => _days = {
    for (final MapEntry(:key, :value) in (saved ?? const {}).entries)
      if (value is String && DateTime.tryParse(value) != null) key: value,
  };

  @override
  Map<String, dynamic> write() => _days;
}
