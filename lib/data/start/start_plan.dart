import 'package:flutter/foundation.dart';

import '../campus_info/academic_dates.dart';
import '../campus_info/campus_sources.dart';
import '../live/live.dart';
import '../practical/guide_article.dart';
import '../practical/parking.dart';
import '../practical/practical_sources.dart';
import 'registration_page.dart';
import 'start_dates.dart';
import 'start_pages.dart';
import 'start_sources.dart';
import 'start_task.dart';
import 'start_who.dart';

/// What UCT's pages say right now, as far as the list of [who] needs it. Null
/// for each page that hasn't been read.
@immutable
class StartFacts {
  const StartFacts({
    this.dates,
    this.faculty,
    this.programmes,
    this.preRegistering,
    this.it,
    this.calendar,
    this.card,
    this.parking,
    this.fees,
    this.missing = const {},
  });

  factory StartFacts.of(LiveData live, StartWho who) => StartFacts(
    dates: live.feed(registrationDates).value.valueOrNull,
    faculty: live.feed(registrationOf(who.faculty)).value.valueOrNull,
    programmes: live.feed(orientationProgrammes).value.valueOrNull,
    preRegistering: live.feed(preRegistration).value.valueOrNull,
    it: live.feed(itChecklist).value.valueOrNull,
    calendar: live.academicYear,
    card: live.feed(studentCardGuide).value.valueOrNull,
    parking: live.feed(parkingSource).value.valueOrNull,
    fees: live.feed(paymentDeadlinesGuide).value.valueOrNull,
    missing: {
      for (final feed in feedsFor(live, who))
        if (feed.value is LiveMissing) feed.source.id,
    },
  );

  final RegistrationDates? dates;
  final RegistrationPage? faculty;
  final List<OrientationProgramme>? programmes;
  final PreRegistration? preRegistering;
  final ItChecklist? it;
  final AcademicYear? calendar;
  final GuideArticle? card;
  final ParkingGuide? parking;
  final GuideArticle? fees;

  /// The sources that were asked and gave nothing.
  final Set<String> missing;

  /// The pages that the list of [who] is made from.
  static List<LiveFeed> feedsFor(LiveData live, StartWho who) => [
    live.feed<RegistrationDates>(registrationDates),
    live.feed<RegistrationPage>(registrationOf(who.faculty)),
    live.terms,
    live.academicDays,
    live.feed<GuideArticle>(studentCardGuide),
    live.feed<ParkingGuide>(parkingSource),
    live.feed<GuideArticle>(paymentDeadlinesGuide),
    if (who.isNew) ...[
      live.feed<List<OrientationProgramme>>(orientationProgrammes),
      live.feed<ItChecklist>(itChecklist),
    ],
    if (who.international) live.feed<PreRegistration>(preRegistration),
  ];
}

/// When something is to be done.
@immutable
sealed class StartWhen {
  const StartWhen();
}

/// On days that UCT gives.
class StartOn extends StartWhen {
  const StartOn(this.span, {this.by, this.depends = false, this.all = false});

  final StartSpan span;

  /// The last day, when the page names one apart from [span].
  final DateTime? by;

  /// Whether not everybody has the same days.
  final bool depends;

  /// Whether these are the days for all faculties, because the student's own
  /// hasn't given any yet.
  final bool all;

  /// The last day on which it can be done. Null when nobody says.
  DateTime? get last => by ?? (span.from ? null : span.last);
}

/// At any time from now on.
class StartAnyTime extends StartWhen {
  const StartAnyTime();
}

/// Only there, so not before the first day.
class StartOnCampus extends StartWhen {
  const StartOnCampus();
}

/// Once [task] is done.
class StartAfter extends StartWhen {
  const StartAfter(this.task);

  final StartTask task;
}

/// UCT's page still has another year, or no day at all.
class StartNotYet extends StartWhen {
  const StartNotYet();
}

/// The page is being read, or [failed] to.
class StartUnread extends StartWhen {
  const StartUnread({this.failed = false});

  final bool failed;
}

enum StartState { open, done, skipped, over }

@immutable
class StartStep {
  const StartStep(this.task, this.when, this.state);

  final StartTask task;
  final StartWhen when;
  final StartState state;

  bool get isDone => state == StartState.done;

  @override
  String toString() => '${task.name} ${state.name}';
}

/// The list of one student: what there is to do for [year], in the order of its
/// dates.
@immutable
class StartPlan {
  const StartPlan._({
    required this.year,
    required this.who,
    required this.steps,
    required this.registration,
    required this.classes,
  });

