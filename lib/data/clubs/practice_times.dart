import 'package:flutter/foundation.dart';

import '../campus_info/published_text.dart';
import '../live/live_html.dart' show clean;

/// When a club meets every week, read from the way people write it down:
/// "Monday and Wednesday: 16h00-18h00 - Hall 1".
@immutable
class Practice {
  const Practice({
    required this.weekdays,
    required this.hours,
    this.who = '',
    this.place = '',
    this.note = '',
  });

  /// 1 (Monday) to 7, in the order of the week.
  final List<int> weekdays;
  final HourSpan hours;

  /// A team or a level, as the club calls it. Empty when it is for everybody.
  final String who;
  final String place;

  /// What stands in brackets after the time, such as "coached".
  final String note;

  Practice at(String place) => Practice(
    weekdays: weekdays,
    hours: hours,
    who: who,
    place: place,
    note: note,
  );

  @override
  bool operator ==(Object other) =>
      other is Practice &&
      listEquals(other.weekdays, weekdays) &&
      other.hours == hours &&
      other.who == who &&
      other.place == place &&
      other.note == note;

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(weekdays), hours, who, place, note);

  @override
  String toString() =>
      '$who $weekdays ${hours.from}-${hours.to} $place ($note)'.trim();
}

/// What [readPractices] made of a text.
@immutable
class PracticeTimes {
  const PracticeTimes(this.practices, {required this.whole});

  static const none = PracticeTimes([], whole: true);

  final List<Practice> practices;

  /// Whether every day and time in the text is among [practices]. When it is
  /// not, only the text itself says when the club meets.
  final bool whole;
}

/// Reads the [lines] of a list of practice times. A line it is not sure about
/// is left alone and makes the result not [PracticeTimes.whole].
///
/// With [loosePlaces], a short line without a day or a time names the place of
/// what stands above it, as in UCT Sport's table.
PracticeTimes readPractices(
  Iterable<String> lines, {
  bool loosePlaces = false,
}) {
  final reader = _Reader(loosePlaces: loosePlaces);
  for (final line in lines) {
    reader.read(oneLine(clean(line)));
  }
  return PracticeTimes(
    List.unmodifiable(reader.practices),
    whole: reader.whole,
  );
}

/// Whether [text] says something about a day of the week or a time of day.
bool mentionsTimes(String text) =>
    _dayWord.hasMatch(text) || _anyTime.hasMatch(text);

/// Whether [text] gives a time of day.
bool mentionsClock(String text) => _anyTime.hasMatch(text);

const _day =
    r'(?:mon|tue|wed|thu|fri|sat|sun)[a-z]*|weekdays?|week days|weekends?';
final _dayWord = RegExp(
  r'\b(?:(?:mon|tues|wednes|thurs|fri|satur|sun)days?|'
  r'(?:mon|tues?|wed|thur?s?|fri|sat|sun)\b|weekdays?|weekends?)',
  caseSensitive: false,
);
final _days = RegExp(
  '(?:$_day)(?:\\s*(?:,|&|/|-|–|—|\\band\\b|\\bto\\b|\\s)+\\s*(?:$_day))*',
  caseSensitive: false,
);
const _time = r'\d{1,2}(?:\s?[:h.]\s?\d{2})?\s?(?:[ap]\.?m\b\.?)?';
final _span = RegExp(
  '(?<![\\d.])(?<!\\d:)($_time)\\s*(?:-|–|—|\\bto\\b|\\buntil\\b|\\btill\\b)\\s*'
  '($_time)(?![\\d:])',
  caseSensitive: false,
);
final _anyTime = RegExp(
  r'(?<![\d.])(?<!\d:)\d{1,2}(?:\s?[:h]\s?\d{2}\b|\s?[ap]\.?m\b)',
  caseSensitive: false,
);
final _place = RegExp(
  r'^(?:[a-z]+ )?(?:venues?|locations?|place|where[a-z ]*)\s*:\s*(.*)$',
  caseSensitive: false,
);

/// Words that announce times and name no team.
final _announces = RegExp(
  r'\b(?:train|practi[cs]|times?|session|schedule|when|weekly)',
  caseSensitive: false,
);
final _announcing = RegExp(
  r':|\b(?:train(?:s|ing)?|practi[cs]\w*|times?|sessions?|schedule|when|weekly)\b',
  caseSensitive: false,
);

/// "When to join us", "Where we ride"
final _noTeam = RegExp(
  r'^(?:to|our|you|we|us|the|are)\b|\b(?:join|find)\b',
  caseSensitive: false,
);

sealed class _Part {}

class _Days extends _Part {
  _Days(this.weekdays);
  final List<int> weekdays;
}

class _Hours extends _Part {
  _Hours(this.span);
  final HourSpan span;
}

class _Words extends _Part {
  _Words(this.raw);
  final String raw;
  late final String text = _tidyName(raw);

  bool get inBrackets => RegExp(r'^\s*\(.*\)[\s+,;.]*$').hasMatch(raw);
}

