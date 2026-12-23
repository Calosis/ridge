import 'package:flutter/foundation.dart' show setEquals;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus/building_source.dart';
import '../../data/personal/personal_calendar.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../personal/personal_words.dart';
import '../personal/setting_line.dart';
import '../personal/suggest_sheet.dart';
import 'schedule_agenda.dart';

/// Whether the student can write down where [event] is. An exam's venue comes
/// from UCT alone.
bool takesOwnVenue(StudentEvent event) =>
    event is! OwnEvent && ClassKey.of(event) != null;

/// Asks where a class is, and for which classes that counts. Completes with
/// the saved change, so that it can be taken back, or null.
Future<({PersonalChange change, String said})?> showVenueSheet(
  BuildContext context,
  CampusStore store,
  StudentEvent event,
) {
  final own = store.personal.venueOf(event);
  final draft = _VenueDraft(store, event, own);
  return showRidgeSheet(
    context,
    title: own == null ? 'Add venue' : 'Change venue',
    subtitle: _nameOf(event),
    // UCT's own list of buildings, for what the campus directory lacks.
    builder: (_) => LiveBuilder(
      feed: store.live.feed(buildingDirectory),
      builder: (_, _) => _VenueForm(draft: draft),
    ),
    footer: (context) => ListenableBuilder(
      listenable: draft,
      builder: (context, _) => RidgeButton(
        label: own == null ? 'Add venue' : 'Save',
        expand: true,
        loading: draft.saving,
        onPressed: draft.name.isEmpty ? null : () => draft.save(context),
      ),
    ),
  );
}

/// "CSC2002S lecture, Wednesday 10:00".
String _nameOf(StudentEvent event) {
  final at = uctTime(event.start!), kind = eventKind(event);
  final what = event.courseCode.isEmpty
      ? eventTitle(event)
      : [event.courseCode, ?kind?.toLowerCase()].join(' ');
  return '$what, ${campusDays[at.weekday - 1]} ${hhmm(event.start!)}';
}

/// Which classes a venue is for.
enum _Reach { weekly, once, all }

class _VenueDraft extends ChangeNotifier {
  _VenueDraft(this.store, this.event, this.own)
    : key = ClassKey.of(event)!,
      series = store.classes.seriesOf(event) {
    text.text = own?.name ?? '';
    text.addListener(notifyListeners);
    reach = switch (own) {
      ClassVenue(day: _?) => _Reach.once,
      ClassVenue(:final slots) when slots.length > 1 => _Reach.all,
      ClassVenue() => _Reach.weekly,
      null => series.weekly == null ? _Reach.once : _Reach.weekly,
    };
  }

  final CampusStore store;
  final StudentEvent event;
  final ClassVenue? own;
  final ClassKey key;
  final ({ClassSlot? weekly, Set<ClassSlot>? all}) series;
  final text = TextEditingController();
  late _Reach reach;
  bool saving = false;
  String? problem;

  String get name => text.text.trim().replaceAll(RegExp(r'\s+'), ' ');

  Set<ClassSlot>? get all =>
      series.all ??
      switch (own?.slots) {
        final slots? when slots.length > 1 => slots,
        _ => null,
      };

  List<_Reach> get reaches => [
    if (series.weekly != null || reach == _Reach.weekly) _Reach.weekly,
    _Reach.once,
    if (all != null) _Reach.all,
  ];

  set to(_Reach value) {
    reach = value;
    notifyListeners();
  }

  ClassVenue get _result {
    final fresh = ClassVenue.forClass(
      key,
      id: store.personal.newId(),
      name: name,
      slots: reach == _Reach.all ? all : null,
      once: reach == _Reach.once,
    );
    final before = own;
    if (before == null) return fresh;

    final same =
        before.day == fresh.day && setEquals(before.slots, fresh.slots);
    return fresh.copyWith(
      id: same ? before.id : null,
      // What the student said about UCT's venue still holds.
      kept: before.kept,
      told: before.told,
    );
  }

  Future<void> save(BuildContext context) => _change(
    context,
    () => store.personal.placeClass(_result, instead: own),
    own == null ? 'Venue added' : 'Venue changed',
  );

  Future<void> remove(BuildContext context) =>
      _change(context, () => store.personal.removeVenue(own!), 'Venue removed');

  Future<void> _change(
    BuildContext context,
    Future<PersonalChange> Function() change,
    String said,
  ) async {
    if (saving) return;

    saving = true;
    problem = null;
    notifyListeners();
    try {
      final done = await change();
      if (context.mounted) {
        Navigator.pop(context, (change: done, said: said));
      }
    } on PersonalSaveException catch (error) {
      problem = error.message;
    }
    saving = false;
    if (!_disposed) notifyListeners();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    text.dispose();
    super.dispose();
  }
}

class _VenueForm extends StatefulWidget {
  const _VenueForm({required this.draft});

  final _VenueDraft draft;

  @override
  State<_VenueForm> createState() => _VenueFormState();
}

class _VenueFormState extends State<_VenueForm> {
  final focus = FocusNode();

  /// What was picked from the list, or was here when the sheet opened. There
  /// is nothing to suggest for it.
  late String settled = draft.name;

  /// Where this student's classes are, those of this course first.
  late final List<String> known = _venues();

  _VenueDraft get draft => widget.draft;

  @override
  void dispose() {
    focus.dispose();
    draft.dispose();
    super.dispose();
  }

