import '../../../api/amathuba/course_tools_api.dart';
import '../../../data/amathuba/assignment_deadline.dart';
import '../../../data/portal/student_models.dart';

/// One reply in reading order, with what is needed to draw the lines that tie
/// it to the post it answers.
class ThreadReply {
  const ThreadReply(
    this.post, {
    required this.depth,
    required this.through,
    this.answering,
  });

  final AmathubaDiscussionPost post;
  final int depth;

  /// Depths whose line runs past this reply to a later one.
  final Set<int> through;

  /// Who this answers, when it sits too deep to show that by position.
  final String? answering;
}

class _Node {
  _Node(this.post, {this.kids = const [], this.answering});

  final AmathubaDiscussionPost post;
  final List<_Node> kids;
  final String? answering;
}

/// Puts replies under the post they answer, oldest first at every level.
/// Anything deeper than [maxDepth] stays at that depth and names its parent.
List<ThreadReply> arrangeReplies(
  Iterable<AmathubaDiscussionPost> posts, {
  required String rootId,
  int maxDepth = 2,
}) {
  final replies = posts.where((post) => post.id != rootId).toList();
  final ids = {for (final post in replies) post.id};
  final byParent = <String, List<AmathubaDiscussionPost>>{};
  final top = <AmathubaDiscussionPost>[];
  for (final post in replies) {
    final parent = post.parentId;
    if (parent == null || parent == rootId || !ids.contains(parent)) {
      top.add(post);
    } else {
      byParent.putIfAbsent(parent, () => []).add(post);
    }
  }

  final placed = <String>{};
  Iterable<_Node> flatten(AmathubaDiscussionPost post) sync* {
    for (final child in byParent[post.id] ?? <AmathubaDiscussionPost>[]) {
      if (!placed.add(child.id)) continue;
      yield _Node(child, answering: post.author);
      yield* flatten(child);
    }
  }

  List<_Node> level(List<AmathubaDiscussionPost> posts, int depth) => [
    for (final post in posts)
      if (placed.add(post.id)) ...[
        if (depth < maxDepth)
          _Node(post, kids: level(byParent[post.id] ?? const [], depth + 1))
        else ...[
          _Node(post),
          ...flatten(post),
        ],
      ],
  ];

  final tree = [
    ...level(top, 0),
    // Posts that only answer each other would otherwise never be reached.
    for (final post in replies)
      if (placed.add(post.id)) _Node(post),
  ];

  final rows = <ThreadReply>[];
  void write(List<_Node> nodes, int depth, Set<int> through) {
    for (final (index, node) in nodes.indexed) {
      final lines = {
        ...through,
        if (depth > 0 && index < nodes.length - 1) depth - 1,
      };
      rows.add(
        ThreadReply(
          node.post,
          depth: depth,
          through: lines,
          answering: node.answering,
        ),
      );
      write(node.kids, depth + 1, lines);
    }
  }

  write(tree, 0, const {});
  return rows;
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

  AmathubaDiscussionPost? get newest => _dated.fold(
    null,
    (a, b) => a == null || b.date!.isAfter(a.date!) ? b : a,
  );

  /// Threads started in the last seven days. This is not an unread count:
  /// Amathuba does not say what has been read.
  int thisWeek(DateTime now) => _dated
      .where(
        (post) => now.difference(uctTime(post.date!)) < const Duration(days: 7),
      )
      .length;
}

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
