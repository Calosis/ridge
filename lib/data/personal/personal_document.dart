import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'class_venue.dart';
import 'personal_models.dart';

/// Everything one student, or one visitor, wrote down. This is what is saved.
@immutable
class PersonalDocument {
  const PersonalDocument({
    this.entries = const {},
    this.tasks = const {},
    this.venues = const {},
  });

  /// By id, in the order they were added.
  final Map<String, PersonalEntry> entries;
  final Map<String, PersonalTask> tasks;

  /// Where classes are that UCT gives no venue for.
  final Map<String, ClassVenue> venues;

  static const version = 1;

  bool get isEmpty => entries.isEmpty && tasks.isEmpty && venues.isEmpty;

  /// What is given replaces what has its id. Null takes it away.
  PersonalDocument change({
    Map<String, PersonalEntry?> entries = const {},
    Map<String, PersonalTask?> tasks = const {},
    Map<String, ClassVenue?> venues = const {},
  }) => PersonalDocument(
    entries: _merged(this.entries, entries),
    tasks: _merged(this.tasks, tasks),
    // The same map tells the timetable that nothing changed for it.
    venues: venues.isEmpty ? this.venues : _merged(this.venues, venues),
  );

  static Map<String, T> _merged<T extends Object>(
    Map<String, T> before,
    Map<String, T?> changes,
  ) => {
    for (final MapEntry(:key, :value) in {...before, ...changes}.entries)
      key: ?value,
  };

  String encode() => jsonEncode({
    'version': version,
    // Dates and times in here are what the clocks in South Africa show.
    'zone': 'Africa/Johannesburg',
    'entries': [for (final entry in entries.values) entry.toJson()],
    'tasks': [for (final task in tasks.values) task.toJson()],
    if (venues.isNotEmpty)
      'venues': [for (final venue in venues.values) venue.toJson()],
  });

  /// Reads what [encode] wrote, also in an earlier version of Ridge. Throws a
  /// [FormatException] when [source] is not such a document at all.
  ///
  /// `unread` counts the items that could not be understood. The others are
  /// still good.
  static ({PersonalDocument document, int unread, bool newer}) decode(
    String source,
  ) {
    final data = jsonDecode(source);
    if (data is! Map || data['version'] is! int) {
      throw const FormatException('Not a personal calendar.');
    }
    if (data['version'] as int > version) {
      return (document: const PersonalDocument(), unread: 0, newer: true);
    }

    var unread = 0;
    Map<String, T> items<T>(
      Object? list,
      T Function(Map<String, dynamic>) read,
      String Function(T) id,
    ) {
      if (list == null) return {};
      if (list is! List) throw const FormatException('Not a list of items.');

      final result = <String, T>{};
      for (final value in list) {
        try {
          final item = read(Map<String, dynamic>.from(value as Map));
          result[id(item)] = item;
        } on FormatException {
          unread++;
        } on TypeError {
          // A field is missing, or holds something else than it should.
          unread++;
        }
      }
      return result;
    }

    final entries = items(
      data['entries'],
      PersonalEntry.fromJson,
      (entry) => entry.id,
    );
    final tasks = items(
      data['tasks'],
      PersonalTask.fromJson,
      (task) => task.id,
    );
    final venues = items(
      data['venues'],
      ClassVenue.fromJson,
      (venue) => venue.id,
    );
    return (
      document: PersonalDocument(
        entries: entries,
        tasks: tasks,
        venues: venues,
      ),
      unread: unread,
      newer: false,
    );
  }
}
