import 'dart:convert';

import '../../data/amathuba/assignment_deadline.dart';
import '../../data/live/public_holidays.dart';
import '../../data/portal/student_models.dart' show hhmm, uctTime;
import '../../data/shuttles/shuttle_departures.dart';
import '../../data/shuttles/shuttle_editions.dart';
import '../../data/shuttles/shuttle_timetable.dart';
import '../../features/shuttles/next_jammie.dart';
import '../../features/shuttles/shuttle_components.dart';
import '../../theme/ridge_colors.dart';
import '../../ui/components/ridge_cover.dart' show RidgeCover;
import '../../ui/landscape/celestial.dart' show capeTownSun;
import '../campus_clock.dart' show campusDays, campusMonths;
import 'coursework_feed.dart';
import 'widget_facts.dart';

/// How far ahead the widgets are written. The timetable is asked for up to a
/// fortnight, so nothing is known beyond that.
const widgetDays = 14;

/// Published departures repeat weekly, and every one of them is a frame.
const widgetJammieDays = 7;

const _day = Duration(days: 1);

/// Everything the home-screen widgets show in the coming days.
///
/// Each widget gets a list of frames. A frame starts at an absolute instant
/// and lasts until the next one, so the phone moves from one class to the next
/// and into tomorrow without Ridge running, and without working anything out.
/// The last frame of each list says that Ridge has to be opened. iOS widgets
/// take their content in the same shape.
///
/// Holds titles, times, places and course codes, and nothing else about the
/// student.
Map<String, dynamic> widgetSnapshot({
  required WidgetFacts facts,
  required DateTime now,
  List<WidgetEvent> entries = const [],
  List<WidgetWork> tasks = const [],
  List<ShuttleRoute> routes = const [],
  String? stop,
  PublicHolidays? holidays,
  bool campusLight = true,
}) {
  final paints = _Paints();
  final instant = now.toUtc();
  final day = _dayTimeline(facts, entries, instant, paints);
  final work = _workTimeline(facts, tasks, instant, paints);
  final jammie = _jammieTimeline(routes, stop, holidays, instant, paints);
  return {
    'v': 1,
    'made': instant.millisecondsSinceEpoch,
    'paints': paints.values,
    'day': day,
    'work': work,
    'jammie': jammie,
    'sky': {'frames': _skyFrames(instant, campusLight)},
  };
}

/// Colours as solid, tone and wash for the day and then for the night, so that
/// a widget follows the system without asking Ridge again.
class _Paints {
  final values = <List<int>>[];
  final _index = <String, int>{};

  int course(String seed) => _add(
    'course ${RidgeColors.hueFor(seed).name}',
    (c) => c.coursePaint(seed),
  );

  /// One of Ridge's own colours, by its name.
  int hue(String name) =>
      _add('course $name', (c) => c.paint(RidgeHue.values.byName(name)));

  int route(String number) =>
      _add('route $number', (c) => jammiePaintIn(c, number));

  int _add(String key, RidgePaint Function(RidgeColors) paint) =>
      _index.putIfAbsent(key, () {
        values.add([
          for (final colors in [RidgeColors.day, RidgeColors.night])
            for (final color in [
              paint(colors).solid,
              paint(colors).tone,
              paint(colors).wash,
            ])
              color.toARGB32(),
        ]);
        return values.length - 1;
      });
}

/// Which stretch of the ridge a cover shows, in 96ths. The same as in Ridge.
int _crop(String seed) => (RidgeCover.cropFor(seed) * 96).round();

/// Builds one frame for every instant at which something may change, and keeps
/// those that differ from the one before.
List<Map<String, dynamic>> _frames(
  DateTime from,
  DateTime until,
  Iterable<DateTime> changes,
  Map<String, dynamic> Function(DateTime at) frame,
) {
  final instants = {
    from,
    until,
    for (
      var midnight = _campusMidnight(from).add(_day);
      midnight.isBefore(until);
      midnight = midnight.add(_day)
    )
      midnight,
    for (final change in changes)
      if (change.isAfter(from) && change.isBefore(until)) change.toUtc(),
  }.toList()..sort();
  final frames = <Map<String, dynamic>>[];
  String? previous;
  for (final at in instants) {
    final content = frame(at);
    final key = jsonEncode(content);
    if (key == previous) continue;
    previous = key;
    frames.add({'at': at.millisecondsSinceEpoch, ...content});
  }
  return frames;
}

