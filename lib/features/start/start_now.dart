import 'package:flutter/foundation.dart';

import '../../app/campus_store.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/live/live.dart';
import '../../data/start/registration_page.dart';
import '../../data/start/start_list.dart';
import '../../data/start/start_pages.dart';
import '../../data/start/start_plan.dart';
import '../../data/start/start_sources.dart';

/// How the start of the year stands at this minute, from the student's list and
/// what Ridge has read so far.
@immutable
class StartNow {
  const StartNow({
    required this.year,
    required this.plan,
    required this.classes,
    required this.inSeason,
    required this.isAway,
  });

  factory StartNow.of(CampusStore store, DateTime now) {
    final year = startYear(now), live = store.live, list = store.startList;
    final who = list.who(year);
    final facts = who == null
        ? StartFacts(
            calendar: live.academicYear,
            dates: live
                .feed<RegistrationDates>(registrationDates)
                .value
                .valueOrNull,
          )
        : StartFacts.of(live, who);
    final classes = firstLecture(year, facts);
    return StartNow(
      year: year,
      plan: who == null
          ? null
          : StartPlan(
              year: year,
              who: who,
              now: now,
              facts: facts,
              done: list.done(year),
              skipped: list.skipped(year),
            ),
      classes: classes,
      inSeason: isStartSeason(now, classes),
      isAway: list.isAway(year),
    );
  }

  final int year;

  /// Null before the student has said who they are.
  final StartPlan? plan;
  final DateTime? classes;

  /// From December until a little after lectures start.
  final bool inSeason;

  /// Whether the student took it off Home.
  final bool isAway;

  /// Whether Home has it: until everything is done, or lectures have been
  /// running for a while. The Hub and search have it all season.
  bool get onHome => inSeason && !isAway && !(plan?.isComplete ?? false);

  /// The few pages that say when the next thing is. The page of the list asks
  /// for the others.
  static List<LiveFeed> feedsOf(CampusStore store, DateTime now) {
    final who = store.startList.who(startYear(now));
    return [
      store.live.feed<RegistrationDates>(registrationDates),
      if (who != null)
        store.live.feed<RegistrationPage>(registrationOf(who.faculty)),
    ];
  }
}
