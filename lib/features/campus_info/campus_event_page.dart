import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/documents/public_documents.dart';
import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus_info/campus_events.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/live/live.dart';
import '../../data/practical/guide_contacts.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_skeleton.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_viewer.dart';
import '../campus/campus_explorer.dart';
import '../campus/live_campus_page.dart';
import '../practical/guide_offices.dart';
import '../practical/guide_text.dart';
import '../services/service_navigation.dart';
import 'event_calendar.dart';
import 'event_line.dart';
import 'uct_text.dart';

/// One event: when, where, what it is about, and into the student's calendar.
class CampusEventPage extends StatelessWidget {
  const CampusEventPage({super.key, required this.store, required this.event});

  final CampusStore store;
  final CampusEvent event;

  @override
  Widget build(BuildContext context) {
    // The libraries' list has said everything, and a page outside UCT is not
    // one that Ridge can read.
    if (event.byLibraries || !event.readable) {
      return _page(context, null, const LiveWaiting(), store.live.events);
    }
    final feed = store.live.feed(eventSource(event));
    return LiveBuilder(
      feed: feed,
      builder: (context, state) => _page(context, feed, state, null),
    );
  }

  Widget _page(
    BuildContext context,
    LiveFeed<EventDetails>? feed,
    LiveState<EventDetails> state,
    LiveFeed<EventList>? list,
  ) {
    final now = ClockScope.now(context);
    final paint = context.rc.paint(RidgeHue.protea);
    final details = state.valueOrNull;
    final place = details?.place ?? event.place;
    final slots = details == null || details.sessions.isEmpty
        ? [EventSlot.ofEvent(event)]
        : [
            for (final session in details.sessions)
              EventSlot(event, session, place: place),
          ];
    final ahead = [
      for (final slot in slots)
        if (slot.isAhead(now)) slot,
    ];
    final next = ahead.firstOrNull ?? slots.last;
    return RidgePage(
      title: event.title,
      longTitle: true,
      paint: paint,
      onRefresh: feed == null ? null : () => refreshLive(context, [feed]),
      bottomBar: ahead.length == 1
          ? RidgeActionBar(
              child: _AddButton(store: store, slot: ahead.single),
            )
          : null,
      children: [
        const SizedBox(height: RidgeSpace.s),
        _Ticket(
          slot: next,
          now: now,
          place: place,
          isOver: slots.every((slot) => slot.isOver(now)),
          span: next.session.last == event.last
              ? event.span(details)
              : EventSpan.lasts,
          practical: details?.practical ?? const [],
          store: store,
          actions: [
            for (final link in details?.links ?? const <LiveSpan>[])
              if (link.link case final address?)
                (
                  label: link.text,
                  leaves: guideLinkLeaves(address),
                  open: () =>
                      openGuideLink(context, store, address, title: link.text),
                ),
            if (feed == null)
              (
                label: event.byLibraries
                    ? 'Book on the libraries’ page'
                    : 'Open the event’s page',
                leaves: serviceLinkLeaves('${event.page}'),
                open: () => openServiceLink(
                  context,
                  store,
                  '${event.page}',
                  title: event.title,
                ),
              ),
          ],
        ),
        if (ahead.length > 1) ...[
          const RidgeSection('Dates'),
          RidgeGroup(
            inset: RidgeSpace.l,
            children: [
              for (final slot in ahead)
                _SlotRow(store: store, slot: slot, now: now),
            ],
          ),
        ],
        const SizedBox(height: RidgeSpace.m),
        if (details == null && event.summary.isNotEmpty)
          RidgeReading(title: 'About', child: RidgeProse(event.summary)),
        if (feed != null && state is LiveWaiting) ...[
          const SizedBox(height: RidgeSpace.m),
          const RidgeLoadingCards(),
        ],
        if (details != null) ..._details(details, paint),
        if (feed != null) LiveMissingNote(feed, what: 'The event’s details'),
        const SizedBox(height: RidgeSpace.s),
        LiveSourceLine(
          feed ?? (event.byLibraries ? store.live.libraryEvents : list!),
        ),
      ],
    );
  }

