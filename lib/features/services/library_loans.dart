import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/library/library_client.dart';
import '../../api/portal/student_portal.dart';
import '../../core/campus_clock.dart';
import '../../data/freshness.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import 'library_account.dart';
import 'library_details.dart';
import 'service_widgets.dart';

/// What the student has from the library, what is waiting and what is owed.
class LibraryAccountView extends StatelessWidget {
  const LibraryAccountView({
    super.key,
    required this.account,
    required this.onSignIn,
  });

  final LibraryAccount account;
  final VoidCallback onSignIn;

  Future<void> _tell(
    BuildContext context,
    Future<LibraryOutcome?> change,
  ) async {
    final outcome = await change;
    if (outcome == null || !context.mounted) return;
    final unclear = outcome.answer == LibraryAnswer.unclear && account.signedIn;
    showRidgeToast(
      context,
      outcome.message,
      icon: switch (outcome.answer) {
        LibraryAnswer.done => PhosphorIconsFill.checkCircle,
        LibraryAnswer.partly => PhosphorIconsFill.info,
        _ => PhosphorIconsFill.warningCircle,
      },
      action: unclear ? 'Check again' : null,
      onAction: unclear
          ? () {
              if (context.mounted) account.load();
            }
          : null,
    );
  }

  Future<void> _cancel(BuildContext context, Map<String, dynamic> row) async {
    final confirmed = await showRidgeConfirm(
      context,
      title: 'Cancel this request?',
      message: libraryTitle(row['title'], otherwise: 'Library request'),
      confirm: 'Cancel request',
      cancel: 'Keep request',
      danger: true,
    );
    if (!confirmed || !context.mounted) return;
    await _tell(context, account.cancel(row));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([account, account.client.portal]),
    builder: (context, _) {
      final session = account.client.portal.session;
      final ended = session == StudentSession.ended;
      if (ended || session == StudentSession.visitor) {
        return RidgeSignIn.section(
          title: 'When are your books due?',
          scene: DeskScene.loans,
          message: ended
              ? 'Sign in again to see your loans.'
              : 'Renew them here, and follow your requests.',
          ended: ended,
          onSignIn: onSignIn,
        );
      }

      final loans = account.loans;
      if (account.offline && !loans.loaded) {
        return RidgeOfflineNote(
          waiting: 'Your loans',
          onRetry: account.reconnect,
        );
      }

      final now = ClockScope.now(context);
      final rows = [...loans.rows]
        ..sort((a, b) {
          final first = LoanDue(a, now).at, second = LoanDue(b, now).at;
          if (first == null) return second == null ? 0 : 1;
          return second == null ? -1 : first.compareTo(second);
        });
      final renewable = rows.where(LibraryAccount.canRenew).length;
      final others = [account.requests, account.charges, account.notices];
      final settled =
          others.every((section) => section.loaded) &&
          others.every((section) => section.rows.isEmpty);
      final failed = [
        if (account.requests.missing) 'requests',
        if (account.charges.missing) 'charges',
        if (account.notices.missing) 'notices',
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final row in account.notices.rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: RidgeNote(
                [
                  for (final key in ['text', 'description'])
                    if (libraryText(row[key]).isNotEmpty) libraryText(row[key]),
                ].join('\n'),
                title: 'From the library',
                tone: RidgeTone.caution,
              ),
            ),
          RidgeSection(
            'On loan',
            first: account.notices.rows.isEmpty,
            action: account.renewingAll
                ? 'Renewing'
                : renewable > 1 && account.signedIn
                ? 'Renew all'
                : null,
            onAction: account.canRenewAll
                ? () => _tell(context, account.renewAll())
                : null,
          ),
          if (loans.missing)
            Padding(
              padding: EdgeInsets.only(bottom: loans.loaded ? 12 : 0),
              child: RidgeNote(
                loans.words!,
                title: 'Couldn’t load your loans',
                action: 'Try again',
                onAction: account.load,
              ),
            ),
          if (rows.isNotEmpty)
            RidgeGroup(
              inset: 82,
              children: [
                for (final row in rows)
                  _Loan(
                    key: ValueKey(libraryText(row['id'])),
                    row: row,
                    due: LoanDue(row, now),
                    renewing: account.renewing(row),
                    refusal: account.refusal(row),
                    onRenew: account.signedIn && LibraryAccount.canRenew(row)
                        ? () => _tell(context, account.renew(row))
                        : null,
                  ),
              ],
            )
          else if (loans.loaded)
            RidgeCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Nothing on loan', style: context.type.lead),
                  if (settled)
                    Text(
                      'No requests, charges or notices either.',
                      style: context.type.meta,
                    ),
                ],
              ),
            )
          else if (!loans.missing)
            const _LoanSkeleton(),
          if (loans.more && account.signedIn)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: RidgeButton(
                label: 'Show more loans',
                variant: RidgeButtonStyle.tonal,
                loading: loans.loading,
                onPressed: () => moreFromLibrary(context, account, loans),
              ),
            ),
          if (account.requests.rows.isNotEmpty) ...[
            const RidgeSection('Requests'),
            RidgeGroup(
              inset: 82,
              children: [
                for (final row in account.requests.rows)
                  _Request(
                    row: row,
                    now: now,
                    cancelling: account.cancelling(row),
                    onCancel: account.signedIn && LibraryAccount.canCancel(row)
                        ? () => _cancel(context, row)
                        : null,
                  ),
              ],
            ),
          ],
          if (account.charges.rows.isNotEmpty) ...[
            const RidgeSection('Charges'),
            RidgeGroup(
              inset: 16,
              children: [for (final row in account.charges.rows) _Charge(row)],
            ),
          ],
          // One failure usually means all of them, so loans speak for the rest.
          if (failed.isNotEmpty && !loans.missing)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: RidgeNote(
                'Your ${failed.join(' and ')} didn’t load.',
                action: 'Try again',
                onAction: account.load,
              ),
            ),
          if (loans.loaded && !loans.missing)
            Padding(
              padding: const EdgeInsets.only(top: RidgeSpace.m),
              child: RidgeUpdated(
                loans.at,
                goodFor: GoodFor.today,
                loading: loans.loading,
                onRetry: account.offline
                    ? account.reconnect
                    : () => refreshLibrary(context, account),
              ),
            ),
        ],
      );
    },
  );
}

