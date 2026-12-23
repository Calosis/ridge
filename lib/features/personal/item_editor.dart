import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../data/personal/free_time.dart';
import '../../data/personal/personal_models.dart';
import '../../data/portal/student_models.dart' show uctTime;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_date_picker.dart';
import '../../ui/ridge_select.dart';
import '../../ui/ridge_time_picker.dart';
import 'clash_check.dart';
import 'day_ribbon.dart';
import 'entry_card.dart';
import 'entry_draft.dart';
import 'item_editing.dart';
import 'personal_look.dart';
import 'personal_words.dart';
import 'quick_task.dart';
import 'setting_line.dart';
import 'suggest_sheet.dart';

/// The body of the sheet that adds or changes an entry or a task.
class ItemEditor extends StatefulWidget {
  const ItemEditor({super.key, required this.editing});

  final ItemEditing editing;

  @override
  State<ItemEditor> createState() => _ItemEditorState();
}

class _ItemEditorState extends State<ItemEditor> {
  late final title = TextEditingController(
    text: editing.isTask ? editing.task.title : editing.entry.title,
  );
  late final note = TextEditingController(text: editing.entry.note);
  final titleFocus = FocusNode();
  late bool noting = editing.entry.note.isNotEmpty;
  bool asked = false;

  ItemEditing get editing => widget.editing;
  EntryDraft get entry => editing.entry;

  @override
  void initState() {
    super.initState();
    editing.addListener(_changed);
  }

  @override
  void dispose() {
    editing.removeListener(_changed);
    title.dispose();
    note.dispose();
    titleFocus.dispose();
    super.dispose();
  }

