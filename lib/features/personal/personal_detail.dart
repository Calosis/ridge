import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus/building_source.dart';
import '../../data/personal/personal_calendar.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../campus/campus_choices.dart';
import '../campus/campus_explorer.dart';
import '../schedule/schedule_agenda.dart' show spanLabel;
import '../study/study_entries.dart';
import 'personal_look.dart';
import 'personal_sheets.dart';
import 'personal_words.dart';

/// One entry of the student's own, with what can be done with it. For a sheet
/// or a panel beside a list. Shows nothing once the entry is gone.
class PersonalDetail extends StatefulWidget {
  const PersonalDetail({
    super.key,
    required this.id,
    required this.store,
    this.events,
    this.titled = true,
    this.leave,
  });

  /// `PersonalOccurrence.id`.
  final String id;
  final CampusStore store;

  /// Handed to the editor, which shows what the entry overlaps.
  final UctEvents? events;

  /// Off where the title already stands above, as in a sheet.
  final bool titled;

  /// Closes what this is shown in, and gives the context to go on from.
  final BuildContext Function()? leave;

  /// "MAM1000W tutorial, added by you".
  static String subtitleOf(PersonalOccurrence item) {
    final kind = item.kind == PersonalKind.event ? '' : kindWords(item.kind);
    final what = [
      item.courseCode,
      item.courseCode.isEmpty ? kind : kind.toLowerCase(),
    ].where((part) => part.isNotEmpty).join(' ');
    return what.isEmpty ? 'Added by you' : '$what, added by you';
  }

  @override
  State<PersonalDetail> createState() => _PersonalDetailState();
}

class _PersonalDetailState extends State<PersonalDetail> {
  /// Follows the entry when changing one day gives it an id of its own.
  late String id = widget.id;

  @override
  void initState() {
    super.initState();
    final item = widget.store.personal.occurrence(id);
    if (item == null || item.place.isEmpty || _onMap(item)) return;
    // UCT's list of buildings may know a place that the directory does not.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.store.live.feed(buildingDirectory).open();
    });
  }

  @override
  void didUpdateWidget(PersonalDetail old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) id = widget.id;
  }

  Future<void> _change(PersonalOccurrence item) async {
    final host = widget.leave?.call() ?? context;
    final changed = await editPersonalEntry(
      host,
      widget.store,
      item,
      events: widget.events,
    );
    if (mounted && changed != null) setState(() => id = changed.id);
  }

  Future<void> _delete(PersonalOccurrence item) async {
    var scope = PersonalScope.onlyThis;
    if (item.repeats) {
      final choice = await choosePersonalScope(
        context,
        item,
        title: 'Delete which days?',
      );
      if (choice == null || !mounted) return;
      scope = choice;
    }
    final host = widget.leave?.call() ?? context;
    if (!host.mounted) return;
    await deletePersonal(
      host,
      () => widget.store.personal.removeOccurrence(item, scope: scope),
    );
  }

  /// Whether the campus map can show it. Any other address stays text.
  bool _onMap(PersonalOccurrence item) {
    if (item.place.isEmpty) return false;

    final content = widget.store.content;
    return content.positions.containsKey(item.entry.placeId) ||
        CampusExplorer(content).matchVenue(item.place) != null ||
        widget.store.buildings.any((building) => building.name == item.place);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.store.personal, widget.store.content]),
    builder: (context, _) {
      final item = widget.store.personal.occurrence(id);
      return item == null ? const SizedBox.shrink() : _body(context, item);
    },
  );

  Widget _body(BuildContext context, PersonalOccurrence item) {
    final now = ClockScope.now(context);
    final paint = personalPaint(context, item);
    final start = item.campusStart, end = item.campusEnd;
    final phase = ridgeClassPhase(start, end, now);
    final status = item.allDay ? null : ridgeCountdown(start, end, now);
    final entry = item.entry;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.titled) ...[
          Semantics(
            header: true,
            child: Text(item.title, style: context.type.heading),
          ),
          const SizedBox(height: 3),
          Text(PersonalDetail.subtitleOf(item), style: context.type.meta),
          const SizedBox(height: RidgeSpace.l),
        ],
        if (status != null) ...[
          Text(
            phase == RidgeClassPhase.now && status != 'Now'
                ? 'Now · $status'
                : status,
            style: context.type.label.copyWith(color: paint.tone),
          ),
          const SizedBox(height: 2),
        ],
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(campusDate(start), style: context.type.lead),
            Text(
              item.allDay ? 'All day' : spanLabel(end.difference(start)),
              style: context.type.meta,
            ),
          ],
        ),
        if (!item.allDay) ...[
          const SizedBox(height: RidgeSpace.m),
          _PencilSpan(start: start, end: end, now: now, paint: paint),
        ],
        const SizedBox(height: 20),
        if (item.place.isNotEmpty)
          _Fact(
            icon: PhosphorIconsFill.mapPin,
            color: paint.tone,
            text: item.place,
            strong: true,
          ),
        if (entry.repeat case final repeat?)
          _Fact(
            icon: PhosphorIconsRegular.repeat,
            text: repeatWords(repeat, now),
          )
        else if (entry.series != null)
          const _Fact(
            icon: PhosphorIconsRegular.repeat,
            text: 'Changed for this day only',
          ),
        if (entry.remind != null)
          _Fact(
            icon: PhosphorIconsRegular.bell,
            text: leadWords(entry.remind, wholeDay: item.allDay),
          ),
        if (entry.note.isNotEmpty)
          _Fact(
            icon: PhosphorIconsRegular.textAlignLeft,
            text: entry.note,
            selectable: true,
          ),
        const SizedBox(height: RidgeSpace.xs),
        if (_onMap(item)) ...[
          RidgeButton(
            label: 'Find the venue',
            icon: PhosphorIconsRegular.personSimpleWalk,
            onPressed: () => showPlace(
              context,
              widget.store,
              name: item.place,
              id: entry.placeId,
            ),
          ),
          const SizedBox(height: RidgeSpace.s),
        ],
        // On the day itself. A timer for next week would start now.
        if (item.kind == PersonalKind.study &&
            !item.allDay &&
            campusDay(now) == item.day &&
            phase != RidgeClassPhase.past) ...[
          RidgeButton(
            label: 'Start focus timer',
            icon: PhosphorIconsRegular.timer,
            variant: _onMap(item)
                ? RidgeButtonStyle.tonal
                : RidgeButtonStyle.primary,
            onPressed: () => openFocusTimer(
              context,
              widget.store,
              courseCode: item.courseCode,
              minutes: end.difference(start).inMinutes,
            ),
          ),
          const SizedBox(height: RidgeSpace.s),
        ],
        RidgeColumns(
          minWidth: 130,
          maxColumns: 2,
          gap: RidgeSpace.s,
          children: [
            RidgeButton(
              label: 'Change',
              icon: PhosphorIconsRegular.pencilSimple,
              variant: RidgeButtonStyle.tonal,
              onPressed: () => _change(item),
            ),
            RidgeButton(
              label: 'Delete',
              icon: PhosphorIconsRegular.trash,
              // Not the red of what cannot be undone: a toast brings it back.
              variant: RidgeButtonStyle.outline,
              onPressed: () => _delete(item),
            ),
          ],
        ),
      ],
    );
  }
}