/// Asks for newer loans because the student wants them, and says so when that
/// was in vain and what is on the page stays.
Future<void> refreshLibrary(
  BuildContext context,
  LibraryAccount account,
) async {
  if (!account.signedIn) return account.reconnect();
  await account.load();
  if (!context.mounted || !account.loans.loaded) return;
  if (account.trouble case final trouble?) _sayTrouble(context, trouble);
}

Future<void> moreFromLibrary(
  BuildContext context,
  LibraryAccount account,
  LibrarySection section,
) async {
  await account.loadSection(section, append: true);
  if (!context.mounted) return;
  if (section.trouble case final trouble?) _sayTrouble(context, trouble);
}

void _sayTrouble(BuildContext context, Object trouble) =>
    showRidgeTrouble(context, switch (trouble) {
      MailConnectionRequired() || LibraryConnectionRequired() =>
        const PortalException('Your library account didn’t open.'),
      _ => trouble,
    }, who: 'the library');

(Color, IconData?) loanTone(BuildContext context, LoanUrgency urgency) =>
    switch (urgency) {
      LoanUrgency.overdue => (
        context.rc.signal,
        PhosphorIconsFill.warningCircle,
      ),
      LoanUrgency.soon => (context.rc.amber, PhosphorIconsFill.warning),
      _ => (context.rc.ink2, null),
    };

/// A loan as a due-date slip: the stamped day first, then the book.
class _Loan extends StatelessWidget {
  const _Loan({
    super.key,
    required this.row,
    required this.due,
    required this.renewing,
    required this.refusal,
    required this.onRenew,
  });

  final Map<String, dynamic> row;
  final LoanDue due;
  final bool renewing;

  /// The library's reason for not renewing it, when it was just asked.
  final String? refusal;
  final VoidCallback? onRenew;

