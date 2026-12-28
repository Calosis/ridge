import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../marks/mark_book.dart' show percentText;
import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../../../core/campus_clock.dart';
import '../../../data/amathuba/assignment_deadline.dart';
import '../../../data/portal/student_models.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../learning_content.dart';
import '../learning_course_components.dart';
import '../learning_web_button.dart';
import '../reading/learning_prose.dart';
import '../reading/lecturer_html.dart';
import 'activity_parts.dart';
import 'amathuba_assignments_pane.dart' show workSheetOf;
import 'assignment_standing.dart';
import 'learning_file_row.dart';
import 'work_header.dart';

/// One assignment: where it stands, on the wall over its desk. On paper below
/// what came back, the receipt, the conditions, the instructions and files.
class AmathubaAssignmentPage extends StatefulWidget {
  const AmathubaAssignmentPage({
    super.key,
    required this.orgUnitId,
    required this.assignment,
    this.client,
    this.courseSeed,
    this.onStatus,
  });

  final OrgUnit orgUnitId;
  final AmathubaAssignment assignment;
  final AmathubaClient? client;

  /// Chooses the header's pigment and ridge. Plain paper without it.
  final String? courseSeed;

  /// Tells a list beside or under this page what Amathuba says now.
  final ValueChanged<List<AmathubaAssignmentRecord>>? onStatus;

  @override
  State<AmathubaAssignmentPage> createState() => _AmathubaAssignmentPageState();
}

class _AmathubaAssignmentPageState extends State<AmathubaAssignmentPage> {
  AmathubaClient get api => widget.client ?? AmathubaClient.instance;

  List<AmathubaAssignmentRecord>? records;
  String? error;