class _Reader {
  _Reader({required this.loosePlaces});

  final bool loosePlaces;
  final practices = <Practice>[];
  bool whole = true;

  /// Said on a line of its own, for the lines after it.
  String _who = '';
  List<int>? _on;

  String _placeAbove = '';
  bool _placeNext = false;

  void read(String line) {
    if (line.isEmpty) return;

    final timed = mentionsTimes(line);
    final placeNext = _placeNext;
    _placeNext = false;
    if (_place.firstMatch(line) case final said? when !timed) {
      final place = said[1]!.trim();
      if (place.isEmpty) {
        _placeNext = true;
      } else if (place.length <= 80) {
        _here(place);
      }
      return;
    }
    if (placeNext && !timed && line.length <= 60) return _here(line);
    if (!timed) return _heading(line);

    final found = _read(line);
    if (found == null) {
      whole = false;
    } else {
      practices.addAll(found);
    }
  }

  void _here(String place) {
    final clean = _tidyName(place);
    // Under the times it belongs to, or above them.
    final open = practices.where((practice) => practice.place.isEmpty);
    if (open.isEmpty) _placeAbove = clean;
    for (final (index, practice) in practices.indexed) {
      if (practice.place.isEmpty) practices[index] = practice.at(clean);
    }
  }

  void _heading(String line) {
    final last = practices.lastOrNull;
    final heads = line.endsWith(':') && line.length <= 40;
    if (loosePlaces && !heads && last != null && last.place.isEmpty) {
      if (line.length <= 40) practices.last = last.at(_tidyName(line));
      return;
    }
    if (!heads && !_announces.hasMatch(line)) return;
    _on = null;
    _who = heads ? _team(line) : '';
  }

  /// The name in front of the times, without the words that announce them:
  /// "Practice times: First team" and "The first team trains on".
  static String _team(String text) {
    final names = [
      for (final part in text.split(_announcing))
        if (_tidyName(part) case final name when name.isNotEmpty) name,
    ];
    return names.length == 1 && !_noTeam.hasMatch(names.single)
        ? names.single
        : '';
  }

  List<Practice>? _read(String line) {
    // A sentence can mean anything by a day and a time.
    if (line.length > 160) return null;
    final parts = _parts(line);
    if (parts == null) return null;

    final spans = parts.whereType<_Hours>().length;
    final days = parts.whereType<_Days>().length;
    if (spans == 0) {
      // "Wednesday:", with the times under it.
      final only = parts.whereType<_Words>().every((w) => w.text.isEmpty);
      if (days != 1 || !only) return null;
      _on = parts.whereType<_Days>().single.weekdays;
      return const [];
    }

    final found = <Practice>[];
    if (days == 0) {
      final on = _on;
      if (on == null || spans != 1) return null;
      return [
        _practice(
          on,
          parts.whereType<_Hours>().single.span,
          who: _before(parts),
          after: _after(parts, parts.indexWhere((p) => p is _Hours)),
        ),
      ];
    }
    _on = null;

    final firstDays = parts.indexWhere((part) => part is _Days);
    final firstHours = parts.indexWhere((part) => part is _Hours);
    if (firstHours < firstDays) {
      // "19h30-21h00 at the Astro, Tuesday and Thursday"
      if (spans != 1 || days != 1) return null;
      return [
        _practice(
          (parts[firstDays] as _Days).weekdays,
          (parts[firstHours] as _Hours).span,
          who: _before(parts),
          after: _after(parts, firstHours),
        ),
      ];
    }

    var who = _before(parts);
    List<int>? on;
    var used = true;
    var between = '';
    for (final (index, part) in parts.indexed) {
      switch (part) {
        case _Days(:final weekdays):
          if (!used) return null;
          on = weekdays;
          used = false;
          between = '';
        case _Words(:final text):
          if (on != null && !used) between = text;
        case _Hours(:final span):
          if (on == null) return null;
          var after = _after(parts, index);
          var next = who;
          // "17h30-19h00. Second team: Wednesday"
          if (after != null &&
              after.raw.trimRight().endsWith(':') &&
              parts.elementAtOrNull(index + 2) is _Days) {
            final cut = after.raw.lastIndexOf(RegExp(r'[.;,]\s'));
            next = _team(after.raw.substring(cut + 1));
            after = cut < 0 ? null : _Words(after.raw.substring(0, cut));
          }
          found.add(
            _practice(on, span, who: who, after: after, place: between),
          );
          who = next;
          used = true;
      }
    }
    return used ? found : null;
  }

  Practice _practice(
    List<int> on,
    HourSpan hours, {
    required String who,
    required _Words? after,
    String place = '',
  }) {
    final said = after?.text ?? '';
    // "18h00-20h00: Social games", "18h00-20h00 (coached)"
    final activity = after?.raw.trimLeft().startsWith(':') ?? false;
    final aside =
        activity || (after?.inBrackets ?? false) || _announces.hasMatch(said);
    final at = aside || said.isEmpty ? place : said;
    return Practice(
      weekdays: on,
      hours: hours,
      who: who.isEmpty ? _who : who,
      place: at.isEmpty ? _placeAbove : at,
      note: aside ? said : '',
    );
  }

