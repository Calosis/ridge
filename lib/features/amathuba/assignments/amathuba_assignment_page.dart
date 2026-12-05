import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../../../core/campus_clock.dart';
import '../../../data/mail/mail_download.dart';
import '../../../data/portal/student_models.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/campus_landscape.dart';
import '../../../ui/ridge_components.dart';
import '../learning_content.dart';
import '../learning_course_components.dart';
import '../learning_web_button.dart';

class AmathubaAssignmentPage extends StatelessWidget {
  const AmathubaAssignmentPage({
    super.key,
    required this.orgUnitId,
    required this.assignment,
    this.client,
  });

  final String orgUnitId;
  final AmathubaAssignment assignment;
  final AmathubaClient? client;

  @override
  Widget build(BuildContext context) {
    final api = client ?? AmathubaClient.instance;
    final now = ClockScope.now(context).subtract(const Duration(hours: 2));
    final closed = assignment.close?.isBefore(now) ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('Assignment')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: coursePagePadding,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  CourseMeta(
                    assignment.group
                        ? 'Group assignment'
                        : 'Individual assignment',
                  ),
                  if (closed)
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: context.rc.sunk,
                        shape: const StadiumBorder(),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        child: CourseMeta('Closed'),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              CourseHeading(assignment.name, size: 33),
              _AssignmentSchedule(assignment: assignment),
              if (assignment.instructions.isNotEmpty ||
                  assignment.files.isNotEmpty) ...[
                const SizedBox(height: 24),
                const CourseHeading('Instructions', size: 24),
                CourseSurface(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (assignment.instructions.isNotEmpty)
                        nativeLearningHtml(context, assignment.instructions),
                      for (final file in assignment.files)
                        _LearningFileButton(
                          file: file,
                          client: api,
                          path: () => api.assignmentFilePath(
                            orgUnitId,
                            assignment.id,
                            file,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              const CourseHeading('Submission & feedback', size: 24),
              _AssignmentReceipts(
                orgUnitId: orgUnitId,
                assignment: assignment,
                client: api,
              ),
              LearningWebButton(orgUnitId: orgUnitId, tool: 'Assignments'),
            ],
          ),
        ),
      ),
    );
  }
}

class _AssignmentSchedule extends StatelessWidget {
  const _AssignmentSchedule({required this.assignment});

  final AmathubaAssignment assignment;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final due = assignment.due;
    final localDue = due == null ? null : uctTime(due);
    final closesAtDeadline =
        due != null && assignment.close?.isAtSameMomentAs(due) == true;
    final availability = [
      if (assignment.start case final start?) ('Starts', uctTime(start)),
      if (!closesAtDeadline && assignment.close != null)
        ('Closes', uctTime(assignment.close!)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CourseMeta(
                localDue == null
                    ? 'No due date'
                    : closesAtDeadline
                    ? 'Due date and closing time'
                    : 'Due date',
              ),
              if (localDue != null) ...[
                const SizedBox(height: 7),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    Text(
                      _assignmentDate(localDue),
                      style: RidgeType.display(26, color: c.ink),
                    ),
                    Text(
                      _assignmentTime(context, localDue),
                      style: RidgeType.mono(size: 14, color: c.ink),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (availability.isNotEmpty) ...[
          const Divider(height: 1),
          Table(
            columnWidths: const {0: IntrinsicColumnWidth()},
            children: [
              for (final (label, local) in availability)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        top: 10,
                        end: 16,
                      ),
                      child: CourseMeta(label),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          CourseMeta(_assignmentDate(local), color: c.ink),
                          CourseMeta(_assignmentTime(context, local)),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ],
    );
  }
}

String _assignmentDate(DateTime local) {
  final day = campusDays[local.weekday - 1].substring(0, 3);
  final month = campusMonths[local.month - 1].substring(0, 3);
  return '$day, ${local.day} $month ${local.year}';
}

String _assignmentTime(BuildContext context, DateTime local) =>
    '${TimeOfDay.fromDateTime(local).format(context)} SAST';

class _AssignmentTimeSlot extends StatelessWidget {
  const _AssignmentTimeSlot({required this.label, required this.date});

  final String label;
  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final local = date == null ? null : uctTime(date!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: c.ink2,
          ),
        ),
        if (local != null) ...[
          const SizedBox(height: 4),
          Text(
            '${MaterialLocalizations.of(context).formatMediumDate(local)}, ${local.year}',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: c.ink,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            _assignmentTime(context, local),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: c.ink2,
            ),
          ),
        ],
      ],
    );
  }
}

class _AssignmentReceipts extends StatefulWidget {
  const _AssignmentReceipts({
    required this.orgUnitId,
    required this.assignment,
    required this.client,
  });

  final String orgUnitId;
  final AmathubaAssignment assignment;
  final AmathubaClient client;

  @override
  State<_AssignmentReceipts> createState() => _AssignmentReceiptsState();
}

