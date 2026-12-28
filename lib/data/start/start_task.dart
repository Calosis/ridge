import 'start_who.dart';

/// What there is to do between the end of one year and the first lecture of
/// the next. The names are saved on phones, so they stay.
///
/// The order is the one in which the tasks depend on each other. Dates that UCT
/// gives come before it.
enum StartTask {
  account,
  preRegister,
  fees,
  arrive,
  orientation,
  register,
  card,
  wifi,
  parking,
  lectures;

  /// Something that takes place whether or not a student does anything. Once
  /// it is over it isn't next any more.
  bool get isEvent => this == orientation || this == lectures;

  /// Whether [who] has to think of it at all. Orientation for postgraduates is
  /// something few faculties have, so [orientation] says whether theirs does.
  bool isFor(StartWho who, {bool orientation = false}) => switch (this) {
    account || wifi => who.isNew,
    preRegister => who.international,
    StartTask.orientation => who.isNew && (!who.postgraduate || orientation),
    // They have one, and UCT asks nothing about it at the start of a year.
    card => who.isNew,
    fees || register || lectures => true,
    // UCT lets no first-year park on campus.
    arrive => who.isFirstYear,
    parking => !who.isFirstYear,
  };
}
