import 'package:flutter/foundation.dart';

import '../../data/portal/student_models.dart';
import 'schedule_agenda.dart';

/// Takes the schedule to a day from somewhere else, such as Today or a
/// home-screen widget. A day asked for before the page exists waits for it.
class ScheduleLink extends ChangeNotifier {
  ({DateTime day, String? id})? _target;

  /// Shows a campus date and, once the day has loaded, opens the event that
  /// [id] stands for. See [isLinkedBy].
  void show(DateTime day, {String? id}) {
    _target = (day: dateOnly(day), id: id);
    notifyListeners();
  }

  /// Hands over what was asked for, once.
  ({DateTime day, String? id})? take() {
    final target = _target;
    _target = null;
    return target;
  }
}

/// Whether a link's id means [event]: its [eventId], or `at-` and its start in
/// milliseconds for UCT's events, so that links need not carry a title.
bool isLinkedBy(StudentEvent event, String id) =>
    id == eventId(event) ||
    event is! OwnEvent && id == 'at-${event.start?.millisecondsSinceEpoch}';
