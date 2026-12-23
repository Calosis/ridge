import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/campus_info/campus_events.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/personal/personal_calendar.dart';
import '../../ui/ridge_components.dart';
import '../personal/personal_sheets.dart';

/// One date of an event, as it goes into the student's own calendar.
@immutable
class EventSlot {
  const EventSlot(this.event, this.session, {this.place = ''});

  /// When the event's page could not be read, and only its days are known.
  EventSlot.ofEvent(this.event)
    : place = event.place,
      session = EventSession(
        first: event.first,
        last: event.last,
        hours: event.start == null || event.end == null
            ? null
            : (
                from: event.start!.difference(event.first).inMinutes,
                to: event.end!.difference(event.first).inMinutes,
              ),
      );

  final CampusEvent event;
  final EventSession session;
  final String place;

  /// Finds the entry again after the student has renamed or moved it.
  String get _link =>
      'campus_info:${event.page}#${session.first.toIso8601String()}'
      '/${session.hours?.from ?? ''}';

  PersonalEntry? entryIn(PersonalCalendar calendar) =>
      calendar.entries.where((entry) => entry.link == _link).firstOrNull;

  /// A course of up to a week is on every day of it. A longer one names only
  /// its first and last day, so only the first goes into the calendar.
  bool get _daily {
    final days = session.last.difference(session.first).inDays;
    return days > 0 && days < 7;
  }

  bool get firstDayOnly => session.last != session.first && !_daily;

  bool isOver(DateTime now) {
    final to = session.first == session.last ? session.hours?.to : null;
    return !now.isBefore(session.last.add(Duration(minutes: to ?? 24 * 60)));
  }

  /// Whether there is still a day to put into the calendar at [now].
  bool isAhead(DateTime now) =>
      !isOver(now) && (!firstDayOnly || daysFrom(now, session.first) >= 0);

  PersonalEntry _entry(PersonalCalendar calendar) => PersonalEntry(
    id: calendar.newId(),
    title: event.title,
    day: session.first,
    from: session.hours?.from,
    to: session.hours?.to,
    place: place,
    note: '${event.page}',
    link: _link,
    repeat: _daily
        ? WeeklyRepeat(
            weekdays: const [1, 2, 3, 4, 5, 6, 7],
            until: session.last,
          )
        : null,
  );

  /// Adds it, or opens it when it is already there.
  Future<void> addOrOpen(BuildContext context, CampusStore store) async {
    final calendar = store.personal;
    if (entryIn(calendar) case final entry?) {
      await openPersonalItem(context, store, entry.id);
      return;
    }
    try {
      final change = await calendar.saveEntry(_entry(calendar));
      if (!context.mounted) return;
      showRidgeToast(
        context,
        firstDayOnly
            ? 'First day added to your calendar'
            : 'Added to your calendar',
        icon: PhosphorIconsRegular.calendarCheck,
        action: 'Undo',
        onAction: change.undo,
      );
    } on PersonalSaveException catch (failure) {
      if (!context.mounted) return;
      showRidgeToast(
        context,
        failure.message,
        icon: PhosphorIconsRegular.warningCircle,
      );
    }
  }
}
