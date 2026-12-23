/// What sort of event it is, as far as its own words say so.
enum EventSort {
  /// Somebody speaks: a lecture, a seminar, a forum.
  talk,
  course,
  test,
  exam,
  concert,
  fair,
  exhibition,
  sport,

  /// A date of the university: orientation, the first day of lectures.
  term,

  /// The last day for something.
  closing,
}

/// The sort that UCT’s own words give to an event. Null when they say nothing
/// clear, or two different things: a wrong picture is worse than a neutral one.
///
/// The [title] decides, and after it the [category]. A [summary] mentions many
/// things, so it only counts where it says what the event itself is: "This
/// two-hour short course".
EventSort? eventSort(
  String title, {
  String category = '',
  String summary = '',
}) {
  for (final words in [title, category]) {
    final sorts = _sortsIn(words);
    if (sorts.isNotEmpty) return _one(sorts);
  }
  if (_teaches.hasMatch(summary)) return EventSort.course;
  final itself = _itself.firstMatch(summary)?.group(1);
  return itself == null ? null : _one(_sortsIn(itself));
}

/// The sort of something in the student’s own calendar, where a test is a test
/// and "due" means a deadline.
EventSort? ownSort(String title) {
  if (_ownTest.hasMatch(title)) return EventSort.test;
  if (_ownDue.hasMatch(title)) return EventSort.closing;
  return eventSort(title);
}

EventSort? _one(Set<EventSort> sorts) =>
    sorts.contains(EventSort.closing) ? EventSort.closing : sorts.singleOrNull;

Set<EventSort> _sortsIn(String words) {
  // "Last day of lectures" is neither a deadline nor a lecture.
  if (_words[EventSort.term]!.hasMatch(words)) return {EventSort.term};
  return {
    for (final MapEntry(:key, :value) in _words.entries)
      if (value.hasMatch(words)) key,
  };
}

RegExp _any(String words) => RegExp('\\b(?:$words)\\b', caseSensitive: false);

const _talk =
    'talks?|lectures?|seminars?|forum|webinars?|colloquium|symposium|'
    'conference|panel discussion|dialogue|debate|fireside chat';
const _course =
    'courses?|workshops?|master ?class(?:es)?|boot ?camps?|camp|training|'
    'hackathon|skills';
const _concert = '(?<!in )concerts?|recitals?|orchestra|choir';
const _exhibition = 'exhibitions?|exhibit';

final _words = {
  EventSort.term: _any(
    r'(?:first|last) day of (?:lectures|classes|term|the (?:term|semester))|'
    r'(?:lectures|classes) (?:begin|start|end)|'
    r'(?:term|semester) (?:\w+ )?(?:begins|starts|ends)|'
    r'orientation (?:week|programme|day)|(?:first.year|plus) orientation|'
    r'registration (?:opens|begins|starts|week)|'
    r'graduation(?: ceremon(?:y|ies)| week)?|open (?:day|evening)|welcome day',
  ),
  EventSort.closing: _any(
    r'deadlines?|closing date|last day (?:to|for)|'
    r'(?:applications?|registrations?|nominations?|entries|submissions?) '
    r'(?:close|closes|closing|due)|closes',
  ),
  EventSort.exam: _any(r'exams?|examinations?'),
  EventSort.test: _any(r'class tests?'),
  EventSort.talk: _any(_talk),
  EventSort.course: _any(_course),
  EventSort.concert: _any(_concert),
  EventSort.fair: _any(
    r'(?:careers?|jobs?|book|food|clubs?|societies|craft) (?:fair|expo)|'
    r'expo|market day',
  ),
  EventSort.exhibition: _any(_exhibition),
  EventSort.sport: _any(
    r'rugby|soccer|cricket|hockey|netball|athletics|parkrun|fun run|'
    r'marathon|varsity (?:cup|sports|shield)|intervarsity',
  ),
};

/// "This specialist forty-hour advanced mediation course", or the same with
/// "A" or "The" right at the beginning.
final _itself = RegExp(
  r'(?:\bthis|(?:^|[.!?]\s+)(?:an?|the|our))'
  '(?:\\s+[\\w’\'-]+){0,6}?'
  '\\s+($_course|$_talk|concert|recital|$_exhibition)\\b',
  caseSensitive: false,
);

/// "This program is designed to equip people with the skills".
final _teaches = RegExp(
  r'\bthis program(?:me)?\b[^.]{0,40}\b(?:equips?|trains?|teach(?:es)?)\b',
  caseSensitive: false,
);

final _ownTest = _any(r'tests?|quiz(?:zes)?');
final _ownDue = _any(r'due|hand.?in|submit|submission');
