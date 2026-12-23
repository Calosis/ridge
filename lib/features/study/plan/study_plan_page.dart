import 'dart:math' as math;

import 'package:flutter/foundation.dart' show setEquals;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/portal/student_portal.dart';
import '../../../app/campus_store.dart';
import '../../../core/campus_clock.dart';
import '../../../data/campus_info/academic_dates.dart';
import '../../../data/campus_info/campus_sources.dart';
import '../../../data/freshness.dart';
import '../../../data/personal/free_time.dart';
import '../../../data/personal/personal_calendar.dart';
import '../../../data/portal/student_models.dart' show uctTime;
import '../../../data/schedule/student_timetable.dart';
import '../../../data/study/focus_timer.dart' show studyTime;
import '../../../data/study/study_planner.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_live.dart';
import '../../../ui/ridge_skeleton.dart';
import '../../personal/personal_sheets.dart';
import '../../personal/personal_words.dart';
import '../../student/student_login_page.dart';
import '../study_controls.dart';
import 'run_up.dart';
import 'slot_sheet.dart';

/// "in 12 days", "tomorrow", "today".
String daysTo(DateTime day, DateTime now) =>
    switch (day.difference(campusDay(now)).inDays) {
      0 => 'today',
      1 => 'tomorrow',
      final days => 'in $days days',
    };

/// Finds study time for one exam. Nothing is planned until the student adds it
/// to their calendar, where it is an entry like any other.
class StudyPlanPage extends StatefulWidget {
  const StudyPlanPage({
    super.key,
    required this.store,
    required this.exam,
    @visibleForTesting this.classes,
  });

  final CampusStore store;
  final StudyExam exam;
  final StudentTimetable? classes;

  @override
  State<StudyPlanPage> createState() => _StudyPlanPageState();
}

class _StudyPlanPageState extends State<StudyPlanPage> {
  late final CampusStore store = widget.store;
  late final PersonalCalendar calendar = store.personal;
  late final StudentPortal portal = store.studentPortal;
  late final String space = calendar.space;

  /// Null while they are being read, or without an account.
  KnownClasses? classes;
  bool reading = false;

  /// Whether [classes] were read while UCT knew the session.
  bool asked = false;

  StudyWishes wishes = const StudyWishes();
  List<StudySlot> proposed = [];

  /// Times the student chose. New wishes leave them alone.
  final chosen = <StudySlot>{};

  /// Left out since the last suggestions, and still shown.
  final dropped = <StudySlot>{};

  /// Public holidays and study days, once UCT's calendar has been read. The
  /// plan never waits for them.
  late final Listenable _dates = store.live.academicChanges;
  bool started = false;
  bool saving = false;
  String? error;
  late DateTime now;

  @override
  void initState() {
    super.initState();
    calendar.addListener(_calendarChanged);
    _dates.addListener(_datesChanged);
    portal.addListener(_portalChanged);
    store.live.openAcademicYear();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    now = ClockScope.now(context);
    if (started) return;
    started = true;
    final left = planner.days.length;
    wishes = wishes.copyWith(sessions: planned.isEmpty ? left.clamp(0, 8) : 0);
    if (left > 0 &&
        (portal.authenticated ||
            portal.session == StudentSession.unconfirmed)) {
      _readClasses();
    } else {
      _propose();
    }
  }

  @override
  void dispose() {
    calendar.removeListener(_calendarChanged);
    _dates.removeListener(_datesChanged);
    portal.removeListener(_portalChanged);
    super.dispose();
  }

  /// UCT may only answer after the page has opened.
  void _portalChanged() {
    if (!mounted || stale) return;
    setState(() {
      if (portal.authenticated &&
          !asked &&
          !reading &&
          planner.days.isNotEmpty) {
        _readClasses();
      }
    });
  }

  void _datesChanged() {
    if (mounted) setState(() {});
  }

