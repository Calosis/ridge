import '../../../core/campus_clock.dart' show campusDays;
import '../../../data/amathuba/amathuba_learning.dart';
import '../../../data/amathuba/assignment_deadline.dart' show shortDay;
import '../../../data/portal/student_models.dart' show uctTime;

/// What a piece of news is.
enum NewsKind {
  /// A lecturer or a department wrote something.
  letter('Announcement'),

  /// Something of the student's was marked.
  mark('Mark'),

  /// Anything else that happened in a course, such as new slides.
  page('Course news');

  const NewsKind(this.word);

  final String word;

  static NewsKind of(AmathubaUpdate update) => update.gradeId != null
      ? mark
      : update.announcementId != null
      ? letter
      : page;
}

final _created = RegExp(r'\s+created$');

/// Before these, "created" belongs to a sentence: "Your group has been
/// created".
final _sentence = RegExp(
  r"\b(am|is|are|was|were|be|been|being|has|have|had|get|gets|got|not|never|"
  r"just|newly|now|already|recently|automatically|manually|yet|I|we|you|they|"
  r"he|she|it|who|and|or|to|as|when|once|if|until|after|before)$",
  caseSensitive: false,
);
final _word = RegExp(r'\p{L}{2,}', unicode: true);

/// The title of [update] as it was written, in one line. Amathuba puts
/// "created" behind the titles of announcements and pages, which nobody has to
/// read.
String newsTitle(AmathubaUpdate update) {
  final whole = update.message.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (update.gradeId != null) return whole;

  final bare = whole.replaceFirst(_created, '');
  return _word.hasMatch(bare) && !_sentence.hasMatch(bare) ? bare : whole;
}

/// What the work in [grade] was given, or nothing while the lecturer still
/// hides it.
String givenMark(AmathubaGrade? grade) => switch (grade?.value.trim()) {
  null || 'Not released' => '',
  final value => value,
};

/// Whether [value] is a number that Amathuba has no unit and no total for. A
/// lecturer typed it in, and Ridge doesn't guess that it is a percentage.
bool isBareNumber(String value) => _bare.hasMatch(value.trim());
final _bare = RegExp(r'^\d+(?:[.,]\d+)?$');

/// What stands under such a number where it is large.
const bareNumberNote = 'Amathuba doesn’t say what this mark is out of.';

final _greeting = RegExp(
  r'^(?:hi|hello|hey|hallo|dear|good (?:day|morning|afternoon|evening))\b'
  r'[^,.!?:]{0,40}[,.!:]\s*',
  caseSensitive: false,
);
final _end = RegExp('[.!?…]+["”’)]*(?=\\s|\$)');

/// A stop after these, after a single letter, or after the number of a point
/// ends nothing.
final _short = RegExp(
  r'(?:^|[\s(])(?:e\.g|i\.e|etc|vs|cf|no|nr|dr|prof|mr|mrs|ms|st|approx|fig|eq|'
  r'pp?|q\d*|[A-Za-z])$|(?:^|[.!?:;]\s)\d+$',
  caseSensitive: false,
);

/// What [text] says first, without its "Hi Sam,". Null when it says nothing.
String? firstSentence(String text) {
  final said = text
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceFirst(_greeting, '');
  if (!_word.hasMatch(said)) return null;

  for (final end in _end.allMatches(said)) {
    if (said[end.start] == '.' &&
        _short.hasMatch(said.substring(0, end.start))) {
      continue;
    }
    final sentence = said.substring(0, end.end);
    if (_word.hasMatch(sentence)) return sentence;
  }
  return said;
}

/// "Today", "Yesterday", "Wednesday" within the last week, "22 Dec" before
/// that. [now] is campus time.
String newsDay(DateTime date, DateTime now) {
  final day = uctTime(date);
  final ago = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
  return switch (ago) {
    0 => 'Today',
    1 => 'Yesterday',
    > 1 && < 7 => campusDays[day.weekday - 1],
    _ => shortDay(date, now),
  };
}

/// What stands in "What's new": one thing that leads, and a few after it.
class NewsPlan {
  const NewsPlan({
    required this.lead,
    required this.leadIsNew,
    required this.alsoNew,
    required this.earlier,
    required this.moreNew,
  });

  /// [updates] come newest first.
  factory NewsPlan.of(
    List<AmathubaUpdate> updates,
    bool Function(AmathubaUpdate update) isNew, {
    int most = 4,
  }) {
    final fresh = updates.where(isNew).toList();
    final from = fresh.isEmpty ? updates : fresh;
    // What somebody wrote or marked comes before a new file.
    final lead =
        from
            .where((update) => NewsKind.of(update) != NewsKind.page)
            .firstOrNull ??
        from.firstOrNull;
    final also = fresh.where((update) => update != lead).toList();
    final shown = also.take(most - 1).toList();
    return NewsPlan(
      lead: lead,
      leadIsNew: fresh.isNotEmpty,
      alsoNew: shown,
      earlier: also.length > shown.length
          ? const []
          : updates
                .where((update) => update != lead && !fresh.contains(update))
                .take(most - 1 - shown.length)
                .toList(),
      moreNew: also.length - shown.length,
    );
  }

  /// Null when there is no news at all.
  final AmathubaUpdate? lead;

  /// Otherwise nothing came since the student last looked.
  final bool leadIsNew;
  final List<AmathubaUpdate> alsoNew;
  final List<AmathubaUpdate> earlier;

  /// New ones that have no room here.
  final int moreNew;

  /// Whether all of it is from one course, so that naming it once is enough.
  bool get oneCourse =>
      shown.length > 1 &&
      shown.map((update) => update.course.trim()).toSet().length == 1;

  /// All that stands there, in its order.
  List<AmathubaUpdate> get shown => [?lead, ...alsoNew, ...earlier];
}
