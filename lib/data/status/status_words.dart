import '../../api/transport/reach.dart';
import '../../core/campus_clock.dart' show campusDays;
import '../campus_info/campus_words.dart' show dateName, daysFrom, rangeWords;
import '../portal/student_models.dart' show clockTime, uctTime;
import 'status_alert.dart';
import 'uct_service.dart';
import 'uct_status.dart';

/// How Ridge says what UCT has posted. When something was posted isn't when it
/// went wrong, so these never say "since".

/// "at 13:20", "yesterday at 13:20", "on Friday at 07:13", "on 13 November".
String postedWhen(DateTime posted, DateTime now) =>
    switch (daysFrom(now, posted)) {
      >= 0 => 'at ${clockTime(posted)}',
      -1 => 'yesterday at ${clockTime(posted)}',
      > -7 => 'on ${campusDays[posted.weekday - 1]} at ${clockTime(posted)}',
      _ => 'on ${dateName(posted, now)}',
    };

/// The same where it stands alone: "Today at 13:20", "Friday at 07:13".
String postedDay(DateTime posted, DateTime now) => daysFrom(now, posted) >= 0
    ? 'Today at ${clockTime(posted)}'
    : _sentence([postedWhen(posted, now).replaceFirst('on ', '')]);

/// The one sentence beside something that couldn't be loaded, and on Home:
/// "UCT posted a problem with Amathuba at 13:20". [service] is what [alert]
/// names, if it names anything.
String alertWords(StatusAlert alert, UctService? service, DateTime now) {
  if (alert.kind == AlertKind.problem) {
    final about = service == null ? '' : ' with ${service.words}';
    final posted = alert.posted;
    return 'UCT posted a problem$about'
        '${posted == null ? '' : ' ${postedWhen(posted, now)}'}';
  }
  if (alert.at(now) == AlertState.planned) {
    return 'UCT plans maintenance ${_day(alert.from!, now)}, '
        '${_between(alert)}';
  }
  return switch (alert.until) {
    final until? when !alert.wholeDays =>
      'UCT is doing maintenance until ${_until(until, now)}',
    _ => 'UCT is doing maintenance',
  };
}

/// The same for one line on Home: what it is about, and what UCT says.
(String, String) alertLine(StatusAlert alert, DateTime now) {
  final (what, time) = alertHeadline(alert, now);
  if (alert.kind != AlertKind.problem) return ('Maintenance', time);

  final name = alert.services.firstOrNull?.words.replaceFirst('the ', '');
  final posted = alert.posted;
  return (
    name == null ? 'UCT' : _sentence([name]),
    posted == null ? what : '$what ${postedWhen(posted, now)}',
  );
}

/// The same for the top of the page, in two lines.
(String, String) alertHeadline(StatusAlert alert, DateTime now) {
  final about = alert.services.firstOrNull?.words;
  if (alert.at(now) == AlertState.planned) {
    return (
      'UCT plans maintenance',
      _sentence([
        if (about != null && !alert.touched.everything) about,
        '${_day(alert.from!, now)}, ${_between(alert)}',
      ]),
    );
  }
  if (alert.kind == AlertKind.problem) {
    final when = alert.posted == null ? '' : postedWhen(alert.posted!, now);
    return (
      'UCT posted a problem',
      _sentence([if (about != null) 'with $about', if (when != '') when]),
    );
  }
  return (
    'UCT is doing maintenance',
    _sentence([
      if (about != null && !alert.touched.everything) 'on $about',
      if (alert.until case final until? when !alert.wholeDays)
        'until ${_until(until, now)}',
    ]),
  );
}

/// The services whose silence a student notices, with what to call them.
const _noticed = {
  UctService.amathuba: 'Amathuba',
  UctService.mail: 'Outlook',
  UctService.mobile: 'UCT Mobile',
  UctService.exams: 'The exam site',
  UctService.library: 'The library',
  UctService.website: 'UCT’s website',
};

/// A service that gave Ridge nothing just now, and when. With an [errorPage]
/// it said so itself.
typedef Silent = ({UctService service, DateTime at, bool errorPage});

/// Who gave Ridge nothing just now, the latest first. Nobody who has answered
/// since.
List<Silent> justSilent(DateTime now) {
  final silent = <Silent>[];
  for (final service in _noticed.keys) {
    final (:answered, :failed, :errorPage) = Reach.instance.sighting(
      service.answersFrom,
    );
    if (failed == null || answered != null && !failed.isAfter(answered)) {
      continue;
    }
    final at = uctTime(failed);
    if (now.difference(at).abs() < const Duration(minutes: 30)) {
      silent.add((service: service, at: at, errorPage: errorPage));
    }
  }
  return silent..sort((a, b) => b.at.compareTo(a.at));
}