  /// What UCT's calendar says about each of [days] that is not an ordinary one.
  Map<DateTime, String> _notes(List<DateTime> days) {
    final year = store.live.academicYear;
    if (year == null) return const {};
    final notes = <DateTime, String>{};
    var consolidating = false;
    for (final day in days) {
      final holiday = year.holidayOn(day);
      final study = year
          .on(day)
          .any((date) => date.kind == AcademicKind.consolidation);
      if (holiday != null) {
        notes[day] = holiday.name;
      } else if (study && !consolidating) {
        notes[day] = 'consolidation begins';
      }
      consolidating = study;
    }
    return notes;
  }

  bool get stale => calendar.space != space;

  /// The typed-in exam this page is about as it is now. Null when it was
  /// deleted.
  StudyExam? get _typed =>
      StudyExam.typedIn(calendar)
          .where((exam) => exam.entryId == widget.exam.entryId)
          .firstOrNull;

  StudyExam get exam => _typed ?? widget.exam;

  bool get gone => stale || widget.exam.entryId != null && _typed == null;

  List<PersonalOccurrence> get planned =>
      stale ? const [] : plannedFor(exam, calendar.entries);

  StudyPlanner get planner {
    final from = campusInstant(campusDay(now));
    return StudyPlanner(
      exam: exam,
      now: now,
      busy: busyTimes(
        events: classes?.events ?? const [],
        exams: portal.examEvents,
        personal: [
          for (final entry in calendar.entries)
            if (entry.id != exam.entryId) ...entry.between(from, exam.start),
        ],
      ),
    );
  }

  Future<void> _readClasses() async {
    reading = true;
    asked = portal.authenticated;
    final read = await readClasses(
      widget.classes ?? store.classes,
      campusDay(now),
      exam.day,
    );
    if (!mounted || stale) return;
    // Classes that are the same as before leave the suggestions alone.
    final same = classes != null && setEquals(_taken(classes!), _taken(read));
    setState(() {
      reading = false;
      classes = read;
      if (!same) _propose();
      // UCT confirmed the session while the copy was being read.
      if (!asked && portal.authenticated) _readClasses();
    });
  }

  static Set<(DateTime?, DateTime?)> _taken(KnownClasses classes) => {
    for (final event in classes.events) (event.start, event.end),
  };

  void _tryAgain() {
    if (!portal.authenticated) {
      portal.restore();
      return;
    }
    setState(() {
      classes = null;
      _readClasses();
    });
  }

  /// Nothing is known yet. A copy from the phone stays while UCT is asked.
  bool get looking => reading && classes == null;

  void _calendarChanged() {
    if (!mounted) return;
    if (gone) return setState(() {});
    setState(() {
      // Something else may be on now at a time that was free.
      if (!saving) _propose();
    });
  }

  List<StudySlot> get _kept => [
    for (final session in planned)
      StudySlot(
        session.campusStart,
        session.campusEnd.difference(session.campusStart).inMinutes,
      ),
  ];

  void _propose() {
    dropped.clear();
    final plan = planner, kept = _kept;
    chosen.removeWhere(
      (slot) => !plan
          .free(slot.day, minutes: slot.minutes, taken: kept)
          .contains(slot),
    );
    proposed = [
      ...chosen,
      ...plan.propose(
        wishes.copyWith(sessions: math.max(0, wishes.sessions - chosen.length)),
        kept: [...kept, ...chosen],
      ),
    ]..sort((a, b) => a.start.compareTo(b.start));
  }

  void _wish(StudyWishes next) => setState(() {
    if (next.minutes != wishes.minutes) chosen.clear();
    wishes = next;
    _propose();
  });

  Future<void> _choose(DateTime day, [StudySlot? moving]) async {
    final slot = await chooseSlot(
      context,
      planner: planner,
      day: day,
      minutes: wishes.minutes,
      moving: moving,
      taken: [
        ..._kept,
        for (final slot in proposed)
          if (slot != moving) slot,
      ],
    );
    if (slot == null || !mounted || stale) return;
    setState(() {
      dropped.remove(slot);
      proposed = [
        for (final known in proposed)
          if (known != moving) known,
        slot,
      ]..sort((a, b) => a.start.compareTo(b.start));
      chosen
        ..remove(moving)
        ..add(slot);
      // The others stay where they are.
      wishes = wishes.copyWith(sessions: proposed.length);
    });
  }

