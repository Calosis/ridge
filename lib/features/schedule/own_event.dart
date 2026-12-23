import '../../data/personal/personal_calendar.dart';
import '../../data/portal/student_models.dart';

/// An entry of the student's own, among the events that UCT lists.
class OwnEvent extends StudentEvent {
  OwnEvent(this.item, {required DateTime shownOn})
    : carriedOver = item.day.isBefore(shownOn),
      super.fromJson(const {}, calendar: '');

  final PersonalOccurrence item;

  /// Began the evening before, as a night shift does. It stands at the top of
  /// the day like something that lasts all day.
  final bool carriedOver;

  @override
  String get title => item.title;

  @override
  String get location => item.place;

  @override
  String get courseCode => item.courseCode;

  @override
  DateTime get start => item.start;

  @override
  DateTime get end => item.end;

  @override
  bool get allDay => item.allDay || carriedOver;
}