/// The instant at which the campus day of [instant] began.
DateTime _campusMidnight(DateTime instant) =>
    _campusDay(instant).subtract(const Duration(hours: 2));

/// The campus date of [instant], as a UTC midnight.
DateTime _campusDay(DateTime instant) {
  final local = uctTime(instant);
  return DateTime.utc(local.year, local.month, local.day);
}

int _daysApart(DateTime from, DateTime to) =>
    _campusDay(to).difference(_campusDay(from)).inDays;

/// "Wed": short enough to stand beside a time in the smallest widgets.
String _weekday(DateTime at) =>
    campusDays[_campusDay(at).weekday - 1].substring(0, 3);

String _shortDate(DateTime day) =>
    '${day.day} ${campusMonths[day.month - 1].substring(0, 3)}';

/// "today", "yesterday" or "3 days ago".
String _ago(DateTime then, DateTime now) => switch (_daysApart(then, now)) {
  <= 0 => 'today',
  1 => 'yesterday',
  final days => '$days days ago',
};

String _days(int count) => count == 1 ? '1 day' : '$count days';

/// [short] and [brief] say the same in the smallest widgets, where a phone with
/// large text has room for a few words only.
Map<String, dynamic> _message(
  String title,
  String detail,
  String link, {
  String? short,
  String? brief,
}) => {
  'title': title,
  'detail': detail,
  'short': ?short,
  'brief': ?brief,
  'link': link,
};

// Taps carry places, dates and ids. See lib/app/ridge_links.dart.
String _link(String place, [Map<String, String>? query]) => Uri(
  scheme: 'ridge',
  host: 'open',
  path: '/$place',
  queryParameters: query,
).toString();

String _dateQuery(DateTime instant) =>
    _campusDay(instant).toIso8601String().substring(0, 10);

// Up next

Map<String, dynamic> _dayTimeline(
  WidgetFacts facts,
  List<WidgetEvent> entries,
  DateTime now,
  _Paints paints,
) {
  // UCT lists an exam in the class timetable as well. Its own timetable knows
  // the venue, so that copy wins, as it does on Today.
  final examStarts = {for (final e in facts.exams) (e.code, e.start)};
  final events =
      [
            ...facts.exams,
            ...?facts.classes?.where(
              (e) => !examStarts.contains((e.code, e.start)),
            ),
            ...entries,
          ]
          .where(
            (e) =>
                _leaves(e).isAfter(now) &&
                _daysApart(now, e.start) <= widgetDays,
          )
          .toList()
        ..sort((a, b) => a.start.compareTo(b.start));

  return {
    'events': [
      for (final event in events)
        {
          'title': _titleOf(event),
          // The code alone, for a widget too narrow for the name.
          if (_named(event)) 'short': event.code,
          if (_detailOf(event) case final detail when detail.isNotEmpty)
            'detail': detail,
          if (event.place.isNotEmpty) 'place': event.place,
          'from': event.allDay ? 'All day' : hhmm(event.start),
          if (event.end != null && !event.allDay) 'to': hhmm(event.end!),
          'paint': event.hue.isEmpty
              ? paints.course(event.code)
              : paints.hue(event.hue),
          'link': event.exam
              ? _link('exams')
              : _link('schedule', {
                  'date': _dateQuery(event.start),
                  'id': event.id ?? 'at-${event.start.millisecondsSinceEpoch}',
                }),
          'speak': _speakEvent(event),
        },
    ],
    'frames': _frames(now, now.add(const Duration(days: widgetDays)), [
      for (final event in events) ...[
        event.start,
        event.over,
        ..._sunSteps(event),
      ],
      ?facts.classesUntil,
    ], (at) => _dayFrame(facts, events, at)),
  };
}

/// The course name leads when there is one. Something with a title of its own,
/// such as "Mentor group", keeps that.
bool _named(WidgetEvent event) =>
    event.name.isNotEmpty && event.title == event.code;

String _titleOf(WidgetEvent event) => _named(event) ? event.name : event.title;

String _detailOf(WidgetEvent event) => [
  if (event.code.isNotEmpty &&
      (_named(event) || !event.title.contains(event.code)))
    event.code,
  if (event.detail.isNotEmpty) event.detail,
].join(' · ');

