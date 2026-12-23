import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../app/campus_store.dart';
import '../../../core/campus_clock.dart';
import '../../../data/personal/personal_calendar.dart';
import '../../../data/study/study_exam.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_date_picker.dart';
import '../../../ui/ridge_time_picker.dart';
import '../../personal/personal_words.dart';
import '../marks/course_sheet.dart' show CodeFormatter;
import '../study_controls.dart';

class _ExamDraft extends StudyDraft {
  _ExamDraft(this.day);

  /// Campus date and time.
  DateTime day;
  TimeOfDay time = const TimeOfDay(hour: 9, minute: 0);
  bool dated = false;
  bool saving = false;
  String? error;

  DateTime get start =>
      day.add(Duration(hours: time.hour, minutes: time.minute));
}

/// An exam or a test that Ridge does not know, such as a class test. It is
/// kept in the student's own calendar. Completes when it is saved.
Future<StudyExam?> showExamSheet(BuildContext context, CampusStore store) {
  final now = ClockScope.now(context), today = campusDay(now);
  return showStudyForm<StudyExam, _ExamDraft>(
    context,
    draft: _ExamDraft(today.add(const Duration(days: 14))),
    title: 'Add an exam or test',
    subtitle: 'It goes into your calendar in Ridge',
    builder: (context, draft) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: RidgeSpace.l,
      children: [
        RidgeTextField(
          label: 'Course code',
          hint: 'CSC2002S',
          color: sheetField(context),
          controller: draft.field('code'),
          textInputAction: TextInputAction.next,
          inputFormatters: [
            const CodeFormatter(),
            LengthLimitingTextInputFormatter(12),
          ],
          onChanged: (_) => draft.change(),
        ),
        RidgeTextField(
          label: 'What is it?',
          hint: 'Class test 2',
          color: sheetField(context),
          controller: draft.field('title'),
          inputFormatters: [LengthLimitingTextInputFormatter(80)],
          onChanged: (_) => draft.change(),
        ),
        RidgeBleed(
          amount: RidgeSpace.l,
          child: Column(
            children: [
              RidgeRow(
                icon: PhosphorIconsRegular.calendarBlank,
                title: draft.dated
                    ? dayWords(draft.day, now)
                    : 'Choose the day',
                onTap: () async {
                  final day = await showScheduleDatePicker(
                    context: context,
                    initialDate: draft.day,
                    today: today,
                    firstDate: today,
                    confirmLabel: 'Use this day',
                  );
                  if (day == null || !context.mounted) return;
                  draft.change(() {
                    draft.day = campusDay(day);
                    draft.dated = true;
                  });
                },
              ),
              RidgeRow(
                icon: PhosphorIconsRegular.clock,
                title:
                    'Starts at ${clockOf(draft.time.hour * 60 + draft.time.minute)}',
                onTap: () async {
                  final time = await showRidgeTimePicker(
                    context: context,
                    initialTime: draft.time,
                  );
                  if (time == null || !context.mounted) return;
                  draft.change(() => draft.time = time);
                },
              ),
            ],
          ),
        ),
        if (draft.error != null) RidgeNote(draft.error!, tone: RidgeTone.error),
      ],
    ),
    footer: (context, draft) {
      final code = draft.text('code'), title = draft.text('title');
      final late = draft.dated && !draft.start.isAfter(now);
      return RidgeButton(
        label: late ? 'That time has passed' : 'Add and plan',
        expand: true,
        loading: draft.saving,
        onPressed: !draft.dated || late || code.isEmpty && title.isEmpty
            ? null
            : () async {
                draft.change(() {
                  draft.saving = true;
                  draft.error = null;
                });
                final calendar = store.personal;
                final entry = StudyExam(
                  course: code,
                  title: title,
                  start: campusInstant(draft.start),
                ).toEntry(calendar);
                try {
                  await calendar.saveEntry(entry);
                  if (!context.mounted) return;
                  Navigator.pop(
                    context,
                    StudyExam.typedIn(calendar)
                        .where((exam) => exam.entryId == entry.id)
                        .firstOrNull,
                  );
                } on PersonalSaveException catch (failure) {
                  if (!context.mounted) return;
                  draft.change(() {
                    draft.saving = false;
                    draft.error = failure.message;
                  });
                }
              },
      );
    },
  );
}