  List<Widget> _details(EventDetails details, RidgePaint paint) {
    final organisers = mergeOffices([
      for (final office in guideContacts(details.contact))
        (office: office, publisher: 'The organisers'),
    ]);
    return [
      if (details.text.isNotEmpty)
        UctText(details.text, title: 'About', store: store, paint: paint),
      if (details.image ?? event.image case final image?)
        _Poster(image, title: event.title),
      if (organisers.isNotEmpty)
        GuideOffices(organisers, store: store)
      else if (details.contact.isNotEmpty) ...[
        const SizedBox(height: RidgeSpace.m),
        UctText(
          details.contact,
          title: 'Questions',
          store: store,
          paint: paint,
        ),
      ],
    ];
  }
}

typedef _Action = ({String label, bool leaves, VoidCallback open});

/// "Applications close: Friday 4 December 2026." Null for anything longer or
/// less certain, which stays the sentence it is.
({String label, String value})? _factIn(LiveBlock block) {
  if (block is! LiveText || block.spans.any((span) => span.link != null)) {
    return null;
  }
  final match = RegExp(r'^([A-Z][A-Za-z ]{2,28}): ?(\S[^\n]{1,60})$')
      .firstMatch(block.text.trim());
  if (match == null) return null;
  return (
    label: match[1]!.trim(),
    value: match[2]!.trim().replaceFirst(RegExp(r'\.$'), ''),
  );
}

/// When, where, what it asks of you and the way in, like the ticket for it.
class _Ticket extends StatelessWidget {
  const _Ticket({
    required this.slot,
    required this.now,
    required this.place,
    required this.isOver,
    required this.span,
    required this.practical,
    required this.actions,
    required this.store,
  });

  final EventSlot slot;
  final DateTime now;
  final String place;
  final bool isOver;

  /// What lies between the first and the last day of [slot].
  final EventSpan span;

  /// Prices, closing dates and the like, as UCT words them.
  final List<LiveSection> practical;
  final List<_Action> actions;
  final CampusStore store;

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(RidgeSpace.l),
          child: _when(context),
        ),
        if (place.isNotEmpty) _place(context),
        if (practical.isNotEmpty || actions.isNotEmpty) ...[
          const _TearLine(),
          Padding(
            padding: const EdgeInsets.all(RidgeSpace.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: RidgeSpace.m,
              children: [
                for (final section in practical)
                  ..._practical(context, section),
                for (final action in actions)
                  RidgeButton(
                    label: action.label,
                    icon: action.leaves
                        ? PhosphorIconsRegular.arrowUpRight
                        : PhosphorIconsRegular.globeSimple,
                    variant: RidgeButtonStyle.tonal,
                    expand: true,
                    onPressed: action.open,
                  ),
              ],
            ),
          ),
        ],
      ],
    ),
  );

  Widget _when(BuildContext context) {
    final session = slot.session;
    final several = session.first != session.last;
    final running = !isOver && several && daysFrom(now, session.first) < 0;
    return MergeSemantics(
      child: Row(
        children: [
          DefaultTextStyle.merge(
            style: TextStyle(color: context.rc.protea),
            child: EventDate(running ? session.last : session.first),
          ),
          const SizedBox(width: RidgeSpace.xl),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isOver
                      ? 'This event is over'
                      : running
                      ? switch (span) {
                          EventSpan.lasts => 'Already running, until this day',
                          EventSpan.repeats => 'The last time',
                          EventSpan.unclear => 'The last day',
                        }
                      : several && span == EventSpan.lasts
                      ? rangeWords(session.first, session.last, now)
                      : eventDay(session.first, now),
                  style: context.type.lead,
                ),
                if (several && !running && !isOver && span != EventSpan.lasts)
                  Text(
                    '${span == EventSpan.repeats ? 'Repeats until' : 'Last day'} '
                    '${dateName(session.last, now)}',
                    style: context.type.body,
                  ),
                if (sessionTime(session) case final time when time.isNotEmpty)
                  Text(time, style: context.type.body),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Leads to the map when it names exactly one building there.
  Widget _place(BuildContext context) {
    final c = context.rc;
    final explorer = CampusExplorer(store.content);
    final building = [
      for (final part in place.split(',')) ?explorer.matchVenue(part.trim()),
    ].firstOrNull;
    final line = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.fromLTRB(
        RidgeSpace.l,
        0,
        RidgeSpace.l,
        RidgeSpace.l,
      ),
      child: Row(
        children: [
          Icon(PhosphorIconsRegular.mapPin, size: 20, color: c.ink2),
          const SizedBox(width: RidgeSpace.m),
          Expanded(child: Text(place, style: context.type.body)),
          if (building != null)
            Icon(PhosphorIconsRegular.caretRight, size: 16, color: c.ink3),
        ],
      ),
    );
    if (building == null) return line;
    return RidgePress(
      onTap: () => ridgePush<void>(
        context,
        LiveCampusPage(store: store, initialPosition: building.id),
      ),
      label: '$place. Show on the map',
      depth: .985,
      child: line,
    );
  }

  Iterable<Widget> _practical(BuildContext context, LiveSection section) sync* {
    if (section.heading.isNotEmpty) {
      yield Text(section.heading, style: context.type.label);
    }
    for (final block in section.blocks) {
      if (_factIn(block) case (:final label, :final value)) {
        yield MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: context.type.meta),
              Text(value, style: context.type.lead),
            ],
          ),
        );
      } else if (block case LiveText(:final spans, notice: false)) {
        yield GuideText(spans, store: store);
      } else {
        yield GuideSections(
          [
            LiveSection(heading: '', level: 0, blocks: [block]),
          ],
          store: store,
          paint: context.rc.paint(RidgeHue.protea),
          onSurface: true,
        );
      }
    }
  }
}

