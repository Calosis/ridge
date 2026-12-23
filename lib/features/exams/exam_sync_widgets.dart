import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart' show StudentSession;
import '../../core/campus_clock.dart';
import '../../data/exams/exam_details.dart';
import '../../data/exams/exam_sync.dart';
import '../../data/exams/exam_timetable.dart';
import '../../data/freshness.dart';
import '../../data/portal/student_models.dart' show uctTime;
import '../../data/trouble.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../services/uct_web_page.dart';
import '../student/student_login_page.dart';
import 'exam_dates.dart';

/// Opens UCT's own timetable. A page read there replaces the saved exams, as
/// long as the same account is still signed in.
Future<void> openOfficialExams(BuildContext context, ExamSync sync) async {
  final generation = sync.portal.generation;
  sync.beginInteraction();
  try {
    await ridgePush<void>(
      context,
      UctWebPage(
        title: 'UCT exams',
        url: examStudentUrl,
        onPageHtml: (source) {
          try {
            sync.importPage(source, generation);
          } on FormatException {
            // Only a page with exams on it is one that Ridge should have read.
            if (mentionsExams(source)) rethrow;
          }
        },
      ),
    );
  } finally {
    sync.endInteraction();
  }
}

/// Signs in when needed, then checks for exams. Falls back to UCT's own page
/// when it asks for confirmation, or straight away when [official] is set.
Future<void> connectExams(
  BuildContext context,
  ExamSync sync, {
  bool official = false,
}) async {
  final portal = sync.portal;
  // Someone who is signed in and has no connection does not sign in again.
  if (portal.session == StudentSession.unconfirmed) await portal.restore();
  if (!context.mounted) return;
  if (portal.session == StudentSession.unconfirmed) {
    showRidgeToast(context, Trouble.offline.words());
    return;
  }
  if (!portal.authenticated) await StudentLoginPage.open(context, portal);
  if (!context.mounted || !sync.portal.authenticated) return;

  if (!official) await sync.refresh();
  // The Exams page asks UCT's question itself.
  if (!context.mounted || !official && sync.agreement != null) return;
  if (official || sync.needsInteraction) {
    await openOfficialExams(context, sync);
  } else {
    _sayWhy(context, sync);
  }
}

/// Looks for changes because the student asked, and says so when it was in
/// vain. After a start without a connection it asks for UCT itself first.
Future<void> refreshExams(BuildContext context, ExamSync sync) async {
  final portal = sync.portal;
  if (portal.session == StudentSession.unconfirmed && !await portal.restore()) {
    if (context.mounted && portal.examsUpdated != null) {
      showRidgeTrouble(context, Trouble.offline);
    }
    return;
  }
  await sync.refresh();
  if (context.mounted) _sayWhy(context, sync);
}

void _sayWhy(BuildContext context, ExamSync sync) {
  if (sync.trouble case final trouble?) {
    showRidgeTrouble(context, trouble, who: ExamSync.who);
  }
}

/// Whether exams are saved that can still mislead somebody. Without them there
/// is nothing to warn about, however little UCT answers. [now] is campus time.
bool examsAhead(ExamSync sync, DateTime now) => upcomingExams(
  sync.portal.examEvents,
  now.subtract(const Duration(hours: 2)),
).isNotEmpty;

/// Why an exam ahead could be wrong here, in one short sentence. Null when it
/// can be relied on, whatever became of the last attempt. [now] is campus time.
String? examTimetableNote(ExamSync sync, DateTime now) {
  final checked = sync.portal.examsUpdated;
  if (!examsAhead(sync, now)) return null;
  if (examTimetableIsStale(checked, now.subtract(const Duration(hours: 2)))) {
    return 'Exam times last updated ${readWhen(uctTime(checked!), now)}';
  }
  if (sync.loading) return null;
  return sync.unlisted ? 'UCT’s own list is empty right now' : null;
}

/// What is wrong with the timetable below, with the one way to fix it. Takes no
/// room while nothing is: when it was updated stands in [ExamSource], at its
/// end.
class ExamSyncPanel extends StatelessWidget {
  const ExamSyncPanel({super.key, required this.sync});

  final ExamSync sync;

  @override
  Widget build(BuildContext context) {
    final note = _note(context);
    return note == null
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.l),
            child: note,
          );
  }

  Widget? _note(BuildContext context) {
    final now = ClockScope.now(context);
    final portal = sync.portal;
    final checked = portal.examsUpdated;
    final ahead = examsAhead(sync, now);
    final old =
        ahead &&
            examTimetableIsStale(
              checked,
              now.subtract(const Duration(hours: 2)),
            )
        ? 'last updated ${readWhen(uctTime(checked!), now)}'
        : null;
    void connect() => connectExams(context, sync);

    if (portal.offline) {
      return checked == null
          ? RidgeOfflineNote(waiting: 'Your exams', onRetry: portal.restore)
          : old == null
          ? null
          : _old(old, 'Try again', portal.restore);
    }
    // The answer is seconds away.
    if (portal.session == StudentSession.unconfirmed) return null;

    final busy = sync.loading || sync.interactive;
    if (!portal.authenticated) {
      return RidgeSignIn.section(
        title: '',
        ended: true,
        message: old != null
            ? 'These exams were $old. Sign in again to see whether they changed.'
            : ahead
            ? 'Sign in again to keep these exams up to date.'
            : 'Sign in again to see new exams when UCT publishes them.',
        onSignIn: busy ? null : connect,
      );
    }
    if (!ahead || sync.agreement != null) return null;
    if (old != null) {
      return sync.needsInteraction
          ? _old(
              old,
              sync.needsSignIn ? 'Sign in again' : 'Check at UCT',
              busy ? null : connect,
            )
          : _old(old, 'Try again', busy ? null : connect);
    }
    if (sync.unlisted && !sync.loading) {
      return RidgeNote(
        'These are the exams Ridge saved. Check with UCT before you rely on them.',
        title: 'UCT’s own list is empty',
        tone: RidgeTone.caution,
        action: 'Check at UCT',
        onAction: busy ? null : () => openOfficialExams(context, sync),
      );
    }
    return null;
  }

  static Widget _old(String age, String action, VoidCallback? onAction) =>
      RidgeNote(
        'Dates, times and venues may have changed since.',
        title: 'Exams $age',
        action: action,
        onAction: onAction,
      );
}

/// How old this is, and the way to UCT's own page for whoever wants to see it
/// there. Nobody needs it to get their exams.
class ExamSource extends StatelessWidget {
  const ExamSource({super.key, required this.sync});

  final ExamSync sync;

  @override
  Widget build(BuildContext context) {
    final checked = sync.portal.examsUpdated;
    return Padding(
      padding: const EdgeInsets.only(top: RidgeSpace.l),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: RidgeSpace.s,
        children: [
          if (checked != null)
            Text(
              examCheckedAt(checked, ClockScope.now(context)),
              style: context.type.meta,
            ),
          RidgeButton(
            label: 'Open UCT’s exam page',
            icon: PhosphorIconsRegular.globeSimple,
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: sync.interactive
                ? null
                : () => connectExams(context, sync, official: true),
          ),
        ],
      ),
    );
  }
}
