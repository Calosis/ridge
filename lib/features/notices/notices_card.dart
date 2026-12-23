import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/portal/student_models.dart' show hhmm;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import 'notice_row.dart';
import 'notices_feed.dart';
import 'notices_page.dart';
import 'open_notice.dart';
import 'ridge_notice.dart';

/// What is new, for Today. One quiet line while nothing is.
///
/// Work past its deadline is left out: the day on the same page has it.
class NoticesCard extends StatelessWidget {
  const NoticesCard({super.key, required this.store});

  final CampusStore store;

  static const _most = 3;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([store.notices, store.studentPortal]),
    builder: (context, _) {
      final feed = store.notices;
      final fresh = [
        for (final notice in feed.all)
          if (notice.unread && notice.kind != NoticeKind.overdue) notice,
      ];
      void all() => ridgePush(context, NoticesPage(store: store));
      if (fresh.isEmpty) {
        return RidgeGroup(
          children: [
            RidgeRow(
              title: 'Notices',
              subtitle: _quiet(feed),
              icon: PhosphorIconsDuotone.bell,
              color: context.rc.link,
              onTap: all,
            ),
          ],
        );
      }

      final now = ClockScope.now(context);
      final summary = feed.summary;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RidgeSection(
            'Notices',
            action: fresh.length > _most
                ? 'See all ${fresh.length}'
                : 'See all',
            onAction: all,
          ),
          RidgeGroup(
            inset: NoticeRow.inset,
            children: [
              for (final notice in fresh.take(_most))
                NoticeRow(
                  notice,
                  key: ValueKey(notice.id),
                  when: switch (notice.date) {
                    final date? => switch (noticeDay(date, now)) {
                      'Today' => hhmm(date),
                      final day => _short(day),
                    },
                    null => null,
                  },
                  onTap: () => openNotice(context, store, notice),
                ),
              if (summary.silent.isNotEmpty) _Silent(summary.silentWords),
            ],
          ),
        ],
      );
    },
  );

  /// "Monday 9 November" as "9 Nov".
  static String _short(String day) {
    final parts = day.split(' ');
    if (parts.length < 2) return day;
    final month = parts.indexWhere(campusMonths.contains);
    return '${parts[month - 1]} ${parts[month].substring(0, 3)}';
  }

  String _quiet(NoticesFeed feed) {
    if (feed.summary.silent.isNotEmpty) return feed.summary.silentWords;
    // The bell counts these, so a card that said "Nothing new" would disagree.
    final late = feed.summary.unread;
    if (late > 0) return '$late overdue';
    return switch (feed.stateOf(NoticeSource.uct)) {
      NoticeSourceState.loading => 'Checking UCT',
      NoticeSourceState.ended => 'Sign in again to see what UCT sends you',
      // Home asks for the sign-in itself, once.
      NoticeSourceState.signedOut => 'Changes to the Jammie show up here',
      _ => switch (feed.checkedAt(NoticeSource.uct)) {
        final time? => 'Nothing new. Updated ${hhmm(time)}',
        null => 'Nothing new',
      },
    };
  }
}

/// Closes the list where there may be more than it shows.
class _Silent extends StatelessWidget {
  const _Silent(this.words);

  final String words;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(28, 11, RidgeSpace.l, 13),
    child: Row(
      children: [
        Icon(PhosphorIconsRegular.cloudSlash, size: 20, color: context.rc.ink3),
        const SizedBox(width: 26),
        Expanded(
          child: Text('$words, so there may be more', style: context.type.meta),
        ),
      ],
    ),
  );
}