/// Where a ticket tears.
class _TearLine extends StatelessWidget {
  const _TearLine();

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _TearPainter(context.rc.line),
    size: const Size(double.infinity, 3),
  );
}

class _TearPainter extends CustomPainter {
  const _TearPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final y = size.height / 2;
    for (var x = 8.0; x < size.width - 6; x += 9) {
      canvas.drawLine(Offset(x, y), Offset(x + 3, y), paint);
    }
  }

  @override
  bool shouldRepaint(_TearPainter old) => old.color != color;
}

/// "17:30 to 19:00", or UCT's own words such as "All day".
String sessionTime(EventSession session) => switch (session.hours) {
  final hours? => spanWords(hours),
  null => session.time,
};

class _SlotRow extends StatelessWidget {
  const _SlotRow({required this.store, required this.slot, required this.now});

  final CampusStore store;
  final EventSlot slot;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final session = slot.session;
    final name = session.first == session.last
        ? dayName(session.first, now)
        : rangeWords(session.first, session.last, now);
    return ListenableBuilder(
      listenable: store.personal,
      builder: (context, _) {
        final added = slot.entryIn(store.personal) != null;
        return RidgeRow(
          title: name,
          subtitle: sessionTime(session),
          trailing: RidgeRoundButton(
            icon: added
                ? PhosphorIconsFill.calendarCheck
                : PhosphorIconsRegular.calendarPlus,
            label: added
                ? 'Open $name in your calendar'
                : 'Add $name to my calendar',
            background: context.rc.neutralFill,
            onTap: () => slot.addOrOpen(context, store),
          ),
        );
      },
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.store, required this.slot});

  final CampusStore store;
  final EventSlot slot;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store.personal,
    builder: (context, _) {
      final added = slot.entryIn(store.personal) != null;
      return RidgeButton(
        label: added ? 'Open in my calendar' : 'Add to my calendar',
        icon: added
            ? PhosphorIconsRegular.calendarCheck
            : PhosphorIconsRegular.calendarPlus,
        variant: added ? RidgeButtonStyle.tonal : RidgeButtonStyle.primary,
        expand: true,
        onPressed: () => slot.addOrOpen(context, store),
      );
    },
  );
}

/// The organisers' own picture, often a poster: whole, and larger on a tap.
/// Takes no room when it cannot be loaded.
class _Poster extends StatelessWidget {
  const _Poster(this.address, {required this.title});

  final Uri address;
  final String title;

  @override
  Widget build(BuildContext context) => Image.network(
    '$address',
    excludeFromSemantics: true,
    fit: BoxFit.fitWidth,
    cacheWidth: (480 * MediaQuery.devicePixelRatioOf(context))
        .clamp(480, 1280)
        .round(),
    errorBuilder: (_, _, _) => const SizedBox.shrink(),
    frameBuilder: (_, child, frame, _) => frame == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.xl),
            child: RidgePress(
              onTap: PublicDocuments.has(address)
                  ? () => RidgeViewer.openPublic(context, address, title: title)
                  : null,
              depth: .985,
              focusRadius: RidgeRadius.card,
              label: 'Picture for $title',
              child: ClipPath(
                clipper: ShapeBorderClipper(
                  shape: ridgeShape(RidgeRadius.card),
                ),
                child: child,
              ),
            ),
          ),
  );
}