/// When [event] has nothing more to say.
DateTime _leaves(WidgetEvent event) =>
    event.allDay ? _campusMidnight(event.start).add(_day) : event.over;

String _speakEvent(WidgetEvent event) => [
  _titleOf(event),
  if (event.detail.isNotEmpty) event.detail,
  if (event.allDay)
    'all day'
  else if (event.end case final end?)
    '${hhmm(event.start)} to ${hhmm(end)}'
  else
    hhmm(event.start),
  if (event.place.isNotEmpty) event.place,
].join(', ');

/// The sun moves down the rail in a few steps, never more often than every
/// quarter of an hour.
int _sunStepCount(WidgetEvent event) => event.end == null || event.allDay
    ? 1
    : (event.end!.difference(event.start).inMinutes ~/ 15).clamp(1, 6);

List<DateTime> _sunSteps(WidgetEvent event) {
  final steps = _sunStepCount(event);
  final length = event.over.difference(event.start);
  return [
    for (var step = 1; step < steps; step++)
      event.start.add(length * (step / steps)),
  ];
}

/// How far down the rail the sun is, from 0 to 100, at the start of its step.
int _sunAt(WidgetEvent event, DateTime at) {
  final length = event.over.difference(event.start).inSeconds;
  if (event.end == null || length <= 0) return 50;

  final steps = _sunStepCount(event);
  final passed = at.difference(event.start).inSeconds;
  return (passed * steps ~/ length).clamp(0, steps - 1) * 100 ~/ steps;
}

Map<String, dynamic> _dayFrame(
  WidgetFacts facts,
  List<WidgetEvent> events,
  DateTime at,
) {
  final until = facts.classesUntil;
  final outdated = until != null && !at.isBefore(until);
  final timed = events.where((e) => !e.allDay && e.over.isAfter(at)).toList();
  final head = timed.firstOrNull;
  // Every note about the timetable is a warning: it may not be left out.
  final aged = {
    if (_dayNote(facts, at) case final note?) ...{
      'note': note,
      'least': ?_dayLeast(facts, at),
      'warn': true,
    },
  };
  if (head == null) {
    final today = events
        .where((e) => e.allDay && _daysApart(at, e.start) == 0)
        .firstOrNull;
    return {
      'say': _nothingAhead(facts, at, outdated: outdated, today: today),
      if (!outdated) ...aged,
    };
  }

  final on = !head.start.isAfter(at);
  // Something that began yesterday evening still leads into today.
  final day = on ? at : head.start;
  final same = timed
      .skip(1)
      .where((e) => _daysApart(day, e.start) == 0)
      .toList();
  final rest = [
    ...same,
    ...events.where((e) => e.allDay && _daysApart(day, e.start) == 0),
  ];
  final ends = [head, ...same].map((e) => e.end);
  // A tall widget has room for the day after as well.
  final after = events.where((e) => _daysApart(day, e.start) > 0).toList();
  final next = after.isEmpty
      ? after
      : after.where((e) => _daysApart(after.first.start, e.start) == 0);
  final exam = facts.exams
      .where((e) => e.over.isAfter(at) && e != head && !rest.contains(e))
      .firstOrNull;
  final examDays = exam == null ? null : _daysApart(at, exam.start);
  return {
    'head': events.indexOf(head),
    'label': on ? 'Now' : _dayLabel(at, head.start),
    if (_daysApart(at, head.start) > 0) 'day': _weekday(head.start),
    if (on) 'sun': _sunAt(head, at),
    if (rest.isNotEmpty)
      'then': [for (final event in rest.take(8)) events.indexOf(event)],
    if (rest.length <= 8 && !ends.contains(null))
      'done':
          'Done at ${hhmm(ends.nonNulls.reduce((a, b) => a.isAfter(b) ? a : b))}',
    if (next.isNotEmpty)
      'later': {
        'label': _dayLabel(at, next.first.start),
        'events': [for (final event in next.take(6)) events.indexOf(event)],
      },
    if (exam != null && examDays! <= widgetDays)
      'exam': {
        'event': events.indexOf(exam),
        'label': switch (examDays) {
          0 => 'Exam today',
          1 => 'Exam tomorrow',
          _ => 'Exam in $examDays days',
        },
      },
    ...aged,
  };
}

