import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/documents/public_documents.dart';
import '../../app/campus_store.dart';
import '../../core/calendar_reminders.dart';
import '../../core/campus_clock.dart';
import '../../data/exams/exam_details.dart';
import '../../data/personal/personal_calendar.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../exams/exam_widgets.dart';
import '../personal/personal_detail.dart';
import '../personal/personal_sheets.dart' show UctEvents, undoPersonalChange;
import 'event_span.dart';
import 'find_venue.dart';
import 'schedule_agenda.dart';
import 'venue_sheet.dart';

/// When, where, what, and whether to be reminded.
Future<void> showEventDetail(
  BuildContext context,
  StudentEvent event, {
  CampusStore? store,
  CalendarReminders? reminders,
}) async {
  final page = context;
  await showRidgeSheet<void>(
    context,
    title: eventTitle(event),
    subtitle: eventReference(event),
    builder: (sheet) => _Placed(
      event: event,
      store: store,
      builder: (context, event) => _EventDetail(
        event: event,
        reminders: reminders,
        store: store,
        leave: () {
          Navigator.pop(sheet);
          return page;
        },
      ),
    ),
    footer: _EventActions.any(_Placed.now(event, store), store)
        ? (_) => _Placed(
            event: event,
            store: store,
            builder: (context, event) =>
                _EventActions(event: event, store: store),
          )
        : null,
  );
  // UCT's own venue has been read by now, beside the one it replaces.
  final own = store?.personal.venueOf(event);
  if (own == null || event.givenLocation.isEmpty) return;
  try {
    await store!.personal.answerVenue(own, event.givenLocation);
  } on PersonalSaveException {
    // Then it is said once more.
  }
}

/// [event] with the student's own venue as it is at this moment.
class _Placed extends StatelessWidget {
  const _Placed({
    required this.event,
    required this.store,
    required this.builder,
  });

  final StudentEvent event;
  final CampusStore? store;
  final Widget Function(BuildContext context, StudentEvent event) builder;

  static StudentEvent now(StudentEvent event, CampusStore? store) =>
      store == null || event is OwnEvent
      ? event
      : store.classes.placedEvent(event);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store?.personal ?? const AlwaysStoppedAnimation(0),
    builder: (context, _) => builder(context, now(event, store)),
  );
}

/// The same details beside the agenda, where there is room for both.
class EventPanel extends StatelessWidget {
  const EventPanel({
    super.key,
    required this.event,
    required this.chosen,
    this.store,
    this.reminders,
    this.events,
  });

  /// What UCT lists, for changing an entry of the student's own.
  final UctEvents? events;
  final StudentEvent event;

  /// Opened by the student, rather than shown because it is next.
  final bool chosen;
  final CampusStore? store;
  final CalendarReminders? reminders;

  @override
  Widget build(BuildContext context) {
    final exam = isExam(event);
    final info = exam ? ExamDetails(event) : null;
    final subtitle = info == null ? eventReference(event) : examReference(info);
    final campus = store;
    if ((event, campus) case (final OwnEvent own, final CampusStore campus)) {
      return RidgeCard(
        padding: const EdgeInsets.all(18),
        child: PersonalDetail(id: own.item.id, store: campus, events: events),
      );
    }
    return RidgeCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              info == null
                  ? eventTitle(event)
                  : info.subject.isEmpty
                  ? 'Exam'
                  : info.subject,
              style: context.type.heading,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(subtitle, style: context.type.meta),
          ],
          const SizedBox(height: RidgeSpace.l),
          // A panel has no footer that stays in view, so the way there comes
          // right after the place.
          if (info != null)
            ExamDetailSheet(
              event: event,
              store: store,
              celebrate: chosen,
              action: campus == null || info.venue.isEmpty
                  ? null
                  : RidgeButton(
                      label: 'Find the venue',
                      icon: PhosphorIconsRegular.personSimpleWalk,
                      onPressed: () => findVenue(context, campus, info.venue),
                    ),
            )
          else
            _Placed(
              event: event,
              store: store,
              builder: (context, event) => _EventDetail(
                event: event,
                reminders: reminders,
                store: store,
                action: _EventActions.any(event, store)
                    ? _EventActions(event: event, store: store)
                    : null,
              ),
            ),
        ],
      ),
    );
  }
}