  @override
  Widget build(BuildContext context) {
    final (tone, icon) = loanTone(context, due.urgency);
    final title = libraryTitle(row['title']);
    final button = onRenew == null
        ? null
        : RidgeButton(
            label: 'Renew',
            small: true,
            variant: RidgeButtonStyle.tonal,
            loading: renewing,
            onPressed: onRenew,
          );
    return LayoutBuilder(
      builder: (context, box) {
        final roomy =
            box.maxWidth / MediaQuery.textScalerOf(context).scale(1) >= 330;
        return RidgePress(
          onTap: () => _details(context),
          depth: .985,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Row(
              crossAxisAlignment: roomy
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: [
                _Stamp(at: due.at, urgency: due.urgency),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: titleLines(context, 3),
                        overflow: TextOverflow.ellipsis,
                        style: context.type.lead,
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          if (icon != null) ...[
                            Icon(
                              icon,
                              size: inlineIcon(context, 15),
                              color: tone,
                            ),
                            const SizedBox(width: 5),
                          ],
                          Flexible(
                            child: Text(
                              due.label,
                              style: context.type.meta.copyWith(
                                color: tone,
                                fontWeight: icon == null
                                    ? null
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (refusal case final refusal?) ...[
                        const SizedBox(height: 3),
                        Semantics(
                          liveRegion: true,
                          child: Text(refusal, style: context.type.meta),
                        ),
                      ],
                      if (!roomy && button != null) ...[
                        const SizedBox(height: 10),
                        button,
                      ],
                    ],
                  ),
                ),
                if (roomy && button != null) ...[
                  const SizedBox(width: 12),
                  button,
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  void _details(BuildContext context) => showRidgeSheet<void>(
    context,
    title: libraryTitle(row['title']),
    subtitle: due.label,
    builder: (context) => LibraryFacts(row),
  );
}

class _Stamp extends StatelessWidget {
  const _Stamp({required this.at, required this.urgency});

  final DateTime? at;
  final LoanUrgency urgency;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final at = this.at;
    final (tone, icon) = loanTone(context, urgency);
    return ExcludeSemantics(
      child: Container(
        width: 54,
        constraints: const BoxConstraints(minHeight: 60),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: ShapeDecoration(
          color: icon == null
              ? (context.isNight ? c.raised : c.sunk)
              : c.washOf(tone),
          shape: ridgeShape(RidgeRadius.tile),
        ),
        child: at == null
            ? Icon(PhosphorIconsRegular.calendarBlank, size: 22, color: c.ink2)
            : AnimatedSwitcher(
                duration: context.reduceMotion
                    ? Duration.zero
                    : RidgeMotion.standard,
                child: MediaQuery.withClampedTextScaling(
                  key: ValueKey(at),
                  maxScaleFactor: 1.2,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${at.day}',
                        style: RidgeType.figure(
                          26,
                          color: icon == null ? c.ink : tone,
                          tabular: true,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        campusMonths[at.month - 1].substring(0, 3),
                        style: context.type.micro.copyWith(
                          color: icon == null ? c.ink2 : tone,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

/// Something ordered: is it there, where do I fetch it, and until when?
class _Request extends StatelessWidget {
  const _Request({
    required this.row,
    required this.now,
    required this.cancelling,
    required this.onCancel,
  });

  final Map<String, dynamic> row;
  final DateTime now;
  final bool cancelling;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final status = [
      for (final key in ['requeststatus', 'holdstatus'])
        if (libraryText(row[key]).isNotEmpty) libraryText(row[key]),
    ].join(', ');
    final place = [
      for (final key in ['mainlocationname', 'library', 'location'])
        if (libraryText(row[key]).isNotEmpty) libraryText(row[key]),
    ].firstOrNull;
    final request = LibraryRequest(row, now);
    final until = request.until;
    final (tone, icon) = request.urgency == LoanUrgency.soon
        ? loanTone(context, LoanUrgency.soon)
        : request.waiting
        ? (c.fynbos, PhosphorIconsFill.checkCircle)
        : (c.ink, null);
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 14, 14, onCancel == null ? 14 : 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Stamp(at: request.at, urgency: request.urgency),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  libraryTitle(row['title'], otherwise: 'Request'),
                  style: context.type.lead,
                ),
                if (status.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (icon != null) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(
                              icon,
                              size: inlineIcon(context, 15),
                              color: tone,
                            ),
                          ),
                          const SizedBox(width: 5),
                        ],
                        Flexible(
                          child: Text(
                            status,
                            style: context.type.meta.copyWith(
                              color: tone,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (place != null || until.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      [?place, if (until.isNotEmpty) until].join(', '),
                      style: context.type.meta,
                    ),
                  ),
                if (onCancel != null)
                  RidgeButton(
                    label: cancelling ? 'Cancelling' : 'Cancel request',
                    variant: RidgeButtonStyle.quiet,
                    small: true,
                    onPressed: cancelling ? null : onCancel,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Charge extends StatelessWidget {
  const _Charge(this.row);

  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final detail = [
      for (final key in ['description', 'text', 'finestatus'])
        if (libraryText(row[key]).isNotEmpty) libraryText(row[key]),
    ].join(', ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  libraryTitle(row['title'], otherwise: 'Library charge'),
                  style: context.type.lead,
                ),
                if (detail.isNotEmpty) Text(detail, style: context.type.meta),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Text(
            libraryMoney(row),
            style: context.type.figure(19, tabular: true),
          ),
        ],
      ),
    );
  }
}

/// Everything the library holds about a loan, as label and value.
class LibraryFacts extends StatelessWidget {
  const LibraryFacts(this.row, {super.key});

  final Map<String, dynamic> row;

  static const _labels = {
    'author': 'Author',
    'library': 'Library',
    'mainlocationname': 'Library',
    'location': 'Location',
    'duedate': 'Due',
    'duehour': 'Time',
    'loandate': 'Borrowed',
    'returndate': 'Returned',
    'requeststatus': 'Status',
    'holdstatus': 'Status',
    'expirydate': 'Expires',
    'description': 'Description',
    'text': 'Note',
  };

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final MapEntry(:key, value: label) in _labels.entries)
        if (libraryText(row[key]).isNotEmpty)
          LibraryFact(
            label,
            key.endsWith('date')
                ? libraryDay(row[key])
                : key == 'author'
                ? libraryNames(row[key]).join('; ')
                : libraryText(row[key]),
          ),
    ],
  );
}

class LibraryFact extends StatelessWidget {
  const LibraryFact(this.label, this.value, {super.key, this.last = false});

  final String label;
  final String value;

  /// Needs no space underneath.
  final bool last;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: last ? 0 : 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.type.micro),
        const SizedBox(height: 2),
        SelectableText(value, style: context.type.body),
      ],
    ),
  );
}

class _LoanSkeleton extends StatelessWidget implements RidgeStandIn {
  const _LoanSkeleton();

  @override
  Widget build(BuildContext context) => RidgeCard(
    child: RidgeSkeleton(
      child: Column(
        children: [
          for (final (index, width) in const [.8, .55].indexed)
            Padding(
              padding: EdgeInsets.only(top: index == 0 ? 0 : 28),
              child: Row(
                children: [
                  const SkeletonBlock(
                    width: 54,
                    height: 60,
                    radius: RidgeRadius.tile,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FractionallySizedBox(
                          widthFactor: width,
                          child: const SkeletonBlock(height: 16),
                        ),
                        const SizedBox(height: 10),
                        const SkeletonBlock(width: 96),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

/// Books that went back, for finding one again.
class LibraryHistoryPage extends StatefulWidget {
  const LibraryHistoryPage({
    super.key,
    required this.account,
    required this.onSignIn,
  });

  final LibraryAccount account;
  final VoidCallback onSignIn;

  @override
  State<LibraryHistoryPage> createState() => _LibraryHistoryPageState();
}

class _LibraryHistoryPageState extends State<LibraryHistoryPage> {
  LibraryAccount get account => widget.account;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) account.loadSection(account.history);
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([account, account.client.portal]),
    builder: (context, _) {
      final history = account.history;
      final session = account.client.portal.session;
      final ended = session == StudentSession.ended;
      return RidgePage(
        title: 'Loan history',
        onRefresh: () async {
          if (!account.signedIn) return account.reconnect();
          await account.loadSection(history);
          if (!context.mounted || !history.loaded) return;
          if (history.trouble case final trouble?) {
            _sayTrouble(context, trouble);
          }
        },
        refreshLabel: 'Checking your loans',
        children: [
          if (ended || session == StudentSession.visitor)
            RidgeSignIn(
              title: 'The books you have returned',
              scene: DeskScene.loans,
              message: ended
                  ? 'Sign in again to see your loans.'
                  : 'What you borrowed, and when you returned it.',
              ended: ended,
              onSignIn: widget.onSignIn,
            )
          else if (account.offline && !history.loaded)
            RidgeOfflineNote(
              waiting: 'Your loan history',
              onRetry: account.reconnect,
            )
          else if (history.rows.isNotEmpty)
            RidgeGroup(
              inset: 16,
              children: [
                for (final row in history.rows)
                  RidgeRow(
                    title: libraryTitle(row['title']),
                    titleLines: 3,
                    subtitle: [
                      if (libraryNames(row['author']) case final names
                          when names.isNotEmpty)
                        names.join('; '),
                      if (libraryDay(row['returndate']).isNotEmpty)
                        'Returned ${libraryDay(row['returndate'])}'
                      else if (libraryDay(row['loandate']).isNotEmpty)
                        'Borrowed ${libraryDay(row['loandate'])}',
                    ].join('\n'),
                  ),
              ],
            )
          else if (!history.loaded && history.trouble == null)
            const _LoanSkeleton()
          else if (history.loaded)
            const RidgeEmpty(
              title: 'No previous loans',
              message: 'Books you return are listed here if the library keeps a history for you.',
            ),
          if (history.missing)
            RidgeNote(
              history.words!,
              title: 'Couldn’t load your loan history',
              action: 'Try again',
              onAction: () => account.loadSection(history),
            ),
          if (history.more && account.signedIn)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: RidgeButton(
                label: 'Show more',
                variant: RidgeButtonStyle.tonal,
                loading: history.loading,
                onPressed: () => moreFromLibrary(context, account, history),
              ),
            ),
        ],
      );
    },
  );
}
