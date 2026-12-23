import 'package:flutter/foundation.dart';

import '../exams/exam_details.dart' show isExamEvent;
import '../portal/student_models.dart';
import '../schedule/class_kind.dart';
import 'personal_models.dart';

/// A time in the week: 1 is Monday, and [minute] counts from midnight, both as
/// the clocks at UCT show them.
typedef ClassSlot = ({int weekday, int minute});

/// What stays the same about a class from week to week. UCT's titles do not.
@immutable
class ClassKey {
  const ClassKey._({
    required this.course,
    required this.kind,
    required this.term,
    required this.slot,
    required this.day,
  });

  /// Null for what never gets a venue of the student's own: an exam, whose
  /// venue only UCT may give, and what has no time.
  static ClassKey? of(StudentEvent event) {
    final start = event.start;
    if (start == null || event.allDay || isExamEvent(event)) return null;

    final course = event.courseCode.isEmpty ? event.title : event.courseCode;
    if (course.trim().isEmpty) return null;

    final at = uctTime(start), day = campusDay(at);
    return ClassKey._(
      course: _plain(course),
      kind: classKind(event) ?? '',
      term: termOf(day),
      slot: (weekday: day.weekday, minute: at.hour * 60 + at.minute),
      day: day,
    );
  }

  /// The half of the year that the campus date [day] is in. No semester of UCT
  /// runs over the middle of the year, and in the next one the same class may
  /// be somewhere else.
  static String termOf(DateTime day) => '${day.year}-${day.month < 7 ? 1 : 2}';

  final String course;

  /// As [classKind] names it. Empty when UCT does not say.
  final String kind;
  final String term;
  final ClassSlot slot;

  /// Its campus date.
  final DateTime day;

  bool isLike(ClassKey other) =>
      course == other.course && kind == other.kind && term == other.term;
}

String _plain(String text) =>
    text.trim().replaceAll(RegExp(r'\s+'), ' ').toUpperCase();

/// Where a class is, as the student wrote it down because UCT did not say.
@immutable
class ClassVenue {
  ClassVenue({
    required this.id,
    required String name,
    required this.course,
    required this.kind,
    required this.term,
    required Iterable<ClassSlot> slots,
    this.day,
    Iterable<String> kept = const [],
    Iterable<String> told = const [],
  }) : name = name.trim(),
       slots = Set.unmodifiable(slots),
       kept = Set.unmodifiable(kept),
       told = Set.unmodifiable(told) {
    if (this.name.isEmpty || this.slots.isEmpty) {
      throw const FormatException('A venue needs a name and a class.');
    }
  }

  /// For the class of [key] on every such weekday, or at all [slots]. With
  /// [once] only for that day.
  factory ClassVenue.forClass(
    ClassKey key, {
    required String id,
    required String name,
    Iterable<ClassSlot>? slots,
    bool once = false,
  }) => ClassVenue(
    id: id,
    name: name,
    course: key.course,
    kind: key.kind,
    term: key.term,
    slots: once ? [key.slot] : slots ?? [key.slot],
    day: once ? key.day : null,
  );

  final String id;
  final String name;
  final String course;
  final String kind;
  final String term;

  /// The times it is for. A class that moves to another one is asked about
  /// again.
  final Set<ClassSlot> slots;

  /// The only campus date it is for. Null for every week of [term].
  final DateTime? day;

  /// Venues that UCT gave later, and that the student set aside for this one.
  final Set<String> kept;

  /// Venues that UCT gave later, and that the student has heard about.
  final Set<String> told;

  bool matches(ClassKey key) =>
      course == key.course &&
      kind == key.kind &&
      term == key.term &&
      slots.contains(key.slot) &&
      (day == null || day == key.day);

  bool isLike(ClassVenue other) =>
      course == other.course && kind == other.kind && term == other.term;

  /// Whether it counts although UCT says that the class is in [given].
  bool keepsOver(String given) => kept.contains(_plain(given));

  /// Whether there is nothing left to say about [given], because the student
  /// knows, or because it is the same place.
  bool knowsOf(String given) =>
      told.contains(_plain(given)) || _plain(given) == _plain(name);

  bool isSamePlace(String given) => _plain(given) == _plain(name);

  /// [given] is known by now, and [keep] says which of the two counts. Null
  /// leaves that as it is.
  ClassVenue answered(String given, {bool? keep}) {
    final place = _plain(given);
    return copyWith(
      told: {...told, place},
      kept: switch (keep) {
        true => {...kept, place},
        false => {...kept}..remove(place),
        null => kept,
      },
    );
  }

  /// Null when none of its times are left.
  ClassVenue? without(Set<ClassSlot> others) {
    final rest = slots.difference(others);
    return rest.isEmpty
        ? null
        : rest.length == slots.length
        ? this
        : copyWith(slots: rest);
  }

  ClassVenue copyWith({
    String? id,
    String? name,
    Iterable<ClassSlot>? slots,
    Iterable<String>? kept,
    Iterable<String>? told,
  }) => ClassVenue(
    id: id ?? this.id,
    name: name ?? this.name,
    course: course,
    kind: kind,
    term: term,
    slots: slots ?? this.slots,
    day: day,
    kept: kept ?? this.kept,
    told: told ?? this.told,
  );

  factory ClassVenue.fromJson(Map<String, dynamic> json) {
    final day = json['day'];
    return ClassVenue(
      id: json['id'] as String,
      name: json['name'] as String,
      course: json['course'] as String,
      kind: json['kind'] as String,
      term: json['term'] as String,
      slots: [
        for (final slot in json['slots'] as List)
          _slot((slot as List)[0] as int, slot[1] as int),
      ],
      day: day == null ? null : dayFromKey(day),
      kept: List<String>.from(json['kept'] as List? ?? const []),
      told: List<String>.from(json['told'] as List? ?? const []),
    );
  }

  static ClassSlot _slot(int weekday, int minute) {
    if (weekday < 1 || weekday > 7 || minute < 0 || minute >= 1440) {
      throw const FormatException('Not a time in the week.');
    }
    return (weekday: weekday, minute: minute);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'course': course,
    'kind': kind,
    'term': term,
    'slots': [
      for (final (:weekday, :minute) in slots) [weekday, minute],
    ],
    if (day case final day?) 'day': dayKey(day),
    if (kept.isNotEmpty) 'kept': [...kept],
    if (told.isNotEmpty) 'told': [...told],
  };
}
