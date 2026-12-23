import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/amathuba/amathuba_learning.dart';
import '../../../data/study/mark_plan.dart';
import '../../../data/study/mark_plan_store.dart' show newStudyId;
import '../../../data/study/uct_marks.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../study_controls.dart';

const _usual = [
  'Exam',
  'Class test',
  'Assignment',
  'Essay',
  'Tutorials',
  'Practicals',
  'Project',
];

/// "Class test 1" from "Class test 1 (20%)".
String partName(String mark) {
  final name = mark
      .replaceAll(RegExp(r'[(\[]?\s*\d{1,2}(?:[.,]\d+)?\s*%\s*[)\]]?'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'[\s:,–-]+$'), '')
      .trim();
  return name.isEmpty ? mark.trim() : name;
}

/// Marks in Amathuba that are not in any part of [plan] yet.
List<AmathubaGrade> looseGrades(MarkPlan plan, List<AmathubaGrade> grades) {
  final linked = {
    for (final part in plan.parts)
      for (final mark in part.marks) mark.gradeId,
  };
  return [
    for (final grade in grades)
      if (!linked.contains(grade.id)) grade,
  ];
}

typedef _Line = ({String id, String name, String? mark, double? suggested});

class _WeightsDraft extends StudyDraft {
  _WeightsDraft(this.plan, List<AmathubaGrade> grades)
    : grades = looseGrades(plan, grades) {
    for (final part in plan.parts) {
      if (!part.counts) continue;
      final weight = part.weight;
      field(
        part.id,
        weight == null ? '' : markText(weight).replaceAll('%', ''),
      );
    }
  }

  final MarkPlan plan;
  final List<AmathubaGrade> grades;

  /// Parts that were added here: their id and name.
  final added = <(String, String)>[];

  List<_Line> get lines => [
    for (final part in plan.parts)
      if (part.counts)
        (id: part.id, name: part.name, mark: null, suggested: null),
    for (final grade in grades)
      (
        id: grade.id,
        name: partName(grade.name),
        mark: grade.value,
        suggested: weightInName(grade.name),
      ),
    for (final (id, name) in added)
      (id: id, name: name, mark: null, suggested: null),
  ];

  bool wrong(String id) => text(id).isNotEmpty && readPercent(text(id)) == null;

  double? weight(String id) => readPercent(text(id));

  double get total =>
      lines.fold(0, (sum, line) => sum + (weight(line.id) ?? 0));

  bool get valid => !lines.any((line) => wrong(line.id));

  void add(String name) => change(() {
    final same = lines.where((line) => line.name.startsWith(name)).length;
    added.add((newStudyId(), same == 0 ? name : '$name ${same + 1}'));
  });

  MarkPlan get result => plan.copyWith(
    parts: [
      for (final part in plan.parts)
        part.counts ? part.copyWith(weight: () => weight(part.id)) : part,
      // One without a weight stays out, and is offered on the page.
      for (final grade in grades)
        if (weight(grade.id) case final weight?)
          CoursePart(
            id: newStudyId(),
            name: partName(grade.name),
            weight: weight,
            marks: [
              PlanMark(id: newStudyId(), name: grade.name, gradeId: grade.id),
            ],
          ),
      for (final (id, name) in added)
        CoursePart(id: id, name: name, weight: weight(id)),
    ],
  );
}

/// All weights in one go, from the course outline. Returns the changed plan.
Future<MarkPlan?> showWeightsSheet(
  BuildContext context,
  MarkPlan plan,
  List<AmathubaGrade> grades,
) => showStudyForm<MarkPlan, _WeightsDraft>(
  context,
  draft: _WeightsDraft(plan, grades),
  title: 'What does each part count?',
  subtitle: 'Your course outline has the percentages',
  builder: (context, draft) {
    final lines = draft.lines;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, line) in lines.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.m),
            child: _WeightLine(
              line: line,
              draft: draft,
              last: index == lines.length - 1,
            ),
          ),
        const SizedBox(height: RidgeSpace.xs),
        Text(
          lines.isEmpty ? 'Add the parts of the course' : 'Still to come',
          style: context.type.label,
        ),
        const SizedBox(height: RidgeSpace.s),
        Wrap(
          spacing: RidgeSpace.s,
          runSpacing: RidgeSpace.s,
          children: [
            for (final name in _usual)
              RidgeChip(
                name,
                icon: PhosphorIconsBold.plus,
                selected: false,
                onSelected: () => draft.add(name),
              ),
          ],
        ),
      ],
    );
  },
  footer: (context, draft) {
    final total = draft.total;
    final over = total > 100.05;
    final sum = markText(total).replaceAll('%', '');
    return Row(
      spacing: RidgeSpace.l,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(
                '$sum of 100%',
                style: context.type.lead.copyWith(
                  color: over ? context.rc.signal : null,
                ),
              ),
              RidgeBar(
                progress: (total / 100).clamp(0, 1),
                color: over ? context.rc.signal : null,
              ),
            ],
          ),
        ),
        RidgeButton(
          label: 'Save',
          onPressed: draft.valid && draft.lines.isNotEmpty
              ? () => Navigator.pop(context, draft.result)
              : null,
        ),
      ],
    );
  },
);

class _WeightLine extends StatelessWidget {
  const _WeightLine({
    required this.line,
    required this.draft,
    required this.last,
  });

  final _Line line;
  final _WeightsDraft draft;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final suggested = line.suggested;
    final offer = suggested != null && draft.text(line.id).isEmpty;
    return Row(
      spacing: RidgeSpace.m,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(line.name, style: context.type.lead),
              if (line.mark case final mark?)
                Text('$mark in Amathuba', style: context.type.meta),
              if (offer)
                RidgeButton(
                  label: 'Use ${markText(suggested)} from its name',
                  variant: RidgeButtonStyle.quiet,
                  small: true,
                  onPressed: () => draft.change(
                    () =>
                        draft.field(line.id).text = markText(suggested)
                            .replaceAll('%', ''),
                  ),
                ),
            ],
          ),
        ),
        PercentBox(
          label: 'Weight of ${line.name}',
          controller: draft.field(line.id),
          wrong: draft.wrong(line.id),
          last: last,
          onChanged: draft.change,
        ),
      ],
    );
  }
}