class _EventActions extends StatelessWidget {
  const _EventActions({required this.event, required this.store});

  final StudentEvent event;
  final CampusStore? store;

  static bool _links(String url) => Uri.tryParse(url)?.scheme == 'https';

  static bool any(StudentEvent event, CampusStore? store) =>
      store != null && event.location.isNotEmpty ||
      _links(event.locationUrl) ||
      _links(event.meeting);

  @override
  Widget build(BuildContext context) {
    final campus = store;
    final online = _links(event.meeting);
    final onMap = campus != null && event.location.isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: RidgeSpace.s,
      children: [
        if (online)
          RidgeButton(
            label: 'Join online',
            icon: PhosphorIconsRegular.videoCamera,
            onPressed: () => openLink(context, event.meeting),
          ),
        if (onMap || _links(event.locationUrl))
          RidgeButton(
            label: 'Find the venue',
            icon: PhosphorIconsRegular.personSimpleWalk,
            variant: online ? RidgeButtonStyle.tonal : RidgeButtonStyle.primary,
            onPressed: () => onMap
                ? findVenue(context, campus, event.location)
                : openLink(
                    context,
                    event.locationUrl,
                    title: event.location.isEmpty
                        ? eventTitle(event)
                        : event.location,
                  ),
          ),
      ],
    );
  }
}

class _EventDetail extends StatelessWidget {
  const _EventDetail({
    required this.event,
    required this.reminders,
    required this.store,
    this.action,
    this.leave,
  });

  /// Follows the facts where there is no footer.
  final Widget? action;
  final StudentEvent event;
  final CalendarReminders? reminders;

  /// With it, Ridge can look for the venue itself and keep the student's own.
  final CampusStore? store;

  /// Closes the sheet this is shown in, and gives the context to go on from.
  final BuildContext Function()? leave;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final now = ClockScope.now(context);
    // With a map in Ridge, UCT's own link is a second way to the same place.
    final locationLink =
        store != null &&
            event.location.isNotEmpty &&
            _EventActions._links(event.locationUrl)
        ? event.locationUrl
        : null;
    final start = uctTime(event.start!);
    final length = eventLength(event);
    final paint = c.coursePaint(eventPigment(event));
    final notes = [
      if (event.subtitle != event.courseCode && event.subtitle != event.title)
        event.subtitle,
      // UCT often repeats the kind of class here as a bare code.
      if (event.details.length > 4) event.details,
    ].where((note) => note.trim().isNotEmpty).toList();
    final status = event.allDay
        ? null
        : ridgeCountdown(
            start,
            length == null ? null : uctTime(event.end!),
            now,
          );
    final live =
        ridgeClassPhase(
          start,
          length == null ? null : uctTime(event.end!),
          now,
        ) ==
        RidgeClassPhase.now;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (status != null) ...[
          Text(
            live && status != 'Now' ? 'Now · $status' : status,
            style: context.type.label.copyWith(color: paint.tone),
          ),
          const SizedBox(height: 2),
        ],
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(campusDate(start), style: context.type.lead),
            if (event.allDay)
              Text('All day', style: context.type.meta)
            else if (length != null)
              Text(length, style: context.type.meta),
          ],
        ),
        if (!event.allDay) ...[
          const SizedBox(height: RidgeSpace.m),
          EventSpan(
            start: start,
            end: length == null ? null : uctTime(event.end!),
            now: now,
            paint: paint,
          ),
        ],
        const SizedBox(height: 20),
        _Venue(event: event, store: store, color: paint.tone, leave: leave),
        if (event.teacher.isNotEmpty)
          _Fact(
            icon: PhosphorIconsRegular.chalkboardTeacher,
            color: c.ink2,
            text: event.teacher,
          ),
        for (final note in notes)
          _Fact(
            icon: PhosphorIconsRegular.textAlignLeft,
            color: c.ink2,
            text: note,
          ),
        if (action != null)
          Padding(
            padding: const EdgeInsets.only(
              top: RidgeSpace.xs,
              bottom: RidgeSpace.s,
            ),
            child: action,
          ),
        if (reminders case final reminders?)
          _Reminder(event: event, reminders: reminders),
        if (locationLink case final link?)
          Align(
            alignment: Alignment.centerLeft,
            child: RidgeButton(
              label: 'Open UCT’s venue page',
              icon: switch (Uri.parse(link)) {
                final uri when linkLeaves(uri) =>
                  PhosphorIconsRegular.arrowUpRight,
                final uri when PublicDocuments.has(uri) =>
                  PhosphorIconsRegular.fileText,
                _ => PhosphorIconsRegular.globeSimple,
              },
              variant: RidgeButtonStyle.quiet,
              small: true,
              onPressed: () => openLink(context, link, title: event.location),
            ),
          ),
        if (_abridged(event))
          Text(
            'UCT calls it ${event.title}',
            style: context.type.meta.copyWith(color: c.ink3),
          ),
      ],
    );
  }
}