  void _changed() {
    if (editing.asksTitle && !asked) titleFocus.requestFocus();
    asked = editing.asksTitle;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: editing,
    builder: (context, _) {
      final now = ClockScope.now(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (editing.isNew) ...[
            RidgeSegment<bool>(
              value: editing.isTask,
              values: const {false: 'Event', true: 'Task'},
              onChanged: (value) => editing.isTask = value,
            ),
            const SizedBox(height: RidgeSpace.l),
          ],
          if (editing.isTask) ..._task(context) else ..._entry(context, now),
          if (editing.remindersBlocked) ...[
            const SizedBox(height: RidgeSpace.s),
            const RidgeNote(
              'Notifications for Ridge are off, so this reminder won’t arrive.',
              tone: RidgeTone.caution,
              action: 'Open phone settings',
              onAction: Geolocator.openAppSettings,
            ),
          ],
          if (editing.problem case final problem?) ...[
            const SizedBox(height: RidgeSpace.m),
            RidgeNote(problem, title: 'Not saved', tone: RidgeTone.error),
          ],
        ],
      );
    },
  );

  // An event

  List<Widget> _entry(BuildContext context, DateTime now) {
    final days = entry.days;
    final (:busy, :sight, :savedAt) = editing.clashes.look(days);
    final clashes = clashesOf(
      entry.preview,
      busy,
      editing: entry.original?.entry.id,
    );
    final first = days.firstOrNull ?? entry.day;
    final start = campusInstant(first);
    final sameDay = [
      for (final other in busy)
        if (other.overlaps(start, start.add(const Duration(days: 1))) &&
            !_isItself(other))
          other,
    ];
    return [
      EntryCard(
        draft: entry,
        title: title,
        focus: titleFocus,
        autofocus: editing.isNew && entry.title.isEmpty,
        asksTitle: editing.asksTitle,
        now: now,
        onFrom: _chooseStart,
        onTo: _chooseEnd,
        onDay: () => _chooseDay(now),
        onPlace: _choosePlace,
      ),
      const SizedBox(height: RidgeSpace.m),
      RidgeChipBar<PersonalKind>(
        value: entry.kind,
        values: const {
          PersonalKind.event: 'Event',
          PersonalKind.tutorial: 'Tutorial',
          PersonalKind.work: 'Work',
          PersonalKind.sport: 'Sport',
          PersonalKind.study: 'Study',
        },
        onChanged: (kind) => entry.kind = kind,
      ),
      // The day around it, and what it is in the way of.
      SettingReveal(
        show:
            !entry.allDay &&
            (sameDay.isNotEmpty ||
                clashes.isNotEmpty ||
                sight != ClashSight.whole),
        child: Padding(
          padding: const EdgeInsets.only(top: RidgeSpace.m),
          child: SettingPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (sameDay.isNotEmpty) ...[
                  DayRibbon(
                    day: first,
                    busy: sameDay,
                    from: entry.from,
                    to: entry.to,
                    paint: personalPaintOf(context, entry.preview),
                    onMove: (minute) => entry.from = minute,
                  ),
                  const SizedBox(height: RidgeSpace.xs),
                ],
                _ClashLine(
                  words: clashWords(clashes, now, happens: days.length),
                  sight: sight,
                  savedOn: savedAt == null
                      ? null
                      : dayInSentence(campusDay(uctTime(savedAt)), now),
                  free: sameDay.isEmpty ? null : 'Nothing else is on then.',
                  onRetry: editing.clashes.retry,
                ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: RidgeSpace.m),
      SettingGroup([
        SettingSwitch(
          icon: PhosphorIconsRegular.sun,
          text: 'All day',
          value: entry.allDay,
          onChanged: (value) => entry.allDay = value,
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingSwitch(
              icon: PhosphorIconsRegular.repeat,
              text: entry.repeat == null
                  ? 'Repeat every week'
                  : weekdayWords(entry.repeat!.weekdays),
              value: entry.repeat != null,
              onChanged: entry.setRepeating,
            ),
            if (entry.repeat case final repeat?) ...[
              _Weekdays(chosen: repeat.weekdays, onToggle: entry.toggleWeekday),
              SettingLine(
                icon: PhosphorIconsRegular.flagCheckered,
                text:
                    'Until ${dateWords(repeat.until, now)}, '
                    '${days.length == 1 ? 'once' : '${days.length} times'}',
                set: true,
                action: 'Change',
                onTap: () => _chooseUntil(now),
              ),
            ],
          ],
        ),
      ]),
      const SizedBox(height: RidgeSpace.m),
      SettingGroup([
        _reminder(entry.remind, wholeDay: entry.allDay),
        if (entry.courseCode.isNotEmpty ||
            entry.kind == PersonalKind.tutorial ||
            entry.kind == PersonalKind.study)
          _course(entry.courseCode, (code) => entry.courseCode = code),
        if (!noting)
          SettingLine(
            icon: PhosphorIconsRegular.notepad,
            text: 'Add a note',
            onTap: () => setState(() => noting = true),
          ),
        _Pigments(
          chosen: personalHue(entry.preview),
          onChanged: (hue) => entry.hue = PersonalHue.values[hue.index],
        ),
      ]),
      if (noting)
        Padding(
          padding: const EdgeInsets.only(top: RidgeSpace.l),
          child: RidgeTextField(
            label: 'Note',
            controller: note,
            autofocus: entry.note.isEmpty,
            minLines: 2,
            maxLines: 6,
            maxLength: 1000,
            color: context.isNight ? context.rc.surface : context.rc.sunk,
            onChanged: (value) => entry.note = value,
          ),
        ),
    ];
  }

  bool _isItself(BusyTime other) =>
      other.source is PersonalOccurrence &&
      (other.source as PersonalOccurrence).entry.id == entry.original?.entry.id;

  Future<void> _chooseStart() async {
    final time = await _askTime(entry.from);
    if (time != null) entry.from = time;
  }

  Future<void> _chooseEnd() async {
    final time = await _askTime(entry.to);
    if (time != null) entry.to = time;
  }

  Future<int?> _askTime(int minutes) async {
    final time = await showRidgeTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60 % 24, minute: minutes % 60),
    );
    return time == null ? null : time.hour * 60 + time.minute;
  }

  Future<void> _chooseDay(DateTime now) async {
    final day = await showScheduleDatePicker(
      context: context,
      initialDate: entry.day,
      today: now,
      confirmLabel: 'Choose this day',
    );
    if (day != null) entry.day = day;
  }

  Future<void> _chooseUntil(DateTime now) async {
    final day = await showScheduleDatePicker(
      context: context,
      initialDate: entry.repeat!.until,
      today: now,
      firstDate: entry.day,
      // Longer than any degree has terms in a year, and still a sensible list.
      lastDate: entry.day.add(const Duration(days: 366)),
      confirmLabel: 'Repeat until this day',
    );
    if (day != null) entry.until = day;
  }

  Future<void> _choosePlace() async {
    final place = await choosePlace(
      context,
      editing.store,
      current: entry.place,
      day: entry.day,
      events: editing.clashes.known,
    );
    if (place != null) entry.setPlace(place.name, place.id);
  }

  Widget _reminder(int? lead, {required bool wholeDay}) => SettingLine(
    icon: lead == null ? PhosphorIconsRegular.bell : PhosphorIconsFill.bell,
    text: lead == null ? 'Add a reminder' : leadWords(lead, wholeDay: wholeDay),
    set: lead != null,
    action: lead == null ? null : 'Change',
    onTap: () async {
      final choice = await showRidgeOptions<int>(
        context,
        title: 'Remind me',
        selected: lead ?? -1,
        options: [
          for (final choice in leadChoices(wholeDay: wholeDay))
            RidgeOption(choice ?? -1, leadWords(choice, wholeDay: wholeDay)),
        ],
      );
      if (choice != null) await editing.setReminder(choice < 0 ? null : choice);
    },
  );

  Widget _course(String code, ValueChanged<String> onChanged) => SettingLine(
    icon: PhosphorIconsRegular.graduationCap,
    text: code.isEmpty ? 'Add a course' : code,
    set: code.isNotEmpty,
    action: code.isEmpty ? null : 'Change',
    onTap: () async {
      final course = await chooseCourse(
        context,
        editing.store,
        current: code,
        day: entry.day,
        events: editing.clashes.known,
      );
      if (course != null) onChanged(course.name);
    },
  );

  // A task

  List<Widget> _task(BuildContext context) {
    final task = editing.task;
    final due = task.dueDay;
    return [
      TaskCard(
        title: title,
        focus: titleFocus,
        autofocus: editing.isNew && task.title.isEmpty,
        asksTitle: editing.asksTitle,
        onChanged: (value) => task.title = value,
      ),
      const SizedBox(height: RidgeSpace.l),
      Text('Due', style: context.type.label),
      const SizedBox(height: RidgeSpace.s),
      DueChips(due: due, onChanged: (day) => task.dueDay = day),
      const SizedBox(height: RidgeSpace.l),
      SettingGroup([
        if (due != null) ...[
          SettingSwitch(
            icon: PhosphorIconsRegular.clock,
            text: task.dueTime == null
                ? 'At a set time'
                : 'By ${clockOf(task.dueTime!)}',
            value: task.dueTime != null,
            onChanged: (value) async {
              if (!value) {
                task.dueTime = null;
                return;
              }
              final time = await _askTime(17 * 60);
              if (time != null) task.dueTime = time;
            },
          ),
          _reminder(task.remind, wholeDay: task.dueTime == null),
        ],
        _course(task.courseCode, (code) => task.courseCode = code),
      ]),
    ];
  }
}

