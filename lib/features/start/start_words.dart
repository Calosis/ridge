import '../../data/campus_info/campus_words.dart';
import '../../data/start/start_advice.dart';
import '../../data/start/start_plan.dart';
import '../../data/start/start_task.dart';

/// What there is to do, as a line of the list.
String startTitle(StartTask task) => switch (task) {
  StartTask.account => 'Set up your UCT account',
  StartTask.preRegister => 'Pre-register',
  StartTask.fees => 'Plan your first payment',
  StartTask.arrive => 'Find your way to campus',
  StartTask.orientation => 'Go to orientation',
  StartTask.register => 'Register',
  StartTask.card => 'Get your student card',
  StartTask.wifi => 'Get on the Wi-Fi',
  StartTask.parking => 'Get a parking disc',
  StartTask.lectures => 'Go to your first lecture',
};

/// When it is to be done: "Thursday 4 February", "Now, until 5 February".
String startWhenWords(StartStep step, DateTime now, int year) {
  switch (step.when) {
    // Only the document has it, and Ridge doesn't read that.
    case StartAnyTime() when step.task == StartTask.fees:
      return 'UCT’s document has the last day';
    case StartAnyTime() when step.task == StartTask.arrive:
      return 'Before your first day';
    case StartAnyTime():
      return 'Any time from now';
    case StartOnCampus():
      return 'When you’re on campus';
    case StartAfter(task: StartTask.card):
      return 'Once you have your card';
    case StartAfter():
      return 'Once you’re registered';
    case StartNotYet():
      return step.task == StartTask.fees
          ? 'Not out for $year yet'
          : 'No dates for $year yet';
    case StartUnread(:final failed):
      return failed ? 'Couldn’t look up the dates' : 'Looking up the dates';
    case final StartOn on:
      return _on(on, now);
  }
}

String _on(StartOn when, DateTime now) {
  final first = when.span.first, last = when.last;
  final begins = daysFrom(now, first);
  final ends = last == null ? null : daysFrom(now, last);

  // Which of these days is the student's own, Ridge can't know.
  if (when.depends &&
      !when.span.isOneDay &&
      daysFrom(now, when.span.last) >= 0) {
    return rangeWords(first, when.span.last, now);
  }

  if (when.span.isOneDay && !when.span.from) {
    return switch (begins) {
      0 => 'Today',
      1 => 'Tomorrow, ${dayName(first, now)}',
      > 1 => dayName(first, now),
      // The day is over, and a later one is the last.
      _ when ends != null && ends >= 0 => _until(last!, ends, now),
      _ => 'It was ${dayName(first, now)}',
    };
  }
  if (ends != null && ends < 0) return 'It was until ${dateName(last!, now)}';
  if (begins > 0) {
    return last == null
        ? 'From ${dayName(first, now)}'
        : rangeWords(first, last, now);
  }
  return last == null
      ? 'Open since ${dateName(first, now)}'
      : _until(last, ends!, now);
}

String _until(DateTime last, int left, DateTime now) => switch (left) {
  0 => 'Today is the last day',
  1 => 'Now, until tomorrow',
  _ => 'Now, until ${dateName(last, now)}',
};

/// The same after "Next: register", in as few words as a line on Home has.
String startSoonWords(StartStep step, DateTime now, int year) =>
    switch (step.when) {
      StartOn(:final span) when daysFrom(now, span.first) > 1 =>
        span.isOneDay && !span.from
            ? dayName(span.first, now)
            : 'From ${dayName(span.first, now)}',
      _ => startWhenWords(step, now, year),
    };

/// One or two short sentences under it. Rules are UCT's own words, see
/// [StartAdvice].
String startSummary(StartStep step, StartPlan plan, StartAdvice advice) {
  final who = plan.who, faculty = who.faculty.short ?? who.faculty.name;
  switch (step.task) {
    case StartTask.account:
      final many = advice.items.length;
      return many < 2
          ? 'UCT has a list for new students.'
          : 'UCT’s list has $many things that you can do at home.';
    case StartTask.preRegister:
      return 'International students do this every year. UCT’s page says what to send in.';
    case StartTask.fees:
      return switch (step.when) {
        StartNotYet() => 'UCT hasn’t put up the fees for ${plan.year} yet.',
        StartAnyTime() => 'It has the fees and all the days on which to pay.',
        _ => '',
      };
    case StartTask.arrive:
      return _short(advice.says.firstOrNull) ??
          'See which Jammie stops near you.';
    case StartTask.orientation:
      return advice.links.isEmpty
          ? '$faculty hasn’t put up its programme for ${plan.year} yet.'
          : 'The programme of your faculty says what is on when.';
    case StartTask.register:
      return switch (step.when) {
        StartOn(all: true) =>
          'These are the days for all of UCT. $faculty hasn’t given its own yet.',
        StartOn(depends: true) =>
          'Not everybody has the same days. See which are yours.',
        StartOn() => _short(plan.registration?.rows.firstOrNull?.note) ?? '',
        StartNotYet() =>
          'UCT’s page still has an older year. Ridge keeps looking.',
        _ => '',
      };
    case StartTask.card:
      return _short(advice.says.firstOrNull) ?? '';
    case StartTask.wifi:
      return 'Ridge has the steps for your phone and your laptop.';
    case StartTask.parking:
      return 'Only if you come by car or motorcycle.';
    case StartTask.lectures:
      return 'Your timetable says where, once you’re registered.';
  }
}

/// UCT's sentence, if it fits on a card.
String? _short(String? sentence) =>
    sentence == null || sentence.isEmpty || sentence.length > 150
    ? null
    : sentence;

/// "3 of 8 done".
String startProgress(StartPlan plan) =>
    '${plan.doneCount} of ${plan.count} done';

/// What the header says over the campus.
({String count, String unit, String words, String detail}) startHeadline(
  DateTime? classes,
  int year,
  DateTime now,
) {
  if (classes == null) {
    return (
      count: '',
      unit: '',
      words: 'The start of $year',
      detail: 'From here to the first lecture',
    );
  }
  final days = daysFrom(now, classes);
  return switch (days) {
    > 0 => (
      count: '$days',
      unit: days == 1 ? 'day' : 'days',
      words: 'until lectures start',
      detail: dayName(classes, now),
    ),
    0 => (
      count: '',
      unit: '',
      words: 'Lectures start today',
      detail: dayName(classes, now),
    ),
    _ => (
      count: '',
      unit: '',
      words: 'Lectures have started',
      detail: 'Since ${dayName(classes, now)}',
    ),
  };
}