class _AssignmentReceiptsState extends State<_AssignmentReceipts> {
  late Future<List<AmathubaAssignmentRecord>> records = load(
    preferCached: true,
  );

  Future<List<AmathubaAssignmentRecord>> load({bool preferCached = false}) =>
      widget.client.assignmentRecords(
        widget.orgUnitId,
        widget.assignment.id,
        preferCached: preferCached,
      );

  @override
  Widget build(
    BuildContext context,
  ) => FutureBuilder<List<AmathubaAssignmentRecord>>(
    future: records,
    builder: (context, snapshot) {
      final c = context.rc;
      if (snapshot.connectionState != ConnectionState.done) {
        return const CourseSurface(
          padding: EdgeInsets.all(16),
          child: Center(child: RidgeLoader()),
        );
      }
      if (snapshot.hasError) {
        return CourseSurface(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  RidgeGlyph(Icons.info_outline, color: c.ink2, size: 32),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Submission status unavailable',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              CourseMeta(learningError(snapshot.error!)),
              const SizedBox(height: 20),
              RidgeButton(
                label: 'Retry submission status',
                icon: Icons.refresh_rounded,
                variant: RidgeButtonStyle.outline,
                onPressed: () {
                  final next = load();
                  setState(() {
                    records = next;
                  });
                },
              ),
            ],
          ),
        );
      }
      if (!snapshot.hasData) return const Center(child: RidgeLoader());
      final items = snapshot.data!;
      final submitted = items.any((r) => r.submitted);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CourseSurface(
            child: CourseListRow(
              leading: RidgeGlyph(
                submitted ? Icons.check_rounded : Icons.receipt_long_outlined,
                color: submitted ? c.fynbos : c.ink2,
              ),
              title: submitted ? 'Submitted' : 'No submission recorded',
              details: [
                if (items.isEmpty)
                  const CourseMeta(
                    'Amathuba has no submission receipt or published feedback for you here.',
                  ),
              ],
            ),
          ),
          for (final record in items) ...[
            if (record.completed case final date?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: CourseSurface(
                  padding: const EdgeInsets.all(16),
                  child: _AssignmentTimeSlot(label: 'Completed', date: date),
                ),
              ),
            for (final submission in record.submissions)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: CourseSurface(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _AssignmentTimeSlot(
                        label: submission.date == null
                            ? 'Submission date unavailable'
                            : 'Submitted on',
                        date: submission.date,
                      ),
                      if (submission.author.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        CourseMeta('By ${submission.author}'),
                      ],
                      if (submission.comment.isNotEmpty)
                        nativeLearningHtml(context, submission.comment),
                      for (final file in submission.files)
                        _LearningFileButton(
                          file: file,
                          client: widget.client,
                          path: () => widget.client.assignmentFilePath(
                            widget.orgUnitId,
                            widget.assignment.id,
                            file,
                            submissionId: submission.id,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            const CourseSection('Lecturer feedback'),
            CourseSurface(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (record.score != null) ...[
                    Text(
                      'Mark: ${record.score}${widget.assignment.denominator == null ? '' : ' / ${widget.assignment.denominator}'}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (record.feedback.isNotEmpty) const SizedBox(height: 8),
                  ],
                  if (record.feedback.isNotEmpty)
                    nativeLearningHtml(context, record.feedback),
                  if (record.feedback.isEmpty &&
                      record.score == null &&
                      record.feedbackFiles.isEmpty)
                    const CourseMeta('No feedback has been published.'),
                  for (final file in record.feedbackFiles)
                    _LearningFileButton(
                      file: file,
                      client: widget.client,
                      path: () => widget.client.assignmentFilePath(
                        widget.orgUnitId,
                        widget.assignment.id,
                        file,
                        feedbackRecord: record,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

class _LearningFileButton extends StatefulWidget {
  const _LearningFileButton({
    required this.file,
    required this.client,
    required this.path,
  });

  final LearningFile file;
  final AmathubaClient client;
  final Future<String> Function() path;

  @override
  State<_LearningFileButton> createState() => _LearningFileButtonState();
}

class _LearningFileButtonState extends State<_LearningFileButton> {
  bool busy = false;
  String? message;

  Future<void> download() async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final file = await widget.client.downloadLearningFile(
        await widget.path(),
      );
      if (!mounted) return;
      final saved = await saveMailAttachment(
        widget.file.name,
        file.contentType,
        file.bytes,
      );
      if (mounted) {
        setState(() => message = saved ? 'File saved.' : 'Download cancelled.');
      }
    } catch (e) {
      if (mounted) setState(() => message = learningError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: busy
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(),
                )
              : const Icon(Icons.download_outlined),
          title: Text(widget.file.name),
          subtitle: Text(
            widget.file.size == null
                ? 'Download attachment'
                : '${(widget.file.size! / 1024).toStringAsFixed(1)} KB · Download',
          ),
          onTap: busy ? null : download,
        ),
        if (message != null) Text(message!),
      ],
    ),
  );
}
