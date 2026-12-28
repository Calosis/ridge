import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../course_labels.dart';
import '../learning_course_components.dart';
import 'discussion_byline.dart';
import 'discussion_thread.dart';

/// A topic in the list of a course. Where somebody wrote this week it says who,
/// about what and when. A quiet one is a single line with its date, so that
/// twenty of them are read at a glance.
class TopicRow extends StatelessWidget {
  const TopicRow({
    super.key,
    required this.forum,
    required this.topic,
    required this.loaded,
    required this.activity,
    required this.fresh,
    required this.leads,
    required this.client,
    required this.now,
    required this.onTap,
  });

  /// Room for the writer, the same in every row so that the names line up.
  static const column = 40.0;
  static const inset = 16 + column + 12;

  final AmathubaDiscussion forum;
  final AmathubaDiscussion topic;
  final bool loaded;

  /// Null until it is [loaded], and when it couldn't be.
  final TopicActivity? activity;

  /// Threads since the student last looked. Null when nothing is known of that.
  final int? fresh;

  /// Its newest thread stands at the top of the page already.
  final bool leads;
  final AmathubaClient client;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final newest = activity?.newest;
    final week = activity?.thisWeek(now) ?? 0;
    final lively = week > 0 || (fresh ?? 0) > 0;
    return RidgePress(
      onTap: onTap,
      depth: .985,
      child: RidgeArrival(
        // Not null while it waits, because the name of the topic stays.
        stamp: (loaded, newest?.id, lively, week, fresh ?? 0, leads),
        child: newest != null && lively
            ? _lively(context, newest, week)
            : _quiet(context, newest),
      ),
    );
  }

  String? get _limits => topic.group
      ? 'Group discussion'
      : postingClosed(forum, topic, DateTime.now(), now) != null
      ? 'Read only'
      : null;

  Widget _lively(
    BuildContext context,
    AmathubaDiscussionPost newest,
    int week,
  ) {
    final c = context.rc;
    final more = activity!.more && week >= 50 ? '+' : '';
    final fresh = this.fresh ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DiscussionAvatar(post: newest, client: client, size: column),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  topic.name,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.lead,
                ),
                if (!leads) ...[
                  const SizedBox(height: 3),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${shortWriter(newest)}: ',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(text: newest.subject),
                      ],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.meta.copyWith(color: c.ink),
                  ),
                ],
                const SizedBox(height: 3),
                Text.rich(
                  TextSpan(
                    children: [
                      if (fresh > 0)
                        TextSpan(
                          text: '$fresh new',
                          style: TextStyle(
                            color: c.link,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      TextSpan(
                        text: [
                          if (fresh > 0) '',
                          postAge(newest.date, now),
                          if (week > 1) '$week$more this week',
                          ?_limits,
                        ].join(' · '),
                      ),
                    ],
                  ),
                  style: context.type.meta,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _quiet(BuildContext context, AmathubaDiscussionPost? newest) {
    final c = context.rc;
    final about = discussionPreview(topic.description);
    final when = newest != null
        ? shortAge(newest.date!, now)
        : loaded && activity != null
        ? 'No threads'
        : null;
    final below = [
      ?_limits,
      if (loaded && activity == null) 'Newest thread didn’t load',
      // Not before that is known, or the name would move twice.
      if (loaded && newest == null && about.isNotEmpty) about,
    ].join(' · ');
    final stacked = largeText(context);
    final date = when == null
        ? null
        : Text(when, style: context.type.meta.copyWith(color: c.ink3));
    return Container(
      constraints: const BoxConstraints(minHeight: 50),
      padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
      child: Row(
        children: [
          SizedBox(
            width: column,
            child: Center(
              child: newest == null
                  ? const _Nobody()
                  : DiscussionAvatar(post: newest, client: client, size: 26),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  topic.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.label.copyWith(color: c.ink),
                ),
                if (stacked) ?date,
                if (below.isNotEmpty)
                  Text(
                    below,
                    maxLines: stacked ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.meta,
                  ),
              ],
            ),
          ),
          if (date != null && !stacked) ...[const SizedBox(width: 12), date],
        ],
      ),
    );
  }
}

/// Holds the place of a writer until there is one.
class _Nobody extends StatelessWidget {
  const _Nobody();

  @override
  Widget build(BuildContext context) => Container(
    width: 26,
    height: 26,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: context.rc.neutralFill,
    ),
    child: Icon(PhosphorIconsBold.chatCircle, size: 14, color: context.rc.ink2),
  );
}
