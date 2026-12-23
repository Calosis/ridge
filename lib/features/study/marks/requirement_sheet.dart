import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/study/mark_plan.dart';
import '../../../data/study/uct_marks.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../study_controls.dart';

typedef RequirementEdit = ({DpRequirement? rule});

class _RuleDraft extends StudyDraft {
  _RuleDraft(this.rule)
    : byMark = rule.text.isEmpty,
      parts = {...rule.partIds} {
    field('text', rule.text);
    final minimum = rule.minimum;
    field(
      'minimum',
      minimum == null ? '' : markText(minimum).replaceAll('%', ''),
    );
  }

  final DpRequirement rule;
  bool byMark;
  final Set<String> parts;

  bool get wrong =>
      text('minimum').isNotEmpty && readPercent(text('minimum')) == null;

  bool get valid => byMark
      ? readPercent(text('minimum')) != null && parts.isNotEmpty
      : text('text').isNotEmpty;

  DpRequirement get result => byMark
      ? DpRequirement(
          id: rule.id,
          minimum: readPercent(text('minimum')),
          partIds: [...parts],
        )
      : DpRequirement(id: rule.id, text: text('text'), met: rule.met);
}

/// A DP requirement, in the words of the course outline.
Future<RequirementEdit?> showRequirementSheet(
  BuildContext context,
  DpRequirement rule, {
  required List<CoursePart> parts,
  bool isNew = false,
}) => showStudyForm<RequirementEdit, _RuleDraft>(
  context,
  draft: _RuleDraft(rule),
  title: isNew ? 'Add a DP requirement' : 'DP requirement',
  subtitle:
      'What you need before you may write the exam. Your course outline has '
      'it.',
  builder: (context, draft) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: RidgeSpace.l,
    children: [
      RidgeSegment<bool>(
        value: draft.byMark,
        values: const {true: 'A mark', false: 'Something else'},
        onChanged: (value) => draft.change(() => draft.byMark = value),
      ),
      if (draft.byMark) ...[
        NumberField(
          label: 'At least, %',
          controller: draft.field('minimum'),
          error: draft.wrong ? 'A percentage from 0 to 100' : null,
          onChanged: draft.change,
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: RidgeSpace.s,
          children: [
            Text('On average across', style: context.type.label),
            if (parts.isEmpty)
              Text(
                'Add the parts of the course first.',
                style: context.type.meta,
              ),
            Wrap(
              spacing: RidgeSpace.s,
              runSpacing: RidgeSpace.s,
              children: [
                for (final part in parts)
                  RidgeChip(
                    part.name,
                    selected: draft.parts.contains(part.id),
                    onSelected: () => draft.change(
                      () => draft.parts.remove(part.id)
                          ? null
                          : draft.parts.add(part.id),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ] else
        RidgeTextField(
          label: 'What you must do',
          hint: 'Hand in every practical',
          helper: 'You tick it off yourself.',
          controller: draft.field('text'),
          maxLength: 120,
          color: sheetField(context),
          onChanged: (_) => draft.change(),
        ),
      if (!isNew)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: RidgeButton(
            label: 'Remove',
            icon: PhosphorIconsRegular.trash,
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: () =>
                Navigator.pop<RequirementEdit>(context, (rule: null)),
          ),
        ),
    ],
  ),
  footer: (context, draft) => RidgeButton(
    label: isNew ? 'Add' : 'Save',
    expand: true,
    onPressed: draft.valid
        ? () => Navigator.pop<RequirementEdit>(context, (rule: draft.result))
        : null,
  ),
);