/// From start to end in pencil. The sun travels along it while it is on.
class _PencilSpan extends StatelessWidget {
  const _PencilSpan({
    required this.start,
    required this.end,
    required this.now,
    required this.paint,
  });

  /// Campus times.
  final DateTime start;
  final DateTime end;
  final DateTime now;
  final RidgePaint paint;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final phase = ridgeClassPhase(start, end, now);
    final past = phase == RidgeClassPhase.past;
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35);
    Widget time(DateTime at) => Text(
      clockOf(at.hour * 60 + at.minute),
      maxLines: 1,
      softWrap: false,
      textScaler: scaler,
      style: context.type.figure(34).copyWith(color: past ? c.ink2 : null),
    );
    final progress =
        now.difference(start).inSeconds / end.difference(start).inSeconds;
    return Semantics(
      label:
          '${clockOf(start.hour * 60 + start.minute)} to '
          '${clockOf(end.hour * 60 + end.minute)}',
      excludeSemantics: true,
      child: Row(
        spacing: 14,
        children: [
          time(start),
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: 16,
                  decoration: PencilDecoration(
                    paper: c.surface,
                    tone: past ? c.ink3 : paint.tone,
                    strength: .9,
                    reach: 2000,
                    radius: RidgeRadius.tag,
                    spacing: 6,
                  ),
                ),
                if (phase == RidgeClassPhase.now)
                  Align(
                    alignment: Alignment(progress * 2 - 1, 0),
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.sun,
                        border: Border.all(color: c.raised, width: 1.5),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          time(end),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({
    required this.icon,
    required this.text,
    this.color,
    this.strong = false,
    this.selectable = false,
  });

  final IconData icon;
  final String text;
  final Color? color;
  final bool strong;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final words = Text(
      text,
      style: strong ? context.type.lead : context.type.body,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: RidgeSpace.m),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 19, color: color ?? context.rc.ink2),
          ),
          const SizedBox(width: 11),
          Expanded(child: selectable ? SelectionArea(child: words) : words),
        ],
      ),
    );
  }
}
