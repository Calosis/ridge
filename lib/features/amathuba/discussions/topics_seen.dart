import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../amathuba_account.dart';

/// Remembers on this phone, per student, when they last looked at the threads
/// of a topic.
///
/// Amathuba does not tell Ridge what was read, so this is never called unread.
/// A thread is new when it was posted after the student last looked there and
/// has not been opened. The first list of a course is where that begins:
/// before it there is nothing to compare with, and nothing is called new.
class TopicsSeen extends AccountMemory {
  TopicsSeen({super.account}) : super('amathuba.topicsSeen');

  static final instance = TopicsSeen();
  static const _keep = 300;

  /// When the threads of a course were first listed here.
  Map<String, DateTime> _courses = {};

  /// The newest thread of the last visit, by topic.
  Map<String, DateTime> _topics = {};
  List<String> _opened = [];

  static String _key(OrgUnit course, AmathubaDiscussion topic) =>
      '$course:${topic.id}';

  /// Null while there is nothing to compare with.
  DateTime? since(OrgUnit course, AmathubaDiscussion topic) =>
      _topics[_key(course, topic)] ?? _courses['$course'];

  /// Posted since [since], by somebody else, and not opened yet. Give the
  /// [since] of the moment a page was opened to keep its marks while it is open.
  bool isNew(AmathubaDiscussionPost thread, DateTime? since) {
    final date = thread.date;
    return since != null &&
        date != null &&
        date.isAfter(since) &&
        !thread.deleted &&
        !_opened.contains(thread.id) &&
        !isMine(thread);
  }

  @override
  void read(Map<String, dynamic>? saved) {
    Map<String, DateTime> dates(Object? from) => {
      if (from is Map)
        for (final MapEntry(:key, :value) in from.entries)
          '$key': ?DateTime.tryParse('$value'),
    };
    _courses = dates(saved?['courses']);
    _topics = dates(saved?['topics']);
    final opened = saved?['opened'];
    _opened = opened is List ? opened.whereType<String>().toList() : [];
  }

  @override
  Map<String, dynamic> write() => {
    'courses': {
      for (final entry in _courses.entries)
        entry.key: entry.value.toIso8601String(),
    },
    'topics': {
      for (final entry in _topics.entries)
        entry.key: entry.value.toIso8601String(),
    },
    'opened': _opened,
  };

  /// Starts counting from the first list of this course.
  Future<void> begin(OrgUnit course, DateTime? newest, DateTime now) async {
    // Starting over before this is known would call everything seen.
    await loaded();
    if (!known || _courses.containsKey('$course')) return;
    _courses = _last({..._courses, '$course': newest ?? now});
    await _changed();
  }

  /// The threads of [topic] were on screen, up to the [newest] of them.
  Future<void> look(
    OrgUnit course,
    AmathubaDiscussion topic,
    DateTime? newest,
  ) async {
    await loaded();
    final last = since(course, topic);
    if (!known || newest == null || last != null && !newest.isAfter(last)) {
      return;
    }
    final key = _key(course, topic);
    _topics = _last({..._topics..remove(key), key: newest});
    await _changed();
  }

  /// One thread was opened, and the others in its topic were not.
  Future<void> open(AmathubaDiscussionPost thread) async {
    await loaded();
    if (!known || _opened.contains(thread.id)) return;
    final all = [..._opened, thread.id];
    _opened = all.sublist(all.length > _keep ? all.length - _keep : 0);
    await _changed();
  }

  static Map<String, DateTime> _last(Map<String, DateTime> all) => {
    for (final entry in all.entries.skip(
      all.length > _keep ? all.length - _keep : 0,
    ))
      entry.key: entry.value,
  };

  Future<void> _changed() async {
    notifyListeners();
    // Without room to keep it, it is remembered until Ridge closes.
    await save();
  }
}

/// Whether the student who is signed in wrote this. Never guessed from a name.
bool isMine(AmathubaDiscussionPost post) =>
    post.authorId != null && post.authorId == AmathubaAccount.instance.id;