  factory StartPlan({
    required int year,
    required StartWho who,
    required DateTime now,
    StartFacts facts = const StartFacts(),
    Set<StartTask> done = const {},
    Set<StartTask> skipped = const {},
  }) {
    final today = DateTime.utc(now.year, now.month, now.day);
    final registration = facts.faculty?.forPart(who.part, year);
    final classes = firstLecture(year, facts);
    final build = _Build(year, who, facts, registration, classes);

    final whens = <StartTask, StartWhen>{
      for (final task in StartTask.values)
        if (task.isFor(who, orientation: build.hasOrientation))
          task: build.when(task),
    };
    final order = _inOrder(whens);
    return StartPlan._(
      year: year,
      who: who,
      registration: registration,
      classes: classes,
      steps: [
        for (final task in order)
          StartStep(
            task,
            whens[task]!,
            done.contains(task)
                ? StartState.done
                : skipped.contains(task)
                ? StartState.skipped
                : task.isEvent && _isOver(whens[task]!, today)
                ? StartState.over
                : StartState.open,
          ),
      ],
    );
  }

  final int year;
  final StartWho who;
  final List<StartStep> steps;

  /// What the student's own faculty says for their part and this year. Null
  /// while the page hasn't been read, and without rows when it has no days.
  final RegistrationPage? registration;

  /// The first day of lectures.
  final DateTime? classes;

  Iterable<StartStep> get open =>
      steps.where((step) => step.state == StartState.open);

  /// What comes next. Null when all of it is done.
  ///
  /// What waits for a day that nobody knows yet stands back behind what can be
  /// done, and while orientation goes on, registering is more urgent on its day.
  StartStep? next(DateTime now) {
    final today = DateTime.utc(now.year, now.month, now.day);
    bool hasCome(StartStep step) => switch (step.when) {
      StartOn(:final span) => !span.first.isAfter(today),
      _ => false,
    };
    final ready = open.where(
      (step) => step.when is StartOn || step.when is StartAnyTime,
    );
    final first = ready.firstOrNull;
    if (first != null && first.task.isEvent && hasCome(first)) {
      return ready.skip(1).where(hasCome).firstOrNull ?? first;
    }
    return first ?? open.firstOrNull;
  }

  /// How many there are to do, without those that are not for this student.
  int get count =>
      steps.where((step) => step.state != StartState.skipped).length;
  int get doneCount => steps.where((step) => step.isDone).length;
  bool get isComplete => open.isEmpty;

  StartStep? step(StartTask task) =>
      steps.where((step) => step.task == task).firstOrNull;

  /// An event has no more to it once its last day is over.
  static bool _isOver(StartWhen when, DateTime today) =>
      when is StartOn && (when.last?.isBefore(today) ?? false);

  /// By date. What has none stands where it depends on the others: a card comes
  /// after registering, and what can be done at any time comes before the first
  /// thing with a date.
  static List<StartTask> _inOrder(Map<StartTask, StartWhen> whens) {
    final dated =
        [
          for (final MapEntry(:key, :value) in whens.entries)
            if (value is StartOn) (key, value.span.first),
        ]..sort((a, b) {
          final by = a.$2.compareTo(b.$2);
          return by != 0 ? by : a.$1.index.compareTo(b.$1.index);
        });
    final order = [for (final (task, _) in dated) task];
    for (final task in whens.keys) {
      if (order.contains(task)) continue;
      // Behind the last of those that come before it, and an account or the
      // fees in front of everything that waits for a day.
      final first = task.index < StartTask.orientation.index;
      final before = first
          ? order.lastIndexWhere(
              (other) => other.index < task.index && whens[other] is! StartOn,
            )
          : order.lastIndexWhere((other) => other.index < task.index);
      order.insert(before + 1, task);
    }
    return order;
  }

  @override
  String toString() => '$steps';
}

/// The first day of lectures in [year]: from the academic calendar, or else
/// from UCT's page about registration.
DateTime? firstLecture(int year, StartFacts facts) {
  final quarter = facts.calendar?.dates
      .where(
        (date) =>
            date.kind == AcademicKind.quarter &&
            date.first.year == year &&
            date.first.month < 4,
      )
      .firstOrNull;
  if (quarter != null) return quarter.first;
  final dates = facts.dates;
  return dates?.year == year ? dates?.classes?.first : null;
}

/// Whether the start of the year is near enough to have a place in Ridge: from
/// December until two weeks after lectures have begun.
///
/// Without a [classes] date nobody knows when that is, and the end of February
/// is late enough.
bool isStartSeason(DateTime now, DateTime? classes) {
  if (now.month > 6) return now.month == DateTime.december;
  final today = DateTime.utc(now.year, now.month, now.day);
  final end = classes == null || classes.year != now.year
      ? DateTime.utc(now.year, DateTime.march)
      : classes.add(const Duration(days: 14));
  return today.isBefore(end);
}

class _Build {
  _Build(this.year, this.who, this.facts, this.registration, this.classes);