/// "Next" for later today, then the day.
String _dayLabel(DateTime now, DateTime start) {
  final day = _campusDay(start);
  final weekday = campusDays[day.weekday - 1];
  return switch (_daysApart(now, start)) {
    <= 0 => 'Next',
    1 => 'Tomorrow',
    < 7 => weekday,
    _ => '${weekday.substring(0, 3)} ${_shortDate(day)}',
  };
}

/// Said only when it changes how far the timetable can be trusted.
/// [_dayNote] in the fewest words that are still true.
String? _dayLeast(WidgetFacts facts, DateTime at) {
  final synced = facts.classesAt;
  if (_dayNote(facts, at) == null) return null;
  if (facts.lapsed) return 'Sign in again';
  if (synced == null) return 'Not loaded yet';

  final days = _daysApart(synced, at);
  return days < 2 ? 'Not complete' : '${_days(days)} old';
}

String? _dayNote(WidgetFacts facts, DateTime at) {
  if (facts.owner == null) return null;

  final synced = facts.classesAt;
  if (facts.lapsed) return 'Sign in again to see your classes';
  if (synced == null) return 'Classes not loaded yet';
  final days = _daysApart(synced, at);
  final aged = days < 2 ? null : 'Checked $days days ago';
  if (!facts.partial) return aged;
  return aged == null
      ? 'Some calendars didn’t load'
      : '$aged, some calendars missing';
}

Map<String, dynamic> _nothingAhead(
  WidgetFacts facts,
  DateTime at, {
  required bool outdated,
  WidgetEvent? today,
}) {
  final synced = facts.classesAt;
  if (facts.owner == null) {
    return _message(
      'Your day, right here',
      'Sign in to Ridge to see your classes.',
      _link('schedule'),
      short: 'Sign in',
      brief: 'For your classes',
    );
  }
  if (facts.lapsed) {
    return _message(
      'Sign in again',
      'Your UCT sign-in ended. Your classes come back after you sign in.',
      _link('today'),
      brief: 'For your classes',
    );
  }
  if (synced == null) {
    return _message(
      'Not loaded yet',
      'Open Ridge to see your classes here.',
      _link('today'),
      short: 'Not loaded',
      brief: 'Open Ridge',
    );
  }
  if (outdated) {
    return _message(
      'Classes may have changed',
      'Last updated ${_ago(synced, at)}. Open Ridge to update them.',
      _link('today'),
      short: 'Not updated',
      brief: 'Open Ridge',
    );
  }
  // The timetable is known up to, not including, this day.
  final last = _campusDay(facts.classesUntil!).subtract(_day);
  return _message(
    today?.title ?? 'Nothing coming up',
    'Nothing on your timetable up to ${_shortDate(last)}.',
    _link('schedule'),
    short: today == null ? 'Nothing on' : null,
    brief: 'Up to ${_shortDate(last)}',
  );
}

// Coursework

Map<String, dynamic> _workTimeline(
  WidgetFacts facts,
  List<WidgetWork> tasks,
  DateTime now,
  _Paints paints,
) {
  final items =
      [...?facts.work, ...tasks].where((item) => item.due.isAfter(now)).toList()
        ..sort((a, b) => a.due.compareTo(b.due));
  final known = facts.workAt?.add(CourseworkFeed.reach);
  return {
    'items': [
      for (final item in items)
        {
          'title': item.title,
          if (item.course.isNotEmpty) 'course': item.course,
          'paint': item.own && item.course.isEmpty
              ? paints.hue(RidgeHue.atlantic.name)
              : paints.course(item.seed),
          'crop': _crop(item.seed),
          'link': _workLink(item),
        },
    ],
    'frames': _frames(now, now.add(const Duration(days: widgetDays)), [
      for (final item in items) ...[
        item.due,
        for (var days = 1; days <= widgetDays; days++)
          item.due.subtract(_day * days),
      ],
      ?known,
    ], (at) => _workFrame(facts, tasks, items, known, at)),
  };
}

String _workLink(WidgetWork item) {
  if (item.own) {
    return _link('schedule', {'date': _dateQuery(item.due), 'id': item.id});
  }
  // Ridge ignores longer ids, and the tab alone is still the right place.
  return item.id.isEmpty || item.id.length > 200
      ? _link('amathuba')
      : _link('amathuba', {'id': item.id});
}

