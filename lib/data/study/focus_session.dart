/// Which stretch of a session is on.
typedef FocusPart = ({
  int round,
  bool resting,

  /// From the start of the session, without pauses.
  Duration start,
  Duration end,
});

/// Study time that is running or paused.
///
/// Everything follows from when it started and how long it was paused, so it
/// stays right in the background, after the app was closed, across midnight
/// and after a restart. Nothing counts seconds.
class FocusSession {
  const FocusSession({
    required this.focus,
    required this.startedAt,
    this.course = '',
    this.title = '',
    this.rest = Duration.zero,
    this.rounds = 1,
    this.pausedFor = Duration.zero,
    this.pausedAt,
  });

  static FocusSession? fromJson(Object? json) {
    if (json is! Map) return null;
    int? whole(String key) => (json[key] as num?)?.toInt();
    final started = whole('started'), focus = whole('focus');
    final rounds = whole('rounds') ?? 1;
    if (started == null || focus == null || focus <= 0 || rounds < 1) {
      return null;
    }
    final paused = whole('pausedAt');
    return FocusSession(
      course: json['course'] as String? ?? '',
      title: json['title'] as String? ?? '',
      focus: Duration(seconds: focus),
      rest: Duration(seconds: whole('rest') ?? 0),
      rounds: rounds,
      startedAt: DateTime.fromMillisecondsSinceEpoch(started, isUtc: true),
      pausedFor: Duration(milliseconds: whole('paused') ?? 0),
      pausedAt: paused == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(paused, isUtc: true),
    );
  }

  /// The course code, or empty for study time without a course.
  final String course;
  final String title;

  /// One stretch of study, the break after it, and how many stretches.
  final Duration focus;
  final Duration rest;
  final int rounds;

  /// Instants in UTC.
  final DateTime startedAt;
  final Duration pausedFor;
  final DateTime? pausedAt;

  bool get paused => pausedAt != null;

  /// All stretches with the breaks between them. No break follows the last.
  Duration get length => focus * rounds + rest * (rounds - 1);

  /// How far in, without pauses. Stays within the session if the device's
  /// clock is changed.
  Duration elapsed(DateTime now) {
    final passed = (pausedAt ?? now).difference(startedAt) - pausedFor;
    if (passed.isNegative) return Duration.zero;
    return passed > length ? length : passed;
  }

  bool over(DateTime now) => !paused && elapsed(now) >= length;

  /// When the last stretch ends, if it is not paused any more.
  DateTime get finishesAt => startedAt.add(pausedFor + length);

  List<FocusPart> get parts {
    final parts = <FocusPart>[];
    var at = Duration.zero;
    for (var round = 0; round < rounds; round++) {
      parts.add((round: round, resting: false, start: at, end: at + focus));
      at += focus;
      if (round < rounds - 1 && rest > Duration.zero) {
        parts.add((round: round, resting: true, start: at, end: at + rest));
        at += rest;
      }
    }
    return parts;
  }

  FocusPart part(DateTime now) {
    final passed = elapsed(now);
    final all = parts;
    return all.firstWhere((part) => passed < part.end, orElse: () => all.last);
  }

  bool restingAt(DateTime now) => part(now).resting;

  /// What is left of the current part.
  Duration left(DateTime now) {
    final left = part(now).end - elapsed(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// Through the current part, from 0 to 1.
  double progress(DateTime now) {
    final current = part(now);
    final span = current.end - current.start;
    return ((elapsed(now) - current.start).inMilliseconds / span.inMilliseconds)
        .clamp(0, 1)
        .toDouble();
  }

  /// When [part] ends. Null while paused, because nobody knows.
  DateTime? endOf(FocusPart part) =>
      paused ? null : startedAt.add(pausedFor + part.end);

  bool get resting => restingAt(DateTime.now().toUtc());

  /// The study time so far, without breaks and pauses.
  Duration studied(DateTime now) {
    final passed = elapsed(now);
    var sum = Duration.zero;
    for (final part in parts) {
      if (part.resting || passed <= part.start) continue;
      sum += (passed < part.end ? passed : part.end) - part.start;
    }
    return sum;
  }

  FocusSession pause(DateTime now) =>
      paused ? this : _copy(pausedFor: pausedFor, pausedAt: now);

  FocusSession resume(DateTime now) {
    final since = pausedAt;
    if (since == null) return this;
    final gap = now.difference(since);
    return _copy(pausedFor: pausedFor + (gap.isNegative ? Duration.zero : gap));
  }

  /// Jumps over what is left of a break.
  FocusSession skipRest(DateTime now) => restingAt(now)
      ? _copy(pausedFor: pausedFor - left(now), pausedAt: pausedAt)
      : this;

  FocusSession _copy({required Duration pausedFor, DateTime? pausedAt}) =>
      FocusSession(
        course: course,
        title: title,
        focus: focus,
        rest: rest,
        rounds: rounds,
        startedAt: startedAt,
        pausedFor: pausedFor,
        pausedAt: pausedAt,
      );

  Map<String, dynamic> toJson() => {
    'course': course,
    'title': title,
    'focus': focus.inSeconds,
    'rest': rest.inSeconds,
    'rounds': rounds,
    'started': startedAt.millisecondsSinceEpoch,
    'paused': pausedFor.inMilliseconds,
    'pausedAt': ?pausedAt?.millisecondsSinceEpoch,
  };
}
