import 'package:flutter/foundation.dart';

import '../portal/student_models.dart' show uctTime;

/// The instant at which the clocks in Cape Town show [campus]. The opposite of
/// [uctTime]. Campus dates and times are UTC values that carry South African
/// wall-clock fields, as everywhere in Ridge.
DateTime campusInstant(DateTime campus) =>
    campus.subtract(const Duration(hours: 2));

/// The campus date of a campus time.
DateTime campusDay(DateTime campus) =>
    DateTime.utc(campus.year, campus.month, campus.day);

/// The pigments a student can choose from. The names are those of `RidgeHue`.
enum PersonalHue { atlantic, protea, fynbos, erica, kelp, disa, restio }

/// What an entry is, for its glyph and the words Ridge suggests.
enum PersonalKind { event, tutorial, work, sport, study }

/// Every week on [weekdays] (1 is Monday), up to and including [until].
@immutable
class WeeklyRepeat {
  WeeklyRepeat({required Iterable<int> weekdays, required DateTime until})
    : weekdays = Set.unmodifiable(weekdays.toList()..sort()),
      until = campusDay(until);

  final Set<int> weekdays;

  /// A campus date.
  final DateTime until;

  WeeklyRepeat copyWith({Iterable<int>? weekdays, DateTime? until}) =>
      WeeklyRepeat(
        weekdays: weekdays ?? this.weekdays,
        until: until ?? this.until,
      );

  @override
  bool operator ==(Object other) =>
      other is WeeklyRepeat &&
      other.until == until &&
      setEquals(other.weekdays, weekdays);

  @override
  int get hashCode => Object.hash(until, Object.hashAllUnordered(weekdays));
}

const _same = Object();

/// Something the student put in their own calendar, once or every week.
///
/// Holds a South African date and clock time rather than an instant, so a
/// weekly 14:00 stays 14:00 whatever the phone's timezone does. For a moment in
/// time, ask one of its [PersonalOccurrence]s.
@immutable
class PersonalEntry {
  PersonalEntry({
    required this.id,
    required this.title,
    required DateTime day,
    this.from,
    this.to,
    this.kind = PersonalKind.event,
    this.place = '',
    this.placeId,
    this.courseCode = '',
    this.hue,
    this.note = '',
    this.remind,
    this.repeat,
    Iterable<DateTime> skipped = const [],
    this.series,
    this.link,
  }) : assert((from == null) == (to == null), 'Give both times or neither.'),
       assert(from == null || to! > from, 'An entry ends after it starts.'),
       day = campusDay(day),
       skipped = Set.unmodifiable(skipped.map(campusDay));

  /// An entry between two instants, such as a planned study session.
  factory PersonalEntry.between({
    required String id,
    required String title,
    required DateTime start,
    required DateTime end,
    PersonalKind kind = PersonalKind.event,
    String place = '',
    String? placeId,
    String courseCode = '',
    PersonalHue? hue,
    String note = '',
    int? remind,
    String? link,
  }) {
    final local = uctTime(start), day = campusDay(local);
    final from = local.difference(day).inMinutes;
    final length = end.difference(start).inMinutes;
    return PersonalEntry(
      id: id,
      title: title,
      day: day,
      from: from,
      to: from + (length < 1 ? 1 : length),
      kind: kind,
      place: place,
      placeId: placeId,
      courseCode: courseCode,
      hue: hue,
      note: note,
      remind: remind,
      link: link,
    );
  }

  final String id;
  final String title;

  /// The campus date it is on, or first is on.
  final DateTime day;

  /// Minutes after midnight in South Africa. Null, like [to], for all day.
  final int? from;

  /// Minutes after midnight of [day]. More than 1440 runs into the next day,
  /// as a night shift does.
  final int? to;

  final PersonalKind kind;

  /// As the student wrote or picked it. May be empty.
  final String place;

  /// Set when [place] was picked from UCT's published places.
  final String? placeId;
  final String courseCode;

  /// Null follows [courseCode], or else [kind].
  final PersonalHue? hue;
  final String note;

  /// Minutes before the start. All day counts from 08:00. Null is no reminder.
  final int? remind;

  final WeeklyRepeat? repeat;

  /// Days of [repeat] that were deleted, or changed on their own.
  final Set<DateTime> skipped;

  /// The repeating entry that this single day was taken out of.
  final String? series;

  /// Another feature's own reference. Never shown.
  final String? link;

  bool get allDay => from == null;

  /// Whether one of its occurrences begins on [day], a campus date.
  bool startsOn(DateTime day) {
    final repeat = this.repeat;
    if (repeat == null) return day == this.day;

    return !day.isBefore(this.day) &&
        !day.isAfter(repeat.until) &&
        repeat.weekdays.contains(day.weekday) &&
        !skipped.contains(day);
  }