/// Where it is, and whose word that is. A class that UCT gives no venue for
/// takes one from the student, and both show when UCT gives one after all.
class _Venue extends StatelessWidget {
  const _Venue({
    required this.event,
    required this.store,
    required this.color,
    this.leave,
  });

  final StudentEvent event;
  final CampusStore? store;
  final Color color;
  final BuildContext Function()? leave;

  Future<void> _write(BuildContext context) async {
    final result = await showVenueSheet(context, store!, event);
    if (result == null || !context.mounted) return;

    // A sheet would cover the way back.
    final host = leave?.call() ?? context;
    if (!host.mounted) return;
    showRidgeToast(
      host,
      result.said,
      action: 'Undo',
      onAction: () => undoPersonalChange(host, result.change),
    );
  }

  Future<void> _answer(
    BuildContext context,
    ClassVenue own, {
    bool? keep,
  }) async {
    try {
      await store!.personal.answerVenue(own, event.givenLocation, keep: keep);
    } on PersonalSaveException catch (error) {
      if (context.mounted) showRidgeToast(context, error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final given = event.givenLocation;
    final own = store?.personal.venueOf(event);
    if (event.location.isEmpty) {
      return store == null || !takesOwnVenue(event)
          ? _Fact(
              icon: PhosphorIconsFill.mapPin,
              color: c.ink3,
              text: 'No venue listed',
            )
          : _Setting(
              icon: PhosphorIconsRegular.mapPin,
              color: c.ink2,
              text: 'No venue listed',
              action: 'Add venue',
              onTap: () => _write(context),
            );
    }

    final fact = _Fact(
      icon: PhosphorIconsFill.mapPin,
      color: color,
      text: event.location,
      strong: true,
    );
    if (own == null || given.isNotEmpty && own.isSamePlace(given)) return fact;

    return Padding(
      padding: const EdgeInsets.only(bottom: RidgeSpace.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (event.hasOwnVenue)
            _Setting(
              icon: PhosphorIconsFill.mapPin,
              color: color,
              text: own.name,
              detail: 'You added this',
              strong: true,
              action: 'Change',
              onTap: () => _write(context),
            )
          else
            fact,
          if (event.hasOwnVenue && given.isNotEmpty)
            _Setting(
              text: 'UCT says $given',
              action: 'Use UCT’s',
              onTap: () => _answer(context, own, keep: false),
            )
          else if (given.isNotEmpty && own.knowsOf(given))
            _Setting(
              text: 'You added ${own.name}',
              action: 'Use mine',
              onTap: () => _answer(context, own, keep: true),
            )
          else if (given.isNotEmpty)
            RidgeNote(
              'UCT now says $given. You added ${own.name}.',
              action: 'Keep mine',
              onAction: () => _answer(context, own, keep: true),
              onDismiss: () => _answer(context, own),
            ),
        ],
      ),
    );
  }
}

/// A fact that can be changed, with the word that does it.
class _Setting extends StatelessWidget {
  const _Setting({
    this.icon,
    this.color,
    required this.text,
    required this.action,
    required this.onTap,
    this.detail,
    this.strong = false,
  });