  /// Leaves [slot] out, or puts it back. It keeps its row meanwhile, so that a
  /// slip is easy to undo without a message over the button below.
  void _drop(StudySlot slot, {required bool out}) => setState(() {
    if (out) {
      dropped.add(slot);
      chosen.remove(slot);
      proposed = [
        for (final known in proposed)
          if (known != slot) known,
      ];
    } else {
      dropped.remove(slot);
      proposed = [...proposed, slot]
        ..sort((a, b) => a.start.compareTo(b.start));
    }
    wishes = wishes.copyWith(sessions: proposed.length);
  });

  Future<void> _add() async {
    final slots = proposed;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final change = await calendar.saveEntries([
        for (final slot in slots)
          PersonalEntry.between(
            id: calendar.newId(),
            title: 'Study ${exam.seed}',
            start: campusInstant(slot.start),
            end: campusInstant(slot.end),
            kind: PersonalKind.study,
            courseCode: exam.course,
            link: exam.link,
          ),
      ]);
      if (!mounted) return;
      setState(() {
        saving = false;
        chosen.clear();
        wishes = wishes.copyWith(sessions: 0);
        _propose();
      });
      showRidgeToast(
        context,
        slots.length == 1
            ? 'Added to your calendar'
            : '${slots.length} sessions added to your calendar',
        action: 'Undo',
        onAction: () => undoPersonalChange(context, change),
      );
    } on PersonalSaveException catch (failure) {
      if (!mounted) return;
      setState(() {
        saving = false;
        error = failure.message;
      });
    }
  }

  /// How far Ridge can see. It must not look as if it knew more.
  Widget? _known(StudyPlanner plan) {
    if (plan.days.isEmpty || looking) return null;
    final until = classes?.until, savedAt = classes?.savedAt;
    final complete = classes?.complete ?? false;
    switch (portal.session) {
      case StudentSession.visitor:
        return RidgeNote(
          'These times fit around your calendar. Sign in to fit them around '
          'your classes too.',
          action: RidgeAccount.uct.action,
          onAction: () => StudentLoginPage.open(context, portal),
        );
      case StudentSession.ended when !complete:
        return RidgeSignIn.section(
          ended: true,
          message: 'Sign in again to plan around your classes too.',
          onSignIn: () => StudentLoginPage.open(context, portal),
        );
      // Right after a start UCT may simply not have answered yet.
      case StudentSession.unconfirmed when !portal.offline:
        return null;
      case StudentSession.unconfirmed when until == null:
        return RidgeOfflineNote(
          waiting: 'Your classes',
          onRetry: portal.restore,
        );
      case StudentSession.unconfirmed when complete && savedAt != null:
        return RidgeOfflineNote(savedAt: savedAt, onRetry: portal.restore);
      case _:
        break;
    }
    // What the phone kept is good for as long as the timetable itself is.
    if (complete &&
        (savedAt == null || !isOld(uctTime(savedAt), now, GoodFor.plans))) {
      return null;
    }
    return RidgeNote(
      complete
          ? 'Some of your classes were last updated '
                '${dateWords(uctTime(savedAt!), now)}. Check these times against '
                'your timetable.'
          : until == null
          ? 'Your classes didn’t load. Check these times against your '
                'timetable.'
          : 'Ridge only knows your classes until ${dateWords(until, now)}. '
                'Check later times yourself.',
      action: 'Try again',
      onAction: _tryAgain,
    );
  }

  @override
  Widget build(BuildContext context) {
    final exam = this.exam;
    if (gone) {
      return RidgePage(
        title: exam.name,
        children: const [
          RidgeEmpty(
            title: 'This exam isn’t here any more',
            message: 'It was deleted, or belongs to another account.',
          ),
        ],
      );
    }
    final paint = context.rc.coursePaint(exam.seed);
    final plan = planner, planned = this.planned;
    final days = plan.days;
    final notes = _notes(days);
    final short = proposed.length < wishes.sessions;
    final at = uctTime(exam.start);
    final time = clockOf(at.hour * 60 + at.minute);

    // With a plan in the calendar that is the page, until more is wanted.
    final wishing = planned.isEmpty || wishes.sessions > 0;

    final overview = <Widget>[
      if (days.isEmpty)
        RidgeEmpty(
          title: exam.begun(campusInstant(now))
              ? 'This exam has started'
              : 'The exam is today',
          message: 'There are no days left to plan before it.',
          compact: true,
        )
      else ...[
        RunUp(
          exam: exam,
          days: days,
          planned: planned,
          proposed: proposed,
          now: now,
          paint: paint,
          onDay: _choose,
          notes: notes,
        ),
        if (notes.isNotEmpty) ...[
          const SizedBox(height: RidgeSpace.xs),
          for (final MapEntry(key: day, value: note) in notes.entries)
            Text('${dateWords(day, now)}: $note', style: context.type.meta),
        ],
        if (wishing) const RidgeSection('How you’d like to study'),
        if (wishing)
          RidgeCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: RidgeSpace.l,
              children: [
                StudyStepper(
                  label: planned.isEmpty ? 'Sessions' : 'More sessions',
                  value: wishes.sessions,
                  most: 30,
                  text: switch (wishes.sessions) {
                    1 => planned.isEmpty ? '1 session' : '1 more session',
                    final n =>
                      planned.isEmpty ? '$n sessions' : '$n more sessions',
                  },
                  note: wishes.sessions == 0
                      ? null
                      : '${studyTime(Duration(minutes: wishes.minutes * proposed.length))} in all',
                  onChanged: (value) => _wish(wishes.copyWith(sessions: value)),
                ),
                RidgeSegment<int>(
                  value: wishes.minutes,
                  values: const {
                    30: '30 min',
                    45: '45 min',
                    60: '1 hr',
                    90: '1½ hr',
                  },
                  onChanged: (value) => _wish(wishes.copyWith(minutes: value)),
                ),
                Wrap(
                  spacing: RidgeSpace.s,
                  runSpacing: RidgeSpace.s,
                  children: [
                    for (final part in DayPart.values)
                      RidgeChip(
                        part.label,
                        selected: wishes.parts.contains(part),
                        onSelected: () {
                          final parts = {...wishes.parts};
                          if (!parts.remove(part)) parts.add(part);
                          // One has to stay.
                          if (parts.isNotEmpty) {
                            _wish(wishes.copyWith(parts: parts));
                          }
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        if (wishing)
          if (_known(plan) case final note?) ...[
            const SizedBox(height: RidgeSpace.l),
            note,
          ],
      ],
    ];

    final listed = [...proposed, ...dropped]
      ..sort((a, b) => a.start.compareTo(b.start));
    final sessions = <Widget>[
      if (looking) ...[
        const RidgeSection('Finding free time'),
        const RidgeCard(
          child: RidgeSkeleton(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: RidgeSpace.xl,
              children: [
                SkeletonBlock(width: 220, height: 18),
                SkeletonBlock(width: 180, height: 18),
                SkeletonBlock(width: 200, height: 18),
              ],
            ),
          ),
        ),
      ] else if (days.isNotEmpty) ...[
        if (listed.isNotEmpty || short) ...[
          RidgeSection('Suggested', first: StudySplit.wide(context)),
          if (short)
            Padding(
              padding: const EdgeInsets.only(bottom: RidgeSpace.m),
              child: RidgeNote(
                proposed.isEmpty
                    ? 'No free time like that. Try shorter sessions, or '
                          'another part of the day.'
                    : 'Only ${proposed.length} fit before the exam. Try '
                          'shorter sessions, or another part of the day.',
              ),
            ),
          if (listed.isNotEmpty)
            RidgeGroup(
              inset: 56,
              children: [
                for (final slot in listed)
                  _SlotRow(
                    key: ValueKey(slot.start),
                    title: dayWords(slot.day, now),
                    times: slotTimes(slot),
                    paint: paint,
                    planned: false,
                    out: dropped.contains(slot),
                    onTap: () => dropped.contains(slot)
                        ? _drop(slot, out: false)
                        : _choose(slot.day, slot),
                    onDrop: () => _drop(slot, out: !dropped.contains(slot)),
                  ),
              ],
            ),
        ],
      ],
      if (planned.isNotEmpty) ...[
        RidgeSection(
          'In your calendar',
          first: StudySplit.wide(context) && proposed.isEmpty,
        ),
        RidgeGroup(
          inset: 56,
          children: [
            for (final session in planned)
              _SlotRow(
                key: ValueKey(session.id),
                title: dayWords(session.day, now),
                times:
                    '${clockOf(session.entry.from!)}–'
                    '${clockOf(session.entry.to!)}',
                paint: paint,
                planned: true,
                past: !session.campusEnd.isAfter(now),
                onTap: () => openPersonalItem(context, store, session.id),
              ),
          ],
        ),
      ],
    ];

    if (!wishing && !looking && days.isNotEmpty) {
      sessions.addAll([
        const SizedBox(height: RidgeSpace.l),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: RidgeButton(
            label: 'Plan more sessions',
            icon: PhosphorIconsBold.plus,
            variant: RidgeButtonStyle.tonal,
            onPressed: () => _wish(wishes.copyWith(sessions: 3)),
          ),
        ),
      ]);
    }

    final wide = StudySplit.wide(context) && sessions.isNotEmpty;
    final count = proposed.length;
    return RidgePage(
      title: exam.name,
      subtitle: '${dayWords(exam.day, now)}, $time · ${daysTo(exam.day, now)}',
      paint: paint,
      seed: exam.seed,
      actions: [
        if (exam.entryId case final id?)
          RidgeRoundButton(
            icon: PhosphorIconsRegular.pencilSimple,
            label: 'Edit this exam',
            color: paint.onSolid,
            background: paint.onSolid.withValues(alpha: .16),
            onTap: () => openPersonalItem(
              context,
              store,
              PersonalOccurrence(calendar.entry(id)!, exam.day).id,
            ),
          ),
      ],
      maxWidth: wide ? RidgeSpace.maxWide : RidgeSpace.maxContent,
      bottomBar: count == 0 || looking || stale
          ? null
          : RidgeActionBar(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: RidgeSpace.m,
                children: [
                  if (error != null) RidgeNote(error!, tone: RidgeTone.error),
                  RidgeButton(
                    label: count == 1
                        ? 'Add 1 session to your calendar'
                        : 'Add $count sessions to your calendar',
                    expand: true,
                    loading: saving,
                    onPressed: _add,
                  ),
                ],
              ),
            ),
      children: [
        const SizedBox(height: RidgeSpace.m),
        StudySplit(start: overview, end: sessions),
        if (notes.isNotEmpty) ...[
          const SizedBox(height: RidgeSpace.l),
          LiveSourceLine(store.live.academicDays),
        ],
      ],
    );
  }
}

class _SlotRow extends StatelessWidget {
  const _SlotRow({
    super.key,
    required this.title,
    required this.times,
    required this.paint,
    required this.planned,
    required this.onTap,
    this.onDrop,
    this.out = false,
    this.past = false,
  });

  final String title;
  final String times;
  final RidgePaint paint;
  final bool planned;

  /// Left out, but not gone yet.
  final bool out;
  final bool past;
  final VoidCallback onTap;
  final VoidCallback? onDrop;

  @override
  Widget build(BuildContext context) {
    final ink3 = context.rc.ink3;
    return RidgeRow(
      title: title,
      subtitle: out
          ? 'Left out'
          : past
          ? 'Past · $times'
          : times,
      leading: SizedBox.square(
        dimension: 24,
        child: Center(
          child: out
              ? null
              : SizedBox(
                  width: 20,
                  height: 11,
                  child: CustomPaint(
                    painter: SessionMark(
                      past ? ink3 : paint.tone,
                      planned: planned,
                    ),
                  ),
                ),
        ),
      ),
      trailing: onDrop == null
          ? null
          : RidgeRoundButton(
              icon: out
                  ? PhosphorIconsRegular.arrowCounterClockwise
                  : PhosphorIconsRegular.x,
              label: '${out ? 'Put back' : 'Leave out'} $title, $times',
              size: 40,
              color: context.rc.ink2,
              background: Colors.transparent,
              onTap: onDrop,
            ),
      onTap: onTap,
    );
  }
}
