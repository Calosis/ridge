import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/amathuba/amathuba_learning.dart';
import '../../../data/study/mark_plan.dart';
import '../../../data/study/mark_plan_store.dart' show newStudyId;
import '../../../data/study/uct_marks.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../study_controls.dart';

/// What a part became, or null for [part] when it was removed.
typedef PartEdit = ({CoursePart? part});

class _PartDraft extends StudyDraft {
  _PartDraft(this.part, this.grades)
    : marks = [...part.marks],
      drop = part.dropLowest,
      counts = part.counts {
    if (marks.isEmpty) marks.add(PlanMark(id: newStudyId()));
    String plain(double? value) =>
        value == null ? '' : markText(value).replaceAll('%', '');
    field('name', part.name);
    field('weight', plain(part.weight));
    field('minimum', plain(part.minimum));
    for (final mark in marks) {
      field(mark.id, plain(mark.typed));
    }
  }

  final CoursePart part;
  final Map<String, AmathubaGrade> grades;
  final List<PlanMark> marks;
  int drop;
  bool counts;

  bool wrong(String key) =>
      text(key).isNotEmpty &&
      (key == 'weight' || key == 'minimum'
              ? readPercent(text(key))
              : readMark(text(key))) ==
          null;

  bool get valid =>
      text('name').isNotEmpty &&
      !['weight', 'minimum', for (final mark in marks) mark.id].any(wrong);

  CoursePart get result => part.copyWith(
    name: text('name'),
    weight: () => readPercent(text('weight')),
    minimum: () => readPercent(text('minimum')),
    counts: counts,
    dropLowest: drop.clamp(0, marks.length - 1),
    marks: [
      for (final mark in marks)
        if (mark.gradeId != null || text(mark.id).isNotEmpty)
          mark.withTyped(readMark(text(mark.id))),
    ],
  );
}

/// Everything about one part of the course. [isNew] hides what only makes
/// sense for one that exists.
Future<PartEdit?> showPartSheet(
  BuildContext context,
  CoursePart part, {
  required List<AmathubaGrade> grades,
  bool isNew = false,
}) => showStudyForm<PartEdit, _PartDraft>(
  context,
  draft: _PartDraft(part, {for (final grade in grades) grade.id: grade}),
  title: isNew ? 'Add a part' : part.name,
  builder: (context, draft) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: RidgeSpace.l,
    children: [
      RidgeTextField(
        label: 'Name',
        controller: draft.field('name'),
        hint: 'Class test 2',
        color: sheetField(context),
        autofocus: isNew,
        textInputAction: TextInputAction.next,
        onChanged: (_) => draft.change(),
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: RidgeSpace.m,
        children: [
          Expanded(
            child: NumberField(
              label: 'Counts for, %',
              controller: draft.field('weight'),
              error: draft.wrong('weight') ? '0 to 100' : null,
              onChanged: draft.change,
            ),
          ),
          Expanded(
            child: NumberField(
              label: 'Minimum, %',
              hint: 'None',
              controller: draft.field('minimum'),
              error: draft.wrong('minimum') ? '0 to 100' : null,
              onChanged: draft.change,
            ),
          ),
        ],
      ),
      _MarksHeading(draft),
      for (final (index, mark) in draft.marks.indexed)
        _MarkField(
          draft: draft,
          mark: mark,
          label: draft.marks.length == 1 ? 'Mark' : 'Mark ${index + 1}',
        ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: RidgeButton(
          label: 'Add another mark',
          icon: PhosphorIconsBold.plus,
          variant: RidgeButtonStyle.tonal,
          small: true,
          onPressed: () =>
              draft.change(() => draft.marks.add(PlanMark(id: newStudyId()))),
        ),
      ),
      if (draft.marks.length > 1)
        StudyStepper(
          label: 'Lowest marks left out',
          value: draft.drop,
          most: draft.marks.length - 1,
          text: switch (draft.drop) {
            0 => 'All marks count',
            1 => 'The lowest is left out',
            final n => 'The lowest $n are left out',
          },
          note: 'All marks in one part count the same',
          onChanged: (value) => draft.change(() => draft.drop = value),
        ),
      if (!isNew) ...[
        RidgeBleed(
          amount: RidgeSpace.l,
          child: RidgeSwitchRow(
            title: 'Counts towards the final mark',
            subtitle: 'Turn off for a test that was dropped',
            value: draft.counts,
            onChanged: (value) => draft.change(() => draft.counts = value),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: RidgeButton(
            label: 'Remove this part',
            icon: PhosphorIconsRegular.trash,
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: () => Navigator.pop<PartEdit>(context, (part: null)),
          ),
        ),
      ],
    ],
  ),
  footer: (context, draft) => RidgeButton(
    label: isNew ? 'Add' : 'Save',
    expand: true,
    onPressed: draft.valid
        ? () => Navigator.pop<PartEdit>(context, (part: draft.result))
        : null,
  ),
);

/// What all marks below have in common is said once.
class _MarksHeading extends StatelessWidget {
  const _MarksHeading(this.draft);

  final _PartDraft draft;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text(
          draft.marks.length == 1 ? 'Mark' : 'Marks',
          style: context.type.heading,
        ),
      ),
      Text(
        draft.marks.any((mark) => mark.gradeId != null)
            ? 'From Amathuba. Type over one to use yours.'
            : 'Leave it empty while it’s still to come.',
        style: context.type.meta,
      ),
    ],
  );
}

class _MarkField extends StatelessWidget {
  const _MarkField({
    required this.draft,
    required this.mark,
    required this.label,
  });

  final _PartDraft draft;
  final PlanMark mark;
  final String label;

  @override
  Widget build(BuildContext context) {
    final linked = mark.gradeId;
    final grade = draft.grades[linked];
    final instead = grade == null || draft.text(mark.id).isEmpty
        ? null
        : 'Used instead of ${grade.value} in Amathuba.';
    final name = grade?.name ?? mark.name;
    final wrong = draft.wrong(mark.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: RidgeSpace.s,
          children: [
            Expanded(
              child: NumberField(
                label: linked == null || name.isEmpty ? label : name,
                hint: grade?.value ?? '65 or 27/45',
                controller: draft.field(mark.id),
                points: true,
                onChanged: draft.change,
              ),
            ),
            if (draft.marks.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: RidgeRoundButton(
                  icon: PhosphorIconsRegular.trash,
                  label: 'Remove $label',
                  size: 40,
                  color: context.rc.ink2,
                  background: Colors.transparent,
                  onTap: () => draft.change(() => draft.marks.remove(mark)),
                ),
              ),
          ],
        ),
        if (wrong)
          Text(
            'Use a percentage up to 100, or points such as 27/45.',
            style: context.type.meta.copyWith(color: context.rc.signal),
          )
        else if (instead != null)
          Text(instead, style: context.type.meta),
      ],
    );
  }
}