/// "Checked 08:12, 2 overdue". Work from Amathuba only counts as late when it
/// was late at that check: it may have been handed in since.
String? _workNote(WidgetFacts facts, List<WidgetWork> tasks, DateTime at) {
  final synced = facts.workAt;
  final late =
      tasks.where((task) => !task.due.isAfter(at)).length +
      (synced == null
          ? 0
          : facts.work!.where((item) => !item.due.isAfter(synced)).length);
  final parts = [
    if (synced != null)
      _daysApart(synced, at) == 0 ? hhmm(synced) : _ago(synced, at),
    if (late > 0) '$late overdue',
  ];
  if (parts.isEmpty) return null;
  return '${synced == null ? '' : 'Checked '}${parts.join(', ')}';
}

/// The half of [_workNote] that matters most, for the smallest widgets.
String? _workBrief(WidgetFacts facts, String? note, DateTime at) {
  final synced = facts.workAt;
  if (note == null || !note.contains(', ')) return note;

  final [checked, late] = note.split(', ');
  return synced != null && _daysApart(synced, at) > 0 ? checked : late;
}

Map<String, dynamic> _workFrame(
  WidgetFacts facts,
  List<WidgetWork> tasks,
  List<WidgetWork> items,
  DateTime? known,
  DateTime at,
) {
  final outdated = known != null && !at.isBefore(known);
  final due = items.where((item) => item.due.isAfter(at)).toList();
  final synced = facts.workAt;
  final note = _workNote(facts, tasks, at);
  final old = synced != null && _daysApart(synced, at) > 0;
  final notes = {
    'note': ?note,
    'brief': ?_workBrief(facts, note, at),
    if (old) ...{
      'least': '${_days(_daysApart(synced, at))} old',
      // It may not be left out, however small the widget is.
      'warn': true,
    },
  };
  if (due.isEmpty) {
    return {
      'say': synced == null
          ? _message(
              'What’s due, right here',
              facts.owner == null
                  ? 'Sign in to UCT and Amathuba in Ridge.'
                  : 'Open Amathuba in Ridge to see your deadlines here.',
              _link('amathuba'),
              short: facts.owner == null ? 'Sign in' : 'Not loaded',
              brief: facts.owner == null
                  ? 'For your deadlines'
                  : 'Open Amathuba',
            )
          : outdated
          ? _message(
              'Deadlines may have changed',
              'Last updated ${_ago(synced, at)}. Open Ridge to update them.',
              _link('amathuba'),
              short: 'Not updated',
              brief: 'Open Ridge',
            )
          : _message(
              'Nothing due',
              'No deadlines on Amathuba before '
                  '${_shortDate(_campusDay(known!))}.',
              _link('amathuba'),
              brief: 'Before ${_shortDate(_campusDay(known))}',
            ),
      if (!outdated) ...notes,
    };
  }
  return {
    'rows': [
      for (final item in due.take(8)) _workRow(item, items.indexOf(item), at),
    ],
    if (due.length > 8) 'more': due.length - 8,
    // Coursework says when it was checked. Today has room only for a warning.
    if (old) 'old': 'Deadlines checked ${_ago(synced, at)}',
    ...notes,
  };
}

Map<String, dynamic> _workRow(WidgetWork item, int index, DateTime at) {
  // The frame lasts from [at] on, so a full day has already begun to run out.
  final left = item.due.difference(at) - const Duration(milliseconds: 1);
  final days = _daysApart(at, item.due);
  final campusNow = uctTime(at);
  final deadline = plainDeadline(item.due, campusNow);
  final day = deadline.split(',').first;
  // Two days and more are counted, rounded down like everywhere in Ridge.
  // Closer than that the deadline itself says more, and it stays true however
  // late the phone gets round to drawing it.
  final (figure, unit, exact) = item.wholeDay
      ? switch (days) {
          0 => ('Today', '', ''),
          1 => ('1', 'day', day),
          _ => ('$days', 'days', day),
        }
      : left >= _day * 2
      ? ('${left.inDays}', 'days', deadline)
      : (hhmm(item.due), days < 2 ? day.toLowerCase() : day, '');
  return {
    'item': index,
    'figure': figure,
    if (unit.isNotEmpty) 'unit': unit,
    if (figure.contains(':') && days > 0) 'day': _weekday(item.due),
    if (exact.isNotEmpty) 'when': exact,
    if (left < _day) 'soon': true,
    'speak': [
      item.title,
      if (item.course.isNotEmpty) item.course,
      'due ${inSentence(item.wholeDay ? day : deadline)}',
    ].join(', '),
  };
}