  final int year;
  final StartWho who;
  final StartFacts facts;
  final RegistrationPage? registration;
  final DateTime? classes;

  /// Whether the student's faculty has orientation for postgraduates.
  bool get hasOrientation =>
      (registration?.orientation.isNotEmpty ?? false) ||
      ownProgrammes(facts.programmes, who, year).isNotEmpty;

  StartWhen when(StartTask task) => switch (task) {
    StartTask.account => const StartAnyTime(),
    StartTask.preRegister => _preRegister(),
    StartTask.fees => _fees(),
    StartTask.orientation => _orientation(),
    StartTask.register => _register(),
    StartTask.card => const StartAfter(StartTask.register),
    StartTask.arrive => const StartAnyTime(),
    StartTask.wifi => const StartOnCampus(),
    StartTask.parking => StartAfter(
      who.isNew ? StartTask.card : StartTask.register,
    ),
    StartTask.lectures => switch (classes) {
      final day? => StartOn(StartSpan(day, day)),
      null when facts.calendar == null && facts.dates == null => StartUnread(
        failed: facts.missing.contains(termsSource.id),
      ),
      null => const StartNotYet(),
    },
  };

  StartWhen _preRegister() {
    final page = facts.preRegistering;
    if (page == null) {
      return StartUnread(failed: facts.missing.contains(preRegistration.id));
    }
    final opens = page.opens;
    return page.year == year && opens != null
        ? StartOn(StartSpan(opens, opens, from: true))
        : const StartNotYet();
  }

  /// The day stands in a document that Ridge can't read safely. Whether it is
  /// the one of this year does stand on the page.
  StartWhen _fees() {
    final page = facts.fees;
    if (page == null) {
      return StartUnread(
        failed: facts.missing.contains(paymentDeadlinesGuide.id),
      );
    }
    return feesDocument(page, year) == null
        ? const StartNotYet()
        : const StartAnyTime();
  }

  StartWhen _orientation() {
    final own = allOf([
      for (final row in registration?.orientation ?? const <RegistrationRow>[])
        for (final day in row.dates)
          if (day.sure) day,
    ]);
    if (own != null) return StartOn(own);

    final dates = facts.dates;
    if (dates != null && dates.year == year && dates.orientation != null) {
      return StartOn(dates.orientation!);
    }
    final planned = facts.calendar?.dates
        .where(
          (date) =>
              date.kind == AcademicKind.registration &&
              date.first.year == year &&
              date.first.month < 4,
        )
        .firstOrNull;
    if (planned != null) {
      return StartOn(StartSpan(planned.first, planned.last));
    }
    return dates == null && facts.calendar == null
        ? StartUnread(failed: facts.missing.contains(registrationDates.id))
        : const StartNotYet();
  }

  StartWhen _register() {
    final page = registration;
    final span = page?.span;
    if (page != null && span != null) {
      final by = page.deadline;
      final opens = page.opens && span.isOneDay && !span.from;
      return StartOn(
        opens ? StartSpan(span.first, span.last, from: true) : span,
        by: by == null || !by.isAfter(span.last) && !span.isOneDay ? null : by,
        depends: page.depends,
      );
    }
    final dates = facts.dates;
    if (dates != null && dates.year == year && dates.online != null) {
      return StartOn(dates.online!, depends: true, all: true);
    }
    return page == null && dates == null
        ? StartUnread(
            failed: facts.missing.contains(registrationOf(who.faculty).id),
          )
        : const StartNotYet();
  }
}

/// The orientation programmes for [who] in [year], from UCT's list for all
/// faculties.
List<OrientationProgramme> ownProgrammes(
  List<OrientationProgramme>? all,
  StartWho who,
  int year,
) => [
  for (final programme in all ?? const <OrientationProgramme>[])
    if (programme.year == year &&
        programme.isPostgraduate == who.postgraduate &&
        programme.faculty
            .replaceFirst('Faculty of ', '')
            .replaceFirst(RegExp('^the ', caseSensitive: false), '')
            .toLowerCase()
            .startsWith(who.faculty.name.split(' ').first.toLowerCase()))
      programme,
];

/// UCT's document with the fees of [year] and the days on which they are due.
/// International students have one of their own, where there is one.
GuideLink? feesDocument(
  GuideArticle page,
  int year, {
  bool international = false,
}) {
  final documents = [
    for (final link in [...guideLinks(page.sections), ...page.links])
      if (link.label.toLowerCase().contains('fees and payment dates') &&
          yearsIn(link.label).contains(year))
        link,
  ];
  bool isOwn(GuideLink link) =>
      link.label.toLowerCase().contains('international') == international;
  return documents.where(isOwn).firstOrNull ?? documents.firstOrNull;
}
