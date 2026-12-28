import '../../../api/amathuba/course_tools_api.dart';
import '../../../data/amathuba/assignment_deadline.dart';
import '../../../data/portal/student_models.dart';

/// One reply, and the post it answers when that isn't the question itself.
typedef ThreadReply = ({
  AmathubaDiscussionPost post,
  AmathubaDiscussionPost? answers,
});

/// The replies to a question, oldest first. Each comes with everything that was
/// said about it: a strand, read from its first post down.
List<List<ThreadReply>> replyStrands(
  Iterable<AmathubaDiscussionPost> posts, {
  required String rootId,
}) {
  final replies = posts.where((post) => post.id != rootId).toList();
  final ids = {for (final post in replies) post.id};
  final byParent = <String, List<AmathubaDiscussionPost>>{};
  final first = <AmathubaDiscussionPost>[];
  for (final post in replies) {
    final parent = post.parentId;
    if (parent == null || parent == rootId || !ids.contains(parent)) {
      first.add(post);
    } else {
      byParent.putIfAbsent(parent, () => []).add(post);
    }
  }

  final placed = <String>{};
  Iterable<ThreadReply> below(AmathubaDiscussionPost post) sync* {
    for (final child in byParent[post.id] ?? <AmathubaDiscussionPost>[]) {
      if (!placed.add(child.id)) continue;
      yield (post: child, answers: post);
      yield* below(child);
    }
  }

  return [
    // Posts that only answer each other would otherwise never be reached.
    for (final post in [...first, ...replies])
      if (placed.add(post.id)) [(post: post, answers: null), ...below(post)],
  ];
}

final _replyPrefix = RegExp(r'^(\s*re\s*:\s*)+', caseSensitive: false);

String bareSubject(String subject) =>
    subject.replaceFirst(_replyPrefix, '').trim();

/// "Re: Question", never "Re: Re: Question".
String replySubject(String subject) => 'Re: ${bareSubject(subject)}';

/// What to call someone in a sentence: "Lindiwe" for "Dr Lindiwe Fictional"
/// and for "Fictional, Lindiwe (Dr)", but "Dr Fictional" when that is all.
String shortName(String author) {
  var plain = author.replaceAll(RegExp(r'\(.*?\)'), ' ').trim();
  if (','.allMatches(plain).length == 1) {
    plain = plain.split(',').reversed.join(' ').trim();
  }
  final words = plain.split(RegExp(r'\s+'));
  final names = words
      .where(
        (word) => !RegExp(
          r'^(dr|prof|professor|a/prof|assoc|associate|mr|mrs|ms|miss|mx|rev|adv)\.?$',
          caseSensitive: false,
        ).hasMatch(word),
      )
      .toList();
  return names.length < 2 ? plain : names.first;
}

/// "12 min ago", "3 hr ago", "Yesterday, 14:05", "12 Nov, 09:30".
/// [now] is campus time.
String postAge(DateTime? date, DateTime now) {
  if (date == null) return 'No date';

  final since = now.difference(uctTime(date));
  if (since.isNegative || since.inHours >= 12) return plainDeadline(date, now);
  if (since.inMinutes < 1) return 'Just now';
  return since.inMinutes < 60
      ? '${since.inMinutes} min ago'
      : '${since.inHours} hr ago';
}

/// The same for the edge of a row: "3 hr", "Yesterday", "12 Nov".
String shortAge(DateTime date, DateTime now) {
  final since = now.difference(uctTime(date));
  if (since.isNegative || since.inHours >= 12) {
    return plainDeadline(date, now).split(',').first;
  }
  return since.inMinutes < 1
      ? 'Now'
      : since.inMinutes < 60
      ? '${since.inMinutes} min'
      : '${since.inHours} hr';
}

/// Whether a thread was answered, without a number: only the thread itself
/// knows all of its replies. Null when Amathuba doesn't say.
String? answeredWord(AmathubaDiscussionPost post) => switch (post.answered) {
  null => null,
  true => 'Answered',
  false => 'No answer yet',
};

/// "4 threads this week". With [open] there may be more than Ridge has read.
String threadsThisWeek(int count, {bool open = false}) => switch (count) {
  0 => 'No threads this week',
  1 => '1 thread this week',
  _ => '$count${open ? '+' : ''} threads this week',
};

/// New to the student, see `TopicsSeen`.
String newThreads(int count) =>
    count == 1 ? '1 new thread' : '$count new threads';

/// What the first page of a topic says about how alive it is. Amathuba lists
/// threads newest first, so this covers new threads but not new replies.
class TopicActivity {
  TopicActivity(DiscussionPostPage page)
    : _dated = page.items
          .where((post) => !post.deleted && post.date != null)
          .toList(),
      empty = page.items.isEmpty,
      more = page.hasMore;

  final List<AmathubaDiscussionPost> _dated;
  final bool empty;

  /// Whether there are older threads than these.
  final bool more;

  /// Those that [test] picks.
  int count(bool Function(AmathubaDiscussionPost thread) test) =>
      _dated.where(test).length;

  AmathubaDiscussionPost? get newest => _dated.fold(
    null,
    (a, b) => a == null || b.date!.isAfter(a.date!) ? b : a,
  );

  /// Threads started in the last seven days. This is not an unread count:
  /// Amathuba does not say what has been read.
  int thisWeek(DateTime now) => count((post) => isThisWeek(post, now));
}

bool isThisWeek(AmathubaDiscussionPost post, DateTime now) =>
    post.date != null &&
    now.difference(uctTime(post.date!)) < const Duration(days: 7);

/// Why nothing can be posted here, or null while posting is open.
String? postingClosed(
  AmathubaDiscussion forum,
  AmathubaDiscussion topic,
  DateTime clock,
  DateTime now,
) {
  if (topic.group) {
    return 'Open Amathuba to post in this group discussion.';
  }
  if (topic.canPost(clock) && forum.canPost(clock)) return null;
  if (topic.locked || forum.locked) {
    return 'Posting is locked here.';
  }

  final opens = [topic.start, topic.postStart, forum.start, forum.postStart]
      .nonNulls
      .where((date) => date.isAfter(clock))
      .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
  return opens == null
      ? 'Posting is closed here.'
      : 'Posting opens ${inSentence(plainDeadline(opens, now))}.';
}