/// The task as it will stand in the list: a circle to tick, and its words.
class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.title,
    required this.focus,
    required this.onChanged,
    this.asksTitle = false,
    this.autofocus = false,
  });

  final TextEditingController title;
  final FocusNode focus;
  final ValueChanged<String> onChanged;
  final bool asksTitle;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      decoration: ShapeDecoration(
        color: c.surface,
        shape: ridgeShape(
          RidgeRadius.card,
          side: BorderSide(color: c.ink3.withValues(alpha: .6), width: 1.4),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Icon(PhosphorIconsRegular.circle, size: 24, color: c.ink2),
          ),
          const SizedBox(width: RidgeSpace.m),
          Expanded(
            child: CardTitleField(
              controller: title,
              focus: focus,
              autofocus: autofocus,
              hint: 'What needs doing?',
              error: asksTitle ? 'Write down what needs doing first' : null,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

/// What else is on at that time. Information, never a barrier.
class _ClashLine extends StatelessWidget {
  const _ClashLine({
    required this.words,
    required this.sight,
    required this.savedOn,
    required this.free,
    required this.onRetry,
  });

  final String? words;
  final ClashSight sight;

  /// "yesterday", for [ClashSight.saved].
  final String? savedOn;

  /// Said when nothing overlaps and that is worth saying.
  final String? free;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final limits = switch (sight) {
      ClashSight.whole => null,
      ClashSight.saved => 'Your classes here were last updated $savedOn.',
      ClashSight.begun =>
        'Ridge is still checking your classes in later weeks.',
      ClashSight.loading => 'Checking your classes',
      ClashSight.failed || ClashSight.offline =>
        'Some of your classes didn’t load, so they may be missing here.',
      ClashSight.expired => 'Sign in again to see your classes here.',
    };
    final lines = [
      if (words case final words?)
        _line(
          context,
          PhosphorIconsFill.warning,
          c.amber,
          words,
          context.type.label,
        )
      else if (free != null &&
          const {
            ClashSight.whole,
            ClashSight.saved,
            ClashSight.begun,
          }.contains(sight))
        _line(
          context,
          PhosphorIconsFill.checkCircle,
          c.fynbos,
          free!,
          context.type.meta,
        ),
      if (limits != null) Text(limits, style: context.type.meta),
      if (sight == ClashSight.failed)
        RidgeButton(
          label: 'Try again',
          variant: RidgeButtonStyle.quiet,
          small: true,
          onPressed: onRetry,
        ),
    ];
    return RidgeResize(
      duration: RidgeMotion.quick,
      child: Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: RidgeSpace.xs,
          children: lines.isEmpty
              ? const [SizedBox(width: double.infinity)]
              : lines,
        ),
      ),
    );
  }

  Widget _line(
    BuildContext context,
    IconData icon,
    Color color,
    String text,
    TextStyle style,
  ) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Icon(icon, size: 17, color: color),
      ),
      const SizedBox(width: RidgeSpace.s),
      Expanded(child: Text(text, style: style)),
    ],
  );
}