// Jammie

/// Whether UCT's dates for [route] miss a day of the week that is looked at.
bool _leavesPeriod(ShuttleRoute route, DateTime today) =>
    !jammieRunsInPeriod(route, today) ||
    !jammieRunsInPeriod(route, today.add(_day * widgetJammieDays));

/// UCT's timetables for the stop are over, or not on yet, or in a PDF that
/// Ridge could not read.
Map<String, dynamic> _noCurrentTimes(
  List<ShuttleRoute> serving,
  DateTime today,
  String name,
  String link,
) {
  final periods = [
    for (final route in serving)
      if (_leavesPeriod(route, today)) ?jammieSheetDates(route, today),
  ];
  // The last to end, but only when none of them is still to come.
  final over = periods.any((period) => period.start.isAfter(today))
      ? null
      : periods.map((p) => p.end).reduce((a, b) => a.isAfter(b) ? a : b);
  if (serving.any((route) {
    final counts = route.on(today);
    return counts.isPdf && counts.tabs.isEmpty;
  })) {
    return _message(
      'Today’s times are in a PDF',
      'Ridge can’t show the ones from $name. Open UCT’s PDF from the Jammie '
          'page.',
      link,
      short: 'Jammie times',
      brief: 'In UCT’s PDF',
    );
  }
  // On their last day, after the last bus, they have not ended yet.
  final past = over != null && over.isBefore(today);
  return _message(
    'No Jammie times right now',
    over == null
        ? 'UCT has no times from $name for this week.'
        : 'UCT’s times from $name ${past ? 'ended' : 'end'} on ${over.day} '
              '${campusMonths[over.month - 1]}. Look in Ridge for newer ones.',
    link,
    // Read together with the line below it: "Jammie times. Ended 20 Dec".
    short: 'Jammie times',
    brief: over == null
        ? 'Check the dates'
        : '${past ? 'Ended' : 'They end'} ${_shortDate(over)}',
  );
}

