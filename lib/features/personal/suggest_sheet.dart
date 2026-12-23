import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/campus/building_source.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../campus/campus_choices.dart';
import '../campus/campus_explorer.dart';
import '../campus/campus_kind.dart';
import 'clash_check.dart';

/// Something to choose instead of typing it in full.
class Suggestion {
  const Suggestion(this.name, {this.id, this.detail = '', this.leading});

  final String name;
  final String? id;
  final String detail;
  final Widget? leading;
}

/// A place by its name, with what the campus map knows of it.
Suggestion placeSuggestion(CampusStore store, String name) {
  final explorer = CampusExplorer(store.content);
  final found = explorer.matchVenue(name);
  return found == null
      ? Suggestion(name)
      : Suggestion(
          name,
          id: found.id,
          detail: shortCampusName(explorer.campusOf(found)?.name ?? ''),
          leading: _KindTile(explorer.kindOf(found)),
        );
}

/// UCT's places that fit [query], best first. Open `buildingDirectory` for
/// those that the campus directory lacks.
List<Suggestion> placesLike(CampusStore store, String query) => [
  for (final found in campusChoices(store, query))
    Suggestion(
      found.name,
      id: found.id,
      detail: found.campus,
      leading: _KindTile(found.kind),
    ),
];

/// Asks where an entry is. A campus building found here can be walked to from
/// the entry; anything else is kept as it was written. An empty name is "no
/// place", null is no answer.
Future<Suggestion?> choosePlace(
  BuildContext context,
  CampusStore store, {
  required String current,
  required DateTime day,
  UctEvents? events,
}) {
  // Where the student goes anyway: earlier entries, then that day's venues.
  final names = {
    for (final entry in store.personal.entries.toList().reversed)
      if (entry.place.isNotEmpty) entry.place,
    for (final event in events?.call(day) ?? const <StudentEvent>[])
      if (event.location.isNotEmpty) event.location,
  };
  return showRidgeSheet<Suggestion>(
    context,
    title: 'Where is it?',
    scrollable: false,
    // UCT's own list of buildings, for what the campus directory lacks.
    builder: (_) => LiveBuilder(
      feed: store.live.feed(buildingDirectory),
      builder: (_, _) => SuggestSheet(
        hint: 'A building, room or address',
        current: current,
        clearLabel: 'No place',
        known: [for (final name in names.take(6)) placeSuggestion(store, name)],
        search: (query) => placesLike(store, query),
      ),
    ),
  );
}

/// Asks for a course. Offers those that the student's timetable, exams and
/// earlier items name.
Future<Suggestion?> chooseCourse(
  BuildContext context,
  CampusStore store, {
  required String current,
  required DateTime day,
  UctEvents? events,
}) {
  final monday = day.subtract(Duration(days: day.weekday - 1));
  final codes = {
    for (var i = 0; i < 7; i++)
      for (final event
          in events?.call(monday.add(Duration(days: i))) ??
              const <StudentEvent>[])
        event.courseCode,
    for (final exam in store.studentPortal.examEvents) exam.courseCode,
    for (final entry in store.personal.entries) entry.courseCode,
    for (final task in store.personal.tasks) task.courseCode,
  }.where((code) => code.isNotEmpty).toList()..sort();
  Suggestion course(String code) =>
      Suggestion(code, leading: RidgeCourseMark(code, size: 38));
  return showRidgeSheet<Suggestion>(
    context,
    title: 'Which course?',
    scrollable: false,
    builder: (_) => SuggestSheet(
      hint: 'A course code, such as MAM1000W',
      current: current,
      clearLabel: 'No course',
      capitals: true,
      known: codes.map(course).toList(),
      search: (query) => [
        for (final code in codes)
          if (code.contains(query.trim().toUpperCase())) course(code),
      ],
    ),
  );
}

class _KindTile extends StatelessWidget {
  const _KindTile(this.kind);

  final CampusKind kind;

  @override
  Widget build(BuildContext context) {
    final paint = context.rc.paint(kind.hue);
    return Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: paint.wash,
        shape: ridgeShape(RidgeRadius.tile),
      ),
      child: KindGlyph(kind, size: 20, color: paint.tone),
    );
  }
}

/// One field: what is typed can be used as it is, or picked from what fits.
class SuggestSheet extends StatefulWidget {
  const SuggestSheet({
    super.key,
    required this.hint,
    required this.current,
    required this.clearLabel,
    required this.known,
    required this.search,
    this.capitals = false,
  });

  final String hint;
  final String current;
  final String clearLabel;

  /// Shown before anything is typed.
  final List<Suggestion> known;
  final List<Suggestion> Function(String query) search;
  final bool capitals;

  @override
  State<SuggestSheet> createState() => _SuggestSheetState();
}

class _SuggestSheetState extends State<SuggestSheet> {
  final text = TextEditingController();
  String query = '';

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  void _use(Suggestion suggestion) => Navigator.pop(context, suggestion);

  @override
  Widget build(BuildContext context) {
    final typed = widget.capitals ? query.trim().toUpperCase() : query.trim();
    final found = typed.isEmpty ? widget.known : widget.search(typed);
    final exact = found.any(
      (item) => item.name.toLowerCase() == typed.toLowerCase(),
    );
    final rows = <Widget>[
      if (typed.isNotEmpty && !exact)
        _row(
          Suggestion(
            typed,
            leading: RidgeGlyph(
              PhosphorIconsDuotone.pencilSimpleLine,
              color: context.rc.link,
            ),
          ),
          title: 'Use “$typed”',
        ),
      if (typed.isEmpty && widget.current.isNotEmpty)
        _row(
          Suggestion(
            '',
            leading: RidgeGlyph(PhosphorIconsRegular.x, color: context.rc.ink2),
          ),
          title: widget.clearLabel,
        ),
      for (final item in found) _row(item),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            RidgeSpace.gutter,
            0,
            RidgeSpace.gutter,
            RidgeSpace.s,
          ),
          child: RidgeSearchField(
            hint: widget.hint,
            controller: text,
            autofocus: true,
            icon: PhosphorIconsRegular.pencilSimpleLine,
            color: context.isNight ? context.rc.surface : context.rc.sunk,
            onChanged: (value) => setState(() => query = value),
            onSubmitted: (_) {
              if (typed.isEmpty) return;
              _use(
                found
                        .where(
                          (item) =>
                              item.name.toLowerCase() == typed.toLowerCase(),
                        )
                        .firstOrNull ??
                    Suggestion(typed),
              );
            },
          ),
        ),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(
              RidgeSpace.xs,
              0,
              RidgeSpace.xs,
              RidgeSpace.xl + MediaQuery.paddingOf(context).bottom,
            ),
            itemCount: rows.length,
            itemBuilder: (_, index) => rows[index],
          ),
        ),
      ],
    );
  }

  Widget _row(Suggestion item, {String? title}) => RidgeRow(
    leading: item.leading,
    icon: item.leading == null ? PhosphorIconsRegular.mapPin : null,
    title: title ?? item.name,
    subtitle: item.detail,
    trailing: const SizedBox.shrink(),
    onTap: () => _use(item),
  );
}