  static String _before(List<_Part> parts) => switch (parts.first) {
    _Words(:final raw) => _team(raw),
    _ => '',
  };

  static _Words? _after(List<_Part> parts, int index) =>
      switch (parts.elementAtOrNull(index + 1)) {
        final _Words words => words,
        _ => null,
      };

  /// Null when the line has a time that belongs to nothing, such as "18h00".
  static List<_Part>? _parts(String line) {
    final found = <(int, int, _Part)>[];
    for (final match in _span.allMatches(line)) {
      final span = _hours(match[1]!, match[2]!);
      if (span == null) return null;
      found.add((match.start, match.end, _Hours(span)));
    }
    for (final match in _days.allMatches(line)) {
      final weekdays = _weekdays(match[0]!);
      if (weekdays == null) continue;
      found.add((match.start, match.end, _Days(weekdays)));
    }
    found.sort((a, b) => a.$1.compareTo(b.$1));

    final parts = <_Part>[];
    var end = 0;
    void words(int from, int to) {
      parts.add(_Words(line.substring(from, to)));
    }

    for (final (from, to, part) in found) {
      if (from < end) return null;
      words(end, from);
      parts.add(part);
      end = to;
    }
    words(end, line.length);

    for (final part in parts.whereType<_Words>()) {
      // Another time, or more than the name of a team or a hall.
      if (_anyTime.hasMatch(part.text) || part.text.length > 48) return null;
    }
    parts.removeWhere((part) => part is _Words && part.text.isEmpty);
    return parts;
  }

  static List<int>? _weekdays(String text) {
    final weekdays = <int>{};
    int? before;
    var from = 0;
    for (final match in RegExp(_day, caseSensitive: false).allMatches(text)) {
      final word = match[0]!.toLowerCase();
      // "Social" and "Women" are not days of the week.
      if (!_dayWord.hasMatch(word)) return null;
      if (word.startsWith('week')) {
        weekdays.addAll(
          word.contains('end') ? const [6, 7] : const [1, 2, 3, 4, 5],
        );
        before = null;
      } else {
        final day = weekdayNumber(word);
        if (day == null) return null;
        final joint = text.substring(from, match.start);
        final range = RegExp(r'-|–|—|\bto\b').hasMatch(joint);
        if (before != null && range) {
          if (day <= before) return null;
          for (var d = before; d < day; d++) {
            weekdays.add(d);
          }
        }
        weekdays.add(day);
        before = day;
      }
      from = match.end;
    }
    return weekdays.isEmpty ? null : (weekdays.toList()..sort());
  }

  static HourSpan? _hours(String from, String to) {
    String tight(String time) => time
        .toLowerCase()
        .replaceAll(RegExp(r'\s'), '')
        .replaceAllMapped(RegExp(r'([ap])\.?m\.?$'), (m) => '${m[1]}m');
    final start = tight(from), end = tight(to);
    final half = RegExp(r'[ap]m$').firstMatch(end)?[0];
    // "4-6pm" starts in the afternoon as well, "11-1pm" does not.
    final bare = !RegExp(r'[ap]m$|[:h.]').hasMatch(start);
    if (bare && half == null) return null;
    HourSpan? span;
    if (!bare) {
      span = hourSpan(start, end);
    } else {
      final same = hourSpan('$start$half', end);
      span = same != null && same.to <= 1440
          ? same
          : hourSpan('$start${half == 'pm' ? 'am' : 'pm'}', end);
    }
    // Nothing a club does on campus lasts longer, so it was misread.
    return span == null || span.to - span.from > 8 * 60 ? null : span;
  }
}

final _joints = RegExp(
  r'^(?:[\s,;:.\-–—+&/|]|\b(?:at|in|from|and|on|the)\b(?=\s|$))+|'
  r'(?:[\s,;:\-–—+&/|]|(?<=\s)(?:at|in|from|and|on|between)\b)+$',
  caseSensitive: false,
);

/// A name without what joined it to the rest of the line.
String _tidyName(String text) {
  var name = text.trim();
  for (var before = ''; before != name;) {
    before = name;
    name = name.replaceAll(_joints, '').trim();
    if (name.startsWith('(') && name.endsWith(')')) {
      name = name.substring(1, name.length - 1).trim();
    }
  }
  name = name
      .replaceAll(RegExp(r'^\(|(?<!\([^)]*)\)$'), '')
      .replaceAll(RegExp(r'[\s\-–—]*\($'), '')
      .replaceAll(RegExp(r'\.$'), '')
      .trim();
  return !RegExp('[a-z]', caseSensitive: false).hasMatch(name) || name == 'UCT'
      ? ''
      : name;
}