  final IconData? icon;
  final Color? color;
  final String text;
  final String? detail;
  final String action;
  final bool strong;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => RidgePress(
    depth: .985,
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          if (icon case final icon?)
            Icon(icon, size: 19, color: color)
          else
            const SizedBox(width: 19),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: strong
                      ? context.type.lead
                      : icon == null
                      ? context.type.meta
                      : context.type.body,
                ),
                if (detail case final detail?)
                  Text(detail, style: context.type.meta),
              ],
            ),
          ),
          const SizedBox(width: RidgeSpace.m),
          Text(
            action,
            style: context.type.label.copyWith(color: context.rc.link),
          ),
        ],
      ),
    ),
  );
}

class _Fact extends StatelessWidget {
  const _Fact({
    required this.icon,
    required this.color,
    required this.text,
    this.strong = false,
  });

  final IconData icon;
  final Color color;
  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: RidgeSpace.m),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 19, color: color),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            text,
            style: strong ? context.type.lead : context.type.body,
          ),
        ),
      ],
    ),
  );
}

/// UCT reminders are set for a whole calendar, so the row says which one.
class _Reminder extends StatelessWidget {
  const _Reminder({required this.event, required this.reminders});

  final StudentEvent event;
  final CalendarReminders reminders;

  Future<void> _choose(BuildContext context) async {
    final current = reminders.settings[event.calendar] ?? -1;
    final lead = await showRidgeSheet<int>(
      context,
      title: 'Remind me',
      subtitle: 'For everything in ${event.calendar}',
      builder: (context) => Column(
        children: [
          for (final entry in reminderLeadTimes.entries)
            Semantics(
              container: true,
              selected: entry.key == current,
              child: RidgePress(
                haptic: true,
                depth: .985,
                onTap: () => Navigator.pop(context, entry.key),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 50),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(entry.value, style: context.type.body),
                      ),
                      if (entry.key == current)
                        Icon(
                          PhosphorIconsBold.check,
                          size: 17,
                          color: context.rc.link,
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    if (lead != null && lead != current) {
      await reminders.setLead(event.calendar, lead);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: reminders,
    builder: (context, _) {
      final lead = reminders.settings[event.calendar] ?? -1;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Setting(
            icon: lead < 0 ? PhosphorIconsRegular.bell : PhosphorIconsFill.bell,
            color: lead < 0 ? context.rc.ink2 : context.rc.link,
            text: lead < 0
                ? 'No reminder'
                : reminderLeadTimes[lead] ?? '$lead minutes before',
            action: lead < 0 ? 'Add' : 'Change',
            onTap: () => _choose(context),
          ),
          if (reminders.error case final error?)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: RidgeNote(error, tone: RidgeTone.caution),
            ),
        ],
      );
    },
  );
}

/// Whether UCT's title says more than the code and the kind that Ridge shows.
bool _abridged(StudentEvent event) =>
    !isExam(event) &&
    eventTitle(event) != event.title &&
    event.title
        .replaceFirst(RegExp(r'/[A-Za-z]+\s*$'), '')
        .replaceFirst(event.courseCode, '')
        .contains(RegExp('[A-Za-z0-9]'));