  /// The first occurrence on or after the campus date [day].
  PersonalOccurrence? nextOn(DateTime day) {
    if (repeat == null) {
      return this.day.isBefore(day) ? null : PersonalOccurrence(this, this.day);
    }
    var at = day.isBefore(this.day) ? this.day : day;
    while (!at.isAfter(repeat!.until)) {
      if (startsOn(at)) return PersonalOccurrence(this, at);
      at = at.add(const Duration(days: 1));
    }
    return null;
  }

  /// Every occurrence that overlaps the instants [from] to [to], in order.
  Iterable<PersonalOccurrence> between(DateTime from, DateTime to) sync* {
    // A night shift that began yesterday still counts.
    final reach = Duration(days: allDay ? 0 : (this.to! - 1) ~/ 1440);
    final first = campusDay(uctTime(from)).subtract(reach);
    final last = campusDay(uctTime(to));
    var next = nextOn(first);
    while (next != null && !next.day.isAfter(last)) {
      if (next.start.isBefore(to) && next.end.isAfter(from)) yield next;
      next = repeat == null
          ? null
          : nextOn(next.day.add(const Duration(days: 1)));
    }
  }

  PersonalEntry copyWith({
    String? id,
    String? title,
    DateTime? day,
    Object? from = _same,
    Object? to = _same,
    PersonalKind? kind,
    String? place,
    Object? placeId = _same,
    String? courseCode,
    Object? hue = _same,
    String? note,
    Object? remind = _same,
    Object? repeat = _same,
    Iterable<DateTime>? skipped,
    Object? series = _same,
    Object? link = _same,
  }) => PersonalEntry(
    id: id ?? this.id,
    title: title ?? this.title,
    day: day ?? this.day,
    from: identical(from, _same) ? this.from : from as int?,
    to: identical(to, _same) ? this.to : to as int?,
    kind: kind ?? this.kind,
    place: place ?? this.place,
    placeId: identical(placeId, _same) ? this.placeId : placeId as String?,
    courseCode: courseCode ?? this.courseCode,
    hue: identical(hue, _same) ? this.hue : hue as PersonalHue?,
    note: note ?? this.note,
    remind: identical(remind, _same) ? this.remind : remind as int?,
    repeat: identical(repeat, _same) ? this.repeat : repeat as WeeklyRepeat?,
    skipped: skipped ?? this.skipped,
    series: identical(series, _same) ? this.series : series as String?,
    link: identical(link, _same) ? this.link : link as String?,
  );

