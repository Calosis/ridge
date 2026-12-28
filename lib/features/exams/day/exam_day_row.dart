import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../app/campus_store.dart';
import '../../../data/portal/student_models.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_navigation.dart';
import 'exam_day_page.dart';

/// The way from an exam that is still to come to the page of its day.
class ExamDayRow extends StatelessWidget {
  const ExamDayRow({super.key, required this.store, required this.exam});

  final CampusStore store;
  final StudentEvent exam;

  @override
  Widget build(BuildContext context) {
    final start = uctTime(exam.start!);
    return RidgeRow(
      title: 'Exam day',
      subtitle: 'The way there, and what to bring',
      subtitleLines: 2,
      icon: PhosphorIconsDuotone.listChecks,
      onTap: () => ridgePush<void>(
        context,
        ExamDayPage(
          store: store,
          day: DateTime.utc(start.year, start.month, start.day),
        ),
      ),
    );
  }
}