class _Weekdays extends StatelessWidget {
  const _Weekdays({required this.chosen, required this.onToggle});

  final Set<int> chosen;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return LayoutBuilder(
      builder: (context, box) => _row(c, math.min(36, box.maxWidth / 7 - 5)),
    );
  }

  Widget _row(RidgeColors c, double size) => Builder(
    builder: (context) => Row(
      children: [
        for (var day = 1; day <= 7; day++)
          Expanded(
            child: Semantics(
              container: true,
              selected: chosen.contains(day),
              child: RidgePress(
                label: campusDays[day - 1],
                haptic: true,
                focusRadius: RidgeRadius.control,
                onTap: () => onToggle(day),
                child: SizedBox(
                  height: 48,
                  child: Center(
                    child: AnimatedContainer(
                      duration: context.reduceMotion
                          ? Duration.zero
                          : RidgeMotion.quick,
                      width: size,
                      height: size,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: chosen.contains(day) ? c.primary : c.neutralFill,
                      ),
                      child: Text(
                        campusDays[day - 1][0],
                        textScaler: MediaQuery.textScalerOf(context)
                            .clamp(maxScaleFactor: 1.3),
                        style: context.type.label.copyWith(
                          color: chosen.contains(day) ? c.onPrimary : c.ink2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// The pigments, as strokes of the pencil they stand for.
class _Pigments extends StatelessWidget {
  const _Pigments({required this.chosen, required this.onChanged});

  final RidgeHue chosen;
  final ValueChanged<RidgeHue> onChanged;

  static const _names = {
    RidgeHue.atlantic: 'Blue',
    RidgeHue.protea: 'Pink',
    RidgeHue.fynbos: 'Green',
    RidgeHue.erica: 'Purple',
    RidgeHue.kelp: 'Teal',
    RidgeHue.disa: 'Orange',
    RidgeHue.restio: 'Ochre',
  };

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(PhosphorIconsRegular.palette, size: 19, color: context.rc.ink2),
      const SizedBox(width: 11),
      for (final MapEntry(key: hue, value: name) in _names.entries)
        Expanded(
          child: Semantics(
            container: true,
            selected: hue == chosen,
            child: RidgePress(
              label: '$name pencil',
              haptic: true,
              onTap: () => onChanged(hue),
              child: SizedBox(
                height: 48,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedContainer(
                    duration: context.reduceMotion
                        ? Duration.zero
                        : RidgeMotion.quick,
                    curve: RidgeMotion.settle,
                    width: 26,
                    height: hue == chosen ? 32 : 20,
                    decoration: PencilDecoration(
                      paper: context.rc.surface,
                      tone: context.rc.paint(hue).tone,
                      strength: 1,
                      reach: 400,
                      radius: RidgeRadius.tag,
                      spacing: hue == chosen ? 4 : 6,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