  /// Amathuba does not let Ridge see it, whoever asks how often.
  bool refused = false;
  bool loading = true;
  bool? _current;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load(preferCached: true));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Back from Amathuba, where the student may just have handed in.
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (_current == false && current) unawaited(_load());
    _current = current;
  }

  @override
  void didUpdateWidget(covariant AmathubaAssignmentPage old) {
    super.didUpdateWidget(old);
    if (old.assignment.id != widget.assignment.id ||
        old.orgUnitId != widget.orgUnitId ||
        old.client != widget.client) {
      records = null;
      error = null;
      loading = true;
      unawaited(_load(preferCached: true));
    }
  }

  Future<void> _load({bool preferCached = false, bool asked = false}) async {
    final request = ++_request;
    List<AmathubaAssignmentRecord>? result;
    Object? failure;
    try {
      result = await api.assignmentRecords(
        widget.orgUnitId,
        widget.assignment.id,
        preferCached: preferCached,
      );
    } catch (e) {
      failure = e;
    }
    if (!mounted || request != _request) return;

    setState(() {
      loading = false;
      records = result ?? records;
      error = failure != null && records == null
          ? learningError(failure)
          : null;
      refused = failure != null && troubleOf(failure) == Trouble.notAllowed;
    });
    if (failure != null && error == null && asked) {
      showLearningTrouble(
        context,
        failure,
        onRetry: () {
          if (mounted) _retry();
        },
      );
    }
    if (result != null) widget.onStatus?.call(result);
  }

  void _retry() {
    setState(() {
      loading = true;
      error = null;
    });
    unawaited(_load(asked: true));
  }

  Widget _file(
    LearningFile file, {
    String? submissionId,
    AmathubaAssignmentRecord? feedbackRecord,
  }) => LearningFileRow(
    key: ValueKey((submissionId, feedbackRecord?.entityId, file.id)),
    file: file,
    client: api,
    path: () => api.assignmentFilePath(
      widget.orgUnitId,
      widget.assignment.id,
      file,
      submissionId: submissionId,
      feedbackRecord: feedbackRecord,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final assignment = widget.assignment;
    final seed = widget.courseSeed;
    final now = ClockScope.now(context);
    final records = this.records;
    final receipt = records == null ? null : AssignmentReceipt.of(records);
    final released = [
      for (final record in records ?? const <AmathubaAssignmentRecord>[])
        if (record.score != null ||
            !lecturerHtmlIsEmpty(record.feedback) ||
            record.feedbackFiles.isNotEmpty)
          record,
    ];
    final submissions =
        [
          for (final record in records ?? const <AmathubaAssignmentRecord>[])
            ...record.submissions,
        ]..sort((a, b) {
          final first = a.date, second = b.date;
          if (first == null || second == null) return first == null ? 1 : -1;
          return second.compareTo(first);
        });
    final hasInstructions = !lecturerHtmlIsEmpty(assignment.instructions);
    final settled = receipt?.settled ?? false;
    final opened =
        assignment.start == null || !uctTime(assignment.start!).isAfter(now);
    final canHandIn =
        receipt?.state == ReceiptState.none &&
        released.isEmpty &&
        opened &&
        assignmentStage(assignment, receipt, now).open;
    final header = WorkHeader.of(
      context,
      assignment: assignment,
      receipt: receipt,
      marked: released.any((record) => record.score != null),
      sheet: workSheetOf(assignment, receipt, now),
      seed: seed,
      now: now,
    );
    // Slots stay in place while records arrive, so a download that is running
    // in one of them is never interrupted.
    return RidgePage(
      title: assignment.name,
      longTitle: true,
      paint: seed == null ? null : context.rc.coursePaint(seed),
      seed: seed,
      header: header.words,
      scene: header.scene,
      onRefresh: () => _load(asked: true),
      refreshLabel: 'Checking your submission',
      bottomBar: ActivityReveal(
        visible: canHandIn,
        child: RidgeActionBar(
          child: _HandIn(
            assignment: assignment,
            now: now,
            button: LearningWebButton(
              orgUnitId: widget.orgUnitId,
              tool: 'Assignments',
              label: 'Open Amathuba to hand in',
              padding: EdgeInsets.zero,
            ),
          ),
        ),
      ),
      children: [
        const SizedBox(height: RidgeSpace.s),
        // What came back, then what Amathuba has, then the rest.
        ActivityReveal(
          visible: released.isNotEmpty,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final record in released)
                Padding(
                  padding: const EdgeInsets.only(bottom: RidgeSpace.l),
                  child: _Returned(
                    client: api,
                    record: record,
                    outOf: assignment.denominator,
                    files: [
                      for (final file in record.feedbackFiles)
                        _file(file, feedbackRecord: record),
                    ],
                  ),
                ),
            ],
          ),
        ),
        ActivityReveal(
          visible: receipt?.state == ReceiptState.submitted,
          child: Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.l),
            child: AssignmentReceiptCard(
              dated: receipt?.date != null,
              submissions: submissions.length,
              files: submissions.fold(0, (sum, it) => sum + it.files.length),
              handedIn: [
                for (final (index, submission) in submissions.indexed)
                  // One without files or words is said by the line above.
                  if (submissions.length > 1 ||
                      submission.files.isNotEmpty ||
                      !lecturerHtmlIsEmpty(submission.comment) ||
                      assignment.group && submission.author.isNotEmpty)
                    _Submission(
                      key: ValueKey(submission.id),
                      first: index == 0,
                      client: api,
                      submission: submission,
                      // One submission is what stands above it.
                      dated: submissions.length > 1,
                      signed: assignment.group,
                      files: [
                        for (final file in submission.files)
                          _file(file, submissionId: submission.id),
                      ],
                    ),
              ],
            ),
          ),
        ),
        AssignmentStanding(
          assignment: assignment,
          receipt: receipt,
          marked: released.any((record) => record.score != null),
          error: records == null && !loading ? error : null,
          refused: refused,
          onRetry: _retry,
        ),
        // Marked work is about the feedback: the brief waits behind its name.
        // Before that it is open to read, and folded once it is handed in.
        if (!hasInstructions)
          const SizedBox.shrink()
        else if (released.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.l),
            child: RidgeFolds([
              RidgeFold(
                title: 'Instructions',
                icon: PhosphorIconsDuotone.notebook,
                child: _instructions,
              ),
            ]),
          )
        else
          Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.l),
            child: RidgeReading(
              key: ValueKey(settled),
              title: 'Instructions',
              folds: settled,
              child: _instructions,
            ),
          ),
        if (assignment.files.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(
              top: hasInstructions ? RidgeSpace.m : RidgeSpace.l,
            ),
            child: RidgeGroup(
              children: [for (final file in assignment.files) _file(file)],
            ),
          )
        else
          const SizedBox.shrink(),
        if (!canHandIn)
          LearningWebButton.row(
            orgUnitId: widget.orgUnitId,
            tool: 'Assignments',
          ),
      ],
    );
  }

  Widget get _instructions => LearningProse(
    widget.assignment.instructions,
    client: api,
    known: '${widget.courseSeed ?? ''} ${widget.assignment.name}',
  );
}

/// The way to hand in. With room to spare the deadline stays next to it, so it
/// is still there when a long brief has been scrolled.
class _HandIn extends StatelessWidget {
  const _HandIn({
    required this.assignment,
    required this.now,
    required this.button,
  });

