import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/study/mark_plan.dart';
import '../../../data/study/mark_plan_store.dart' show newStudyId;
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../study_controls.dart';

/// Codes are written in capitals everywhere at UCT.
class CodeFormatter extends TextInputFormatter {
  const CodeFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue old,
    TextEditingValue now,
  ) => now.copyWith(text: now.text.toUpperCase());
}

/// A course by hand, for a visitor or one that is not in Amathuba.
Future<MarkPlan?> showCourseSheet(BuildContext context, [MarkPlan? plan]) =>
    showStudyForm<MarkPlan, StudyDraft>(
      context,
      draft: StudyDraft()
        ..field('code', plan?.code ?? '')
        ..field('title', plan?.title ?? ''),
      title: plan == null ? 'Add a course' : 'Edit course',
      builder: (context, draft) => Column(
        spacing: RidgeSpace.l,
        children: [
          RidgeTextField(
            label: 'Course code',
            hint: 'CSC2002S',
            color: sheetField(context),
            controller: draft.field('code'),
            autofocus: plan == null,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              const CodeFormatter(),
              LengthLimitingTextInputFormatter(12),
            ],
            onChanged: (_) => draft.change(),
          ),
          RidgeTextField(
            label: 'Name',
            hint: 'Optional',
            color: sheetField(context),
            controller: draft.field('title'),
            inputFormatters: [LengthLimitingTextInputFormatter(80)],
            onChanged: (_) => draft.change(),
          ),
        ],
      ),
      footer: (context, draft) {
        final code = draft.text('code'), title = draft.text('title');
        return RidgeButton(
          label: plan == null ? 'Add course' : 'Save',
          expand: true,
          onPressed: code.isEmpty && title.isEmpty
              ? null
              : () => Navigator.pop(
                  context,
                  (plan ?? MarkPlan(id: newStudyId())).copyWith(
                    code: code,
                    title: title,
                  ),
                ),
        );
      },
    );