Map<String, dynamic> _jammieTimeline(
  List<ShuttleRoute> routes,
  String? stop,
  PublicHolidays? holidays,
  DateTime now,
  _Paints paints,
) {
  if (stop == null) {
    return {
      'trips': const <Object>[],
      'frames': [
        {
          'at': now.millisecondsSinceEpoch,
          'say': _message(
            'Your next Jammie',
            'Choose your stop in Ridge to see its next buses.',
            _link('jammie'),
            short: 'Your Jammie',
            brief: 'Choose a stop',
          ),
        },
      ],
    };
  }

  final link = _link('jammie', {'id': stop});
  final name = shuttleStopName(stop);
  final serving = [
    for (final route in routes)
      if (jammieStopsOn(route).contains(stop)) route,
  ];
  final checked = serving
      .map((route) => route.on(_campusDay(now)).checkedAt)
      .nonNulls
      .fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
  final until = now.add(const Duration(days: widgetJammieDays));

  // Every day a frame can show: the last one still looks a week ahead for the
  // next bus, as the board in the app does.
  final trips = <JammieTrip>[];
  final byDay = <DateTime, ({int first, List<JammieTrip> trips})>{};
  for (var ahead = 0; ahead <= widgetJammieDays * 2; ahead++) {
    final day = _campusDay(now).add(_day * ahead);
    final all = jammieDay(serving, stop, day, published: holidays);
    byDay[day] = (first: trips.length, trips: all);
    trips.addAll(all);
  }
  var shown = 0;

  Map<String, dynamic> frame(DateTime at) {
    if (!at.isBefore(until)) {
      return {
        'say': _message(
          'Jammie times may have changed',
          'Open Ridge to load the next ones from $name.',
          link,
          short: 'Not updated',
          brief: 'Open Ridge',
        ),
      };
    }
    final today = _campusDay(at);
    final minute = shuttleMinute(uctTime(at));
    for (var ahead = 0; ahead <= widgetJammieDays; ahead++) {
      final day = today.add(_day * ahead);
      final all = byDay[day]!.trips;
      final next = all.indexWhere((trip) => !trip.at.isBefore(minute));
      if (next < 0) continue;

      final count = (all.length - next).clamp(1, 8);
      final trip = byDay[day]!.first + next;
      if (trip + count > shown) shown = trip + count;
      return {
        'trip': trip,
        'count': count,
        if (ahead > 0) ...{
          'label': jammieDayName(day, today),
          'day': campusDays[day.weekday - 1].substring(0, 3),
          // Of some routes nobody knows whether they run on a holiday.
          'why': switch ((
            byDay[today]!.trips.isEmpty,
            jammieUnlisted(serving, stop, today, published: holidays).isEmpty,
          )) {
            (true, true) => 'No times from here today',
            (true, false) => 'Public holiday today',
            (false, true) => 'Today’s last Jammie has gone',
            (false, false) => 'The last listed Jammie has gone',
          },
        },
        'note': [
          'Timetable times',
          if (jammieHoliday(day, holidays)) 'public holiday',
          if (checked == null)
            'not checked yet'
          else if (_daysApart(checked, at) > 0)
            'checked ${_ago(checked, at)}',
        ].join(', '),
        // Where that is too long. It still says that this is a timetable.
        'brief': ?checked == null
            ? 'Timetable not checked yet'
            : _daysApart(checked, at) > 0
            ? 'Timetable, ${_days(_daysApart(checked, at))} old'
            : jammieHoliday(day, holidays)
            ? 'Public holiday timetable'
            : null,
        'least': checked == null
            ? 'Not checked yet'
            : _daysApart(checked, at) > 0
            ? '${_days(_daysApart(checked, at))} old'
            : jammieHoliday(day, holidays)
            ? 'Public holiday'
            : 'Timetable',
        if (checked == null || _daysApart(checked, at) > 0) 'warn': true,
      };
    }
    return {
      'say': serving.any((route) => _leavesPeriod(route, today))
          ? _noCurrentTimes(serving, today, name, link)
          : _message(
              'No Jammie this week',
              'UCT has no times from $name for the next 7 days.',
              link,
              short: 'No Jammie',
              brief: 'Next 7 days',
            ),
    };
  }

  final frames = _frames(now, until, [
    for (final trip in trips)
      // A bus counts as due until its minute is over. Trips are campus
      // wall-clock times.
      trip.at.subtract(const Duration(hours: 1, minutes: 59)),
  ], frame);
  return {
    'stop': name,
    'link': link,
    'trips': [
      for (final trip in trips.take(shown))
        {
          'at': trip.time,
          'route': trip.numbers.replaceAll(' ', ''),
          'to': jammieHeading(trip),
          'via': trip.destination == null
              ? 'Later stops not listed'
              : !trip.arrivalTimed
              ? 'No arrival time'
              : trip.via.isEmpty
              ? 'Direct'
              : 'via ${trip.via.map((call) => call.name).join(', ')}',
          'paint': paints.route(trip.numbers),
          'crop': _crop(trip.numbers),
        },
    ],
    'frames': frames,
  };
}

// The mountain

/// Which picture of the mountain hangs behind the date, by the real sun.
List<Map<String, dynamic>> _skyFrames(DateTime now, bool campusLight) {
  // Solar times are hours on the campus clock.
  ({DateTime dawn, DateTime day, DateTime golden, DateTime night}) light(
    DateTime day,
  ) {
    final sun = capeTownSun(day);
    DateTime at(double hour) =>
        day.add(Duration(minutes: (hour * 60).round() - 120));
    return (
      dawn: at(sun.rise - .9),
      day: at(sun.rise + .8),
      golden: at(sun.set - 1.4),
      night: at(sun.set + .7),
    );
  }

  final until = now.add(const Duration(days: widgetDays));
  return _frames(
    now,
    until,
    [
      if (campusLight)
        for (var ahead = 0; ahead <= widgetDays; ahead++)
          ...switch (light(_campusDay(now).add(_day * ahead))) {
            final l => [l.dawn, l.day, l.golden, l.night],
          },
    ],
    (at) {
      final day = _campusDay(at);
      final sun = light(day);
      return {
        'scene': !campusLight
            ? 'navy'
            : at.isBefore(sun.dawn) || !at.isBefore(sun.night)
            ? 'night'
            : at.isBefore(sun.day)
            ? 'dawn'
            : at.isBefore(sun.golden)
            ? 'day'
            : 'golden',
        // A date must never be wrong, so the last frame has none.
        if (at.isBefore(until)) ...{
          'weekday': campusDays[day.weekday - 1],
          'date': '${day.day} ${campusMonths[day.month - 1]}',
        },
      };
    },
  );
}