  factory PersonalEntry.fromJson(Map<String, dynamic> json) {
    final repeat = json['repeat'];
    final from = json['from'] as int?, to = json['to'] as int?;
    if ((from == null) != (to == null) || (from != null && to! <= from)) {
      throw const FormatException('An entry has impossible times.');
    }
    return PersonalEntry(
      id: json['id'] as String,
      title: json['title'] as String,
      day: dayFromKey(json['day']),
      from: from,
      to: to,
      kind: _named(PersonalKind.values, json['kind']) ?? PersonalKind.event,
      place: json['place'] as String? ?? '',
      placeId: json['placeId'] as String?,
      courseCode: json['course'] as String? ?? '',
      hue: _named(PersonalHue.values, json['hue']),
      note: json['note'] as String? ?? '',
      remind: json['remind'] as int?,
      repeat: repeat is Map
          ? WeeklyRepeat(
              weekdays: (repeat['weekdays'] as List).cast<int>(),
              until: dayFromKey(repeat['until']),
            )
          : null,
      skipped: (json['skipped'] as List? ?? const []).map(dayFromKey),
      series: json['series'] as String?,
      link: json['link'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'day': dayKey(day),
    'from': ?from,
    'to': ?to,
    'kind': kind.name,
    if (place.isNotEmpty) 'place': place,
    'placeId': ?placeId,
    if (courseCode.isNotEmpty) 'course': courseCode,
    'hue': ?hue?.name,
    if (note.isNotEmpty) 'note': note,
    'remind': ?remind,
    if (repeat case final repeat?)
      'repeat': {
        'weekdays': repeat.weekdays.toList(),
        'until': dayKey(repeat.until),
      },
    if (skipped.isNotEmpty) 'skipped': [...skipped.map(dayKey)]..sort(),
    'series': ?series,
    'link': ?link,
  };
}

/// One time that an entry happens. [start] and [end] are instants, as on
/// `StudentEvent`; [campusStart] and [campusEnd] are what the clock shows.
@immutable
class PersonalOccurrence {
  const PersonalOccurrence(this.entry, this.day);

  final PersonalEntry entry;

  /// The campus date it begins on.
  final DateTime day;

  /// Stable between launches, and different for each day of a repeat.
  String get id => '${entry.id}@${dayKey(day)}';

  String get title => entry.title;
  String get place => entry.place;
  String get courseCode => entry.courseCode;
  PersonalKind get kind => entry.kind;
  bool get allDay => entry.allDay;
  bool get repeats => entry.repeat != null;

  DateTime get campusStart => day.add(Duration(minutes: entry.from ?? 0));

  /// Midnight after the day for something that lasts all day.
  DateTime get campusEnd => day.add(Duration(minutes: entry.to ?? 1440));

  DateTime get start => campusInstant(campusStart);
  DateTime get end => campusInstant(campusEnd);

  /// When its reminder is due, or null without one.
  DateTime? get remindAt => _remindAt(entry.remind, day, entry.from);

  @override
  bool operator ==(Object other) =>
      other is PersonalOccurrence && other.entry == entry && other.day == day;

  @override
  int get hashCode => Object.hash(entry, day);
}

/// Something to get done. Coursework in Amathuba is never one of these.
@immutable
class PersonalTask {
  PersonalTask({
    required this.id,
    required this.title,
    required this.created,
    DateTime? dueDay,
    this.dueTime,
    this.courseCode = '',
    this.remind,
    this.done,
    this.link,
  }) : assert(dueTime == null || dueDay != null, 'A time needs a day.'),
       dueDay = dueDay == null ? null : campusDay(dueDay);

  final String id;
  final String title;

  /// An instant, like [done].
  final DateTime created;

  /// A campus date.
  final DateTime? dueDay;

  /// Minutes after midnight in South Africa. Null when only the day matters.
  final int? dueTime;
  final String courseCode;

  /// Minutes before it is due. Without a time, that counts from 08:00.
  final int? remind;

  /// When it was ticked off, or null while it is open.
  final DateTime? done;

  /// Another feature's own reference. Never shown.
  final String? link;

  bool get isDone => done != null;

  /// The instant after which it is late. The end of the day without a time.
  DateTime? get due => dueDay == null
      ? null
      : campusInstant(dueDay!.add(Duration(minutes: dueTime ?? 1440)));

  bool isLate(DateTime now) => !isDone && (due?.isBefore(now) ?? false);

  DateTime? get remindAt =>
      dueDay == null || isDone ? null : _remindAt(remind, dueDay!, dueTime);

  PersonalTask copyWith({
    String? title,
    Object? dueDay = _same,
    Object? dueTime = _same,
    String? courseCode,
    Object? remind = _same,
    Object? done = _same,
  }) => PersonalTask(
    id: id,
    title: title ?? this.title,
    created: created,
    dueDay: identical(dueDay, _same) ? this.dueDay : dueDay as DateTime?,
    dueTime: identical(dueTime, _same) ? this.dueTime : dueTime as int?,
    courseCode: courseCode ?? this.courseCode,
    remind: identical(remind, _same) ? this.remind : remind as int?,
    done: identical(done, _same) ? this.done : done as DateTime?,
    link: link,
  );

  factory PersonalTask.fromJson(Map<String, dynamic> json) {
    final due = json['due'], time = json['time'] as int?;
    if (due == null && time != null) {
      throw const FormatException('A task has a time without a day.');
    }
    return PersonalTask(
      id: json['id'] as String,
      title: json['title'] as String,
      created: DateTime.parse(json['created'] as String).toUtc(),
      dueDay: due == null ? null : dayFromKey(due),
      dueTime: time,
      courseCode: json['course'] as String? ?? '',
      remind: json['remind'] as int?,
      done: json['done'] == null
          ? null
          : DateTime.parse(json['done'] as String).toUtc(),
      link: json['link'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'created': created.toUtc().toIso8601String(),
    if (dueDay case final day?) 'due': dayKey(day),
    'time': ?dueTime,
    if (courseCode.isNotEmpty) 'course': courseCode,
    'remind': ?remind,
    if (done case final done?) 'done': done.toUtc().toIso8601String(),
    'link': ?link,
  };
}

/// The hour that reminders for a whole day count from.
const wholeDayReminderHour = 8;

DateTime? _remindAt(int? lead, DateTime day, int? minutes) => lead == null
    ? null
    : campusInstant(
        day.add(
          Duration(minutes: (minutes ?? wholeDayReminderHour * 60) - lead),
        ),
      );

/// "2026-03-14", for a campus date.
String dayKey(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

/// The opposite of [dayKey]. Throws a [FormatException] for anything else.
DateTime dayFromKey(Object? value) {
  final match = RegExp(r'^(\d{4})-(\d\d)-(\d\d)$').firstMatch('$value');
  if (match == null) throw FormatException('Not a date', value);

  final day = DateTime.utc(
    int.parse(match[1]!),
    int.parse(match[2]!),
    int.parse(match[3]!),
  );
  // DateTime rolls 31 February over to March.
  if (dayKey(day) != value) throw FormatException('Not a date', value);
  return day;
}

T? _named<T extends Enum>(List<T> values, Object? name) =>
    values.where((value) => value.name == name).firstOrNull;