/// The one answer of the page, in two lines. First what stops everything: the
/// phone. Then what UCT says about something a student uses, or what Ridge has
/// just seen itself. That UCT is silent comes last, and is never "it works".
///
/// [slow] when Ridge has been looking for longer than anybody likes to wait.
(String, String) statusAnswer(
  StatusView view,
  List<Silent> silent, {
  bool slow = false,
}) {
  if (view.phoneIsOffline) {
    return ('Your phone is offline', 'Ridge looks again when it’s back');
  }
  final now = view.now;
  final looked = view.readAt == null ? '' : clockTime(uctTime(view.readAt!));
  final certain = [
    for (final alert in view.current)
      if (alert.isCertain) alert,
  ];
  final unexplained = [
    for (final one in silent)
      if (one.service != UctService.website && view.about(one.service) == null)
        one,
  ];
  final website = silent
      .where((one) => one.service == UctService.website)
      .firstOrNull;
  if (unexplained.firstOrNull case final first?) {
    final did = first.errorPage ? 'had an error' : 'gave no answer';
    return (
      unexplained.length == 1
          ? '${_noticed[first.service]} $did at ${clockTime(first.at)}'
          : '${unexplained.length} services gave no answer',
      switch (certain.firstOrNull) {
        final alert? => alertWords(alert, alert.services.firstOrNull, now),
        _ when view.saysNothing => silenceWords(
          view,
          unexplained.length == 1 ? first.service : null,
        ),
        _ when website != null =>
          website.errorPage
              ? 'UCT’s website is down too'
              : 'UCT’s website gave no answer either',
        _ when view.looking => 'Looking at UCT’s notices',
        _ => 'And Ridge can’t see UCT’s notices',
      },
    );
  }

  final problems = [
    for (final alert in certain)
      if (alert.kind == AlertKind.problem) alert,
  ];
  if (problems.length > 1) {
    return (
      'UCT posted ${problems.length} problems',
      'The latest ${postedWhen(problems.first.posted!, now)}',
    );
  }
  if (problems.firstOrNull ?? certain.firstOrNull case final alert?) {
    return alertHeadline(alert, now);
  }
  if (website != null) {
    return (
      website.errorPage
          ? 'UCT’s website is down'
          : 'UCT’s website gives no answer',
      view.looking
          ? 'Ridge is looking again'
          : 'Ridge looked at ${clockTime(website.at)}',
    );
  }
  if (view.saysNothing) {
    return (
      view.unsaid.isEmpty
          ? 'UCT hasn’t posted a problem'
          : 'UCT hasn’t posted anything new',
      'Ridge looked at $looked',
    );
  }
  if (view.looking) {
    return slow
        ? ('UCT’s website is slow to answer', 'Ridge is still looking')
        : ('Looking at UCT’s notices', 'This takes a moment');
  }
  // Something is posted, and Ridge can't tell what it means for a student.
  return view.current.isNotEmpty
      ? (
          'Nothing posted about Amathuba, mail or Wi-Fi',
          looked.isEmpty ? '' : 'Ridge looked at $looked',
        )
      : ('Ridge can’t see UCT’s notices', '');
}

/// That UCT is silent about [service], beside something that couldn't be loaded.
/// Only for a view that [StatusView.saysNothing].
String silenceWords(StatusView view, UctService? service) {
  final last = service == null ? null : view.lately(service);
  if (last?.posted case final posted?) {
    return 'UCT last posted a problem with ${view.named(last!, service!)!.words} '
        '${postedWhen(posted, view.now)}';
  }
  final looked = clockTime(uctTime(view.readAt!));
  return view.unsaid.isEmpty
      ? 'UCT hadn’t posted a problem at $looked'
      : 'UCT hadn’t posted anything new at $looked';
}

String _sentence(List<String> parts) {
  final text = parts.join(' ');
  return text.isEmpty ? '' : text[0].toUpperCase() + text.substring(1);
}

/// When it is, for a card: "Sunday 24 January, 09:00 to 17:00".
String alertPeriod(StatusAlert alert, DateTime now) {
  final from = alert.from!, until = alert.until;
  if (alert.wholeDays) {
    return until == null
        ? 'From ${dateName(from, now)}'
        : rangeWords(from, until, now);
  }
  final day = '${campusDays[from.weekday - 1]} ${dateName(from, now)}';
  if (until == null) return '$day, from ${clockTime(from)}';
  return daysFrom(from, until) == 0 || _midnight(until, from)
      ? '$day, ${_between(alert)}'
      : '$day ${clockTime(from)} to ${campusDays[until.weekday - 1]} '
            '${dateName(until, now)} ${clockTime(until)}';
}

String _between(StatusAlert alert) {
  final until = alert.until;
  if (alert.wholeDays) return 'all day';
  return until == null
      ? 'from ${clockTime(alert.from!)}'
      : '${clockTime(alert.from!)} to '
            '${_midnight(until, alert.from!) ? 'midnight' : clockTime(until)}';
}

bool _midnight(DateTime until, DateTime from) =>
    until.hour == 0 && until.minute == 0 && daysFrom(from, until) == 1;

String _day(DateTime day, DateTime now) => switch (daysFrom(now, day)) {
  <= 0 => 'today',
  1 => 'tomorrow',
  < 7 => 'on ${campusDays[day.weekday - 1]}',
  _ => 'on ${dateName(day, now)}',
};

String _until(DateTime until, DateTime now) => switch (daysFrom(now, until)) {
  <= 0 => clockTime(until),
  1 when until.hour == 0 && until.minute == 0 => 'midnight',
  1 => 'tomorrow at ${clockTime(until)}',
  _ => '${campusDays[until.weekday - 1]} at ${clockTime(until)}',
};
