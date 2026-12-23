import '../../data/portal/student_models.dart' show portalDate, scalar;

/// Something with a time, as a home-screen widget may know it: a title, times,
/// a place and a course code. Notes, marks, seats and messages stay out.
///
/// Times are instants. Everything a widget shows is worked out from them in
/// South African time, whatever the phone is set to.
class WidgetEvent {
  const WidgetEvent({
    required this.title,
    required this.start,
    this.end,
    this.allDay = false,
    this.detail = '',
    this.place = '',
    this.code = '',
    this.name = '',
    this.hue = '',
    this.exam = false,
    this.id,
  });

  final String title;
  final DateTime start;

  /// Null when no finish time is known. A widget then shows none.
  final DateTime? end;
  final bool allDay;

  /// What kind of thing it is, such as "Lecture".
  final String detail;
  final String place;
  final String code;

  /// What the course is called, once somebody has published that. It leads
  /// where there is room for it, as on Today and in Schedule.
  final String name;

  /// The colour the student sees for an entry of their own.
  final String hue;
  final bool exam;

  /// Set on the student's own entries, which can be opened by it.
  final String? id;

  /// When it stops counting. The same guess for an unknown finish as Today's.
  DateTime get over => end ?? start.add(const Duration(minutes: 45));

  WidgetEvent named(String? name) => name == null || name == this.name
      ? this
      : WidgetEvent(
          title: title,
          start: start,
          end: end,
          allDay: allDay,
          detail: detail,
          place: place,
          code: code,
          name: name,
          hue: hue,
          exam: exam,
          id: id,
        );

  Map<String, dynamic> toJson() => {
    'title': title,
    'start': start.millisecondsSinceEpoch,
    if (end != null) 'end': end!.millisecondsSinceEpoch,
    if (allDay) 'allDay': true,
    if (detail.isNotEmpty) 'detail': detail,
    if (place.isNotEmpty) 'place': place,
    if (code.isNotEmpty) 'code': code,
    if (name.isNotEmpty) 'name': name,
    if (hue.isNotEmpty) 'hue': hue,
    if (exam) 'exam': true,
    'id': ?id,
  };
}

/// Work with a deadline: an activity from Amathuba, or the student's own task.
class WidgetWork {
  const WidgetWork({
    required this.id,
    required this.title,
    required this.due,
    this.course = '',
    this.own = false,
    this.wholeDay = false,
  });

  factory WidgetWork.fromJson(Map<String, dynamic> json) => WidgetWork(
    id: scalar(json['id']),
    title: scalar(json['title']),
    due: portalDate(json['due'])!,
    course: scalar(json['course']),
    own: json['own'] == true,
    wholeDay: json['wholeDay'] == true,
  );

  final String id;
  final String title;
  final DateTime due;

  /// The course code, or the name of a site that has none.
  final String course;

  /// The student's own task, not something Amathuba knows about.
  final bool own;

  /// Due on a day, without a time. [due] is then the end of that day.
  final bool wholeDay;

  /// What its pigment is chosen by, the same as on every screen.
  String get seed => course.isEmpty ? title : course;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'due': due.millisecondsSinceEpoch,
    if (course.isNotEmpty) 'course': course,
    if (own) 'own': true,
    if (wholeDay) 'wholeDay': true,
  };
}

/// What the widgets know about one student.
///
/// Classes and exams are read again from their own saved copies whenever Ridge
/// starts. Only the deadlines and course names are kept in the widget file.
class WidgetFacts {
  const WidgetFacts({
    this.owner,
    this.lapsed = false,
    this.classes,
    this.classesAt,
    this.classesUntil,
    this.partial = false,
    this.exams = const [],
    this.work,
    this.workAt,
    this.names = const {},
  });

  factory WidgetFacts.fromJson(Map<String, dynamic> json) => WidgetFacts(
    owner: json['owner'] as String?,
    work: json['work'] == null
        ? null
        : [
            for (final item in json['work'] as List)
              WidgetWork.fromJson(Map<String, dynamic>.from(item as Map)),
          ],
    workAt: portalDate(json['workAt']),
    names: Map<String, String>.from(json['names'] as Map? ?? const {}),
  );

  /// Which account this came from, as a salted hash. Null for a visitor.
  final String? owner;

  /// UCT has ended the session, so Ridge hides the classes until the student
  /// signs in again.
  final bool lapsed;

  /// Null while they have never been loaded.
  final List<WidgetEvent>? classes;
  final DateTime? classesAt;

  /// The instant up to which UCT was asked.
  final DateTime? classesUntil;

  /// Some of the student's calendars are missing.
  final bool partial;
  final List<WidgetEvent> exams;

  /// Null while Amathuba has never been read. Completed work and work without
  /// a due date are left out. What was already late at [workAt] stays in.
  final List<WidgetWork>? work;
  final DateTime? workAt;

  /// What courses are called, by code. Kept because names are only known again
  /// some time after a start.
  final Map<String, String> names;

  /// These facts with the timetable as it is now, and every name in place.
  WidgetFacts withDay({
    required bool lapsed,
    required List<WidgetEvent>? classes,
    required DateTime? classesAt,
    required DateTime? classesUntil,
    required bool partial,
    required List<WidgetEvent> exams,
    required String? Function(String code) nameOf,
  }) {
    final names = {
      for (final event in [...?classes, ...exams])
        event.code: ?nameOf(event.code) ?? this.names[event.code],
    };
    WidgetEvent named(WidgetEvent event) => event.named(names[event.code]);
    return WidgetFacts(
      owner: owner,
      lapsed: lapsed,
      classes: classes?.map(named).toList(),
      classesAt: classesAt,
      classesUntil: classesUntil,
      partial: partial,
      exams: exams.map(named).toList(),
      work: work,
      workAt: workAt,
      // Nothing is loaded yet, or not any more: keep what was known.
      names: names.isEmpty ? this.names : names,
    );
  }

  WidgetFacts withWork(List<WidgetWork>? work, DateTime? at) => WidgetFacts(
    owner: owner,
    lapsed: lapsed,
    classes: classes,
    classesAt: classesAt,
    classesUntil: classesUntil,
    partial: partial,
    exams: exams,
    work: work,
    workAt: at,
    names: names,
  );

  Map<String, dynamic> toJson() => {
    'owner': owner,
    if (work case final work?) ...{
      'work': [for (final item in work) item.toJson()],
      'workAt': workAt?.millisecondsSinceEpoch,
    },
    if (names.isNotEmpty) 'names': names,
  };
}
