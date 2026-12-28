import 'package:flutter/foundation.dart';

import '../live/official_pages.dart';
import 'registration_page.dart';

/// The faculties, each with the page on which it says how it registers.
enum StartFaculty {
  commerce('Commerce', OfficialPage.registrationCommerce),
  engineering(
    'Engineering & the Built Environment',
    OfficialPage.registrationEngineering,
    short: 'EBE',
  ),
  health('Health Sciences', OfficialPage.registrationHealth),
  humanities('Humanities', OfficialPage.registrationHumanities),
  law('Law', OfficialPage.registrationLaw),
  science('Science', OfficialPage.registrationScience);

  const StartFaculty(this.name, this.page, {this.short});

  final String name;

  /// Where the name is too long.
  final String? short;
  final OfficialPage page;

  /// The one of a saved id.
  static StartFaculty? byId(Object? id) =>
      values.where((faculty) => faculty.id == id).firstOrNull;

  String get id => EnumName(this).name;
}

/// Who a student is this year, as far as the start of it depends on that. They
/// say it once.
@immutable
class StartWho {
  const StartWho({
    required this.isNew,
    required this.faculty,
    this.postgraduate = false,
    this.international = false,
  });

  final bool isNew;
  final StartFaculty faculty;
  final bool postgraduate;
  final bool international;

  RegistrationPart get part => postgraduate
      ? RegistrationPart.postgraduates
      : isNew
      ? RegistrationPart.firstYears
      : RegistrationPart.returning;

  bool get isFirstYear => part == RegistrationPart.firstYears;

  /// "First year", "Coming back", "New postgraduate".
  String get cohort => switch ((isNew, postgraduate)) {
    (true, false) => 'First year',
    (false, false) => 'Coming back',
    (true, true) => 'New postgraduate',
    (false, true) => 'Postgraduate',
  };

  /// "First year · Science".
  String get words => '$cohort · ${faculty.short ?? faculty.name}';

  StartWho copyWith({
    bool? isNew,
    StartFaculty? faculty,
    bool? postgraduate,
    bool? international,
  }) => StartWho(
    isNew: isNew ?? this.isNew,
    faculty: faculty ?? this.faculty,
    postgraduate: postgraduate ?? this.postgraduate,
    international: international ?? this.international,
  );

  Map<String, Object?> toJson() => {
    'new': isNew,
    'faculty': faculty.id,
    'postgraduate': postgraduate,
    'international': international,
  };

  static StartWho? fromJson(Object? json) {
    if (json is! Map) return null;
    final faculty = StartFaculty.byId(json['faculty']);
    final isNew = json['new'];
    if (faculty == null || isNew is! bool) return null;
    return StartWho(
      isNew: isNew,
      faculty: faculty,
      postgraduate: json['postgraduate'] == true,
      international: json['international'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StartWho &&
      other.isNew == isNew &&
      other.faculty == faculty &&
      other.postgraduate == postgraduate &&
      other.international == international;

  @override
  int get hashCode => Object.hash(isNew, faculty, postgraduate, international);
}