  List<String> _venues() {
    final store = draft.store;
    final events = [
      for (final week in store.classes.weeksFrom(draft.key.day)) ...week.events,
      for (final week in store.classes.weeksFrom(
        campusDay(ClockScope.now(context)),
      ))
        ...week.events,
    ].where((event) => event.location.isNotEmpty && takesOwnVenue(event));
    return {
      for (final venue in store.personal.venues.values)
        if (venue.course == draft.key.course) venue.name,
      for (final event in events)
        if (event.courseCode == draft.event.courseCode) event.location,
      for (final event in events) event.location,
    }.toList();
  }

  List<Suggestion> _suggestions() {
    final typed = draft.name;
    if (typed == settled && typed.isNotEmpty) return const [];

    final store = draft.store, wanted = typed.toLowerCase();
    final names = <String>{};
    return [
          for (final name in known)
            if (name.toLowerCase().contains(wanted))
              placeSuggestion(store, name),
          if (typed.isNotEmpty) ...placesLike(store, typed),
        ]
        .where((item) => names.add(item.name.toLowerCase()))
        // The choice below stays in sight.
        .take(typed.isEmpty ? 3 : 4)
        .toList();
  }

  void _pick(String name) {
    settled = name;
    draft.text.value = TextEditingValue(
      text: name,
      selection: TextSelection.collapsed(offset: name.length),
    );
    focus.unfocus();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: draft,
    builder: (context, _) {
      final reaches = draft.reaches;
      final found = _suggestions();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RidgeSearchField(
            hint: 'Lecture theatre, building or room',
            controller: draft.text,
            focusNode: focus,
            autofocus: draft.own == null,
            icon: PhosphorIconsRegular.mapPin,
            color: context.isNight ? context.rc.surface : context.rc.sunk,
            onSubmitted: (_) => _pick(draft.name),
          ),
          RidgeResize(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (found.isNotEmpty) const SizedBox(height: RidgeSpace.xs),
                for (final item in found)
                  RidgeBleed(
                    amount: RidgeSpace.l,
                    child: RidgeRow(
                      leading: item.leading,
                      icon: item.leading == null
                          ? PhosphorIconsRegular.mapPin
                          : null,
                      title: item.name,
                      subtitle: item.detail.isEmpty ? null : item.detail,
                      trailing: const SizedBox.shrink(),
                      onTap: () => _pick(item.name),
                    ),
                  ),
              ],
            ),
          ),
          if (reaches.length > 1) ...[
            const SizedBox(height: RidgeSpace.l),
            SettingPanel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              child: Column(
                children: [
                  for (final (index, reach) in reaches.indexed) ...[
                    if (index > 0)
                      Divider(
                        indent: 32,
                        color: context.rc.line.withValues(alpha: .7),
                      ),
                    _choice(context, reach),
                  ],
                ],
              ),
            ),
          ],
          if (draft.own case final own?)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.only(top: RidgeSpace.m),
                child: RidgeButton(
                  label: own.day == null && own.slots.length > 1
                      ? 'Remove from all of them'
                      : 'Remove venue',
                  icon: PhosphorIconsRegular.trash,
                  variant: RidgeButtonStyle.quiet,
                  small: true,
                  onPressed: () => draft.remove(context),
                ),
              ),
            ),
          if (draft.problem case final problem?) ...[
            const SizedBox(height: RidgeSpace.m),
            RidgeNote(problem, tone: RidgeTone.error),
          ],
        ],
      );
    },
  );

  Widget _choice(BuildContext context, _Reach reach) {
    final c = context.rc;
    final chosen = draft.reach == reach;
    final (title, detail) = _words(context, reach);
    return Semantics(
      container: true,
      inMutuallyExclusiveGroup: true,
      checked: chosen,
      child: RidgePress(
        haptic: true,
        depth: .985,
        onTap: () => draft.to = reach,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: RidgeSpace.s),
            child: Row(
              spacing: 11,
              children: [
                Icon(
                  chosen
                      ? PhosphorIconsFill.radioButton
                      : PhosphorIconsRegular.circle,
                  size: 21,
                  color: chosen ? c.link : c.ink3,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: context.type.body),
                      if (detail != null)
                        Text(detail, style: context.type.meta),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  (String, String?) _words(BuildContext context, _Reach reach) {
    final event = draft.event, key = draft.key;
    final kind = eventKind(event)?.toLowerCase();
    final day = campusDays[key.slot.weekday - 1], time = hhmm(event.start!);
    return switch (reach) {
      _Reach.weekly => (
        kind == null ? 'Every $day at $time' : 'Every $day $time $kind',
        null,
      ),
      _Reach.once => (
        'Only this one',
        dayWords(key.day, ClockScope.now(context)),
      ),
      _Reach.all => (
        'All ${kind == null ? 'times' : _many(kind)}'
            '${event.courseCode.isEmpty ? '' : ' of ${event.courseCode}'}',
        _listOf(
          {for (final slot in draft.all!.sorted()) campusDays[slot.weekday - 1]}
              .toList(),
        ),
      ),
    };
  }

  static String _many(String kind) => '${kind}s';

  static String _listOf(List<String> words) => words.length < 2
      ? words.join()
      : '${words.take(words.length - 1).join(', ')} and ${words.last}';
}

extension on Set<ClassSlot> {
  List<ClassSlot> sorted() => toList()
    ..sort(
      (a, b) => a.weekday != b.weekday
          ? a.weekday.compareTo(b.weekday)
          : a.minute.compareTo(b.minute),
    );
}
