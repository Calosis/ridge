import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../data/personal/personal_calendar.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'personal_look.dart';

/// Speaks up about the student's own entries only when there is something to
/// decide or to know: things added before signing in, or a copy on the phone
/// that could not be read. Takes no room otherwise.
class PersonalNotice extends StatelessWidget {
  const PersonalNotice(this.store, {super.key, this.padding = EdgeInsets.zero});

  final CampusStore store;

  /// Around the notice, and gone with it.
  final EdgeInsets padding;

  PersonalCalendar get _calendar => store.personal;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _calendar,
    builder: (context, _) {
      final notices = [
        if (_calendar.problem case final problem?) _problem(context, problem),
        if (_calendar.offersVisitorItems)
          VisitorItems(store: store, onLater: _calendar.leaveVisitorItems),
      ];
      return RidgeResize(
        child: notices.isEmpty
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: padding,
                child: Column(spacing: RidgeSpace.m, children: notices),
              ),
      );
    },
  );

  Widget _problem(BuildContext context, PersonalProblem problem) {
    final (title, message) = switch (problem) {
      PersonalProblem.olderCopy => (
        'Your last change may be missing',
        'Something went wrong on this phone. You see your calendar and tasks '
            'from just before your last change.',
      ),
      PersonalProblem.partlyRead => (
        'Some of your entries or tasks are missing',
        'They were damaged on this phone. Everything else is here.',
      ),
      PersonalProblem.unreadable => (
        'Your entries and tasks won’t open',
        'They were damaged on this phone. Anything you add from now on is '
            'saved.',
      ),
      PersonalProblem.newerVersion => (
        'Update Ridge to change your calendar',
        'You can still see everything here.',
      ),
    };
    return RidgeNote(
      message,
      title: title,
      tone: RidgeTone.caution,
      onDismiss: problem == PersonalProblem.newerVersion
          ? null
          : () => _attempt(context, _calendar.acknowledgeProblem),
    );
  }
}

/// Entries and tasks from before the student signed in, with the choice to
/// bring them into the account.
class VisitorItems extends StatefulWidget {
  const VisitorItems({super.key, required this.store, this.onLater});

  final CampusStore store;

  /// Null where the offer stays, such as on the task page.
  final VoidCallback? onLater;

  @override
  State<VisitorItems> createState() => _VisitorItemsState();
}

class _VisitorItemsState extends State<VisitorItems> {
  bool busy = false;

  Future<void> _bring() async {
    setState(() => busy = true);
    await _attempt(context, widget.store.personal.bringVisitorItems);
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final waiting = widget.store.personal.fromVisitor;
    if (waiting == null) return const SizedBox.shrink();

    final titles = [
      for (final entry in waiting.entries.values)
        (entry.title, personalPaintOf(context, entry)),
      for (final task in waiting.tasks.values)
        (task.title, context.rc.paint(RidgeHue.atlantic)),
    ];
    final count = titles.length;
    return RidgeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            count == 1
                ? 'You added this before you signed in'
                : 'You added these before you signed in',
            style: context.type.lead,
          ),
          const SizedBox(height: RidgeSpace.s),
          for (final (title, paint) in titles.take(3))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: PencilDecoration(
                      paper: context.rc.surface,
                      tone: paint.tone,
                      reach: 400,
                      radius: RidgeRadius.tag,
                      spacing: 4,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(title, style: context.type.body)),
                ],
              ),
            ),
          if (count > 3)
            Padding(
              padding: const EdgeInsets.only(left: 28, bottom: RidgeSpace.xs),
              child: Text('And ${count - 3} more', style: context.type.meta),
            ),
          const SizedBox(height: RidgeSpace.s),
          Text(
            count == 1
                ? 'Bring it into your account to get its reminders.'
                : 'Bring them into your account to get their reminders.',
            style: context.type.meta,
          ),
          const SizedBox(height: RidgeSpace.m),
          Wrap(
            spacing: RidgeSpace.s,
            runSpacing: RidgeSpace.s,
            children: [
              RidgeButton(
                label: count == 1 ? 'Bring it along' : 'Bring them along',
                small: true,
                loading: busy,
                onPressed: _bring,
              ),
              if (widget.onLater case final later?)
                RidgeButton(
                  label: 'Not now',
                  variant: RidgeButtonStyle.quiet,
                  small: true,
                  onPressed: later,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> _attempt(
  BuildContext context,
  Future<void> Function() change,
) async {
  try {
    await change();
  } on PersonalSaveException catch (error) {
    if (context.mounted) showRidgeToast(context, error.message);
  }
}