  final AmathubaAssignment assignment;
  final DateTime now;
  final Widget button;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < 520 || largeText(context)) return button;

      final due = assignment.due, close = assignment.close;
      final past = due != null && uctTime(due).isBefore(now);
      return Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  due == null
                      ? 'No due date'
                      : past && close != null
                      ? 'Closes ${inSentence(plainDeadline(close, now))}'
                      : '${past ? 'Was due' : 'Due'} ${inSentence(plainDeadline(due, now))}',
                  style: context.type.lead,
                ),
                Text('No submission on Amathuba', style: context.type.meta),
              ],
            ),
          ),
          const SizedBox(width: RidgeSpace.l),
          SizedBox(width: 272, child: button),
        ],
      );
    },
  );
}

/// One thing that was handed in: its files, and the comment sent with them.
class _Submission extends StatelessWidget {
  const _Submission({
    super.key,
    required this.client,
    required this.submission,
    required this.first,
    required this.dated,
    required this.signed,
    required this.files,
  });

  final AmathubaClient client;
  final AmathubaSubmission submission;

  /// Right under the line of the receipt.
  final bool first;
  final bool dated;

  /// Says who handed it in, which in a group can be anybody.
  final bool signed;
  final List<Widget> files;

  @override
  Widget build(BuildContext context) {
    final date = submission.date;
    final words = [
      if (dated)
        Text(
          date == null
              ? 'No submission date'
              : fullDeadline(date, ClockScope.now(context)),
          style: context.type.label,
        ),
      if (signed && submission.author.isNotEmpty)
        Text('By ${submission.author}', style: context.type.meta),
      if (!lecturerHtmlIsEmpty(submission.comment))
        LearningProse(submission.comment, client: client),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (words.isNotEmpty) ...[
          if (!first)
            Divider(
              indent: RidgeSpace.l,
              color: context.rc.line.withValues(alpha: .7),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              RidgeSpace.l,
              RidgeSpace.m,
              RidgeSpace.l,
              RidgeSpace.m,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: words,
            ),
          ),
        ],
        _Files(files, ruled: !first || words.isNotEmpty),
      ],
    );
  }
}

/// What came back: the mark, what the marker wrote, and their files.
class _Returned extends StatelessWidget {
  const _Returned({
    required this.client,
    required this.record,
    required this.outOf,
    required this.files,
  });

  final AmathubaClient client;
  final AmathubaAssignmentRecord record;
  final num? outOf;
  final List<Widget> files;

  @override
  Widget build(BuildContext context) {
    final score = record.score;
    final spoken = !lecturerHtmlIsEmpty(record.feedback);
    return RidgeCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (score != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
              child: _Mark(score: score, outOf: outOf),
            ),
          if (score != null && (spoken || files.isNotEmpty))
            Divider(
              indent: 18,
              endIndent: 18,
              color: context.rc.line.withValues(alpha: .7),
            ),
          if (spoken || files.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, RidgeSpace.l, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Semantics(
                    container: true,
                    header: true,
                    child: Text('Feedback', style: context.type.lead),
                  ),
                  if (spoken) LearningProse(record.feedback, client: client),
                ],
              ),
            ),
          _Files(files),
        ],
      ),
    );
  }
}

/// Files under the words they belong to, on the same card.
class _Files extends StatelessWidget {
  const _Files(this.files, {this.ruled = true});

  final List<Widget> files;

  /// Whether a line parts the first from what stands above it.
  final bool ruled;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, file) in files.indexed) ...[
        if (index > 0 || ruled)
          Divider(
            indent: index == 0 ? RidgeSpace.l : 68,
            color: context.rc.line.withValues(alpha: .7),
          ),
        file,
      ],
    ],
  );
}

/// The released mark. The ring draws itself while the figure counts up, once.
class _Mark extends StatelessWidget {
  const _Mark({required this.score, required this.outOf});

  final num score;
  final num? outOf;

  @override
  Widget build(BuildContext context) {
    final outOf = this.outOf;
    final share = outOf == null || outOf <= 0 ? null : score / outOf;
    final large = largeText(context);
    return Semantics(
      container: true,
      label:
          'Mark: ${markText(score)}${outOf == null ? '' : ' out of ${markText(outOf)}'}',
      excludeSemantics: true,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your mark',
                  style: context.type.label.copyWith(color: context.rc.ink2),
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: markText(score),
                        style: context.type.figure(large ? 42 : 58),
                      ),
                      if (outOf != null)
                        TextSpan(
                          // Stays together where the line has to break.
                          text: ' out\u00A0of\u00A0${markText(outOf)}',
                          style: context.type.heading,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (share != null) ...[
            const SizedBox(width: RidgeSpace.m),
            RepaintBoundary(
              child: RidgeRing(
                size: 78,
                stroke: 7,
                progress: share,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    // Never rounded: 52.5% is not 53.
                    child: RidgeCount(
                      share * 100,
                      size: 22,
                      suffix: '%',
                      decimals: percentText(share * 100).contains('.') ? 1 : 0,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
