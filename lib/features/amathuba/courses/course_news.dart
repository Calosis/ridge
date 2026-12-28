import 'package:material_ui/material_ui.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/learning_api.dart';
import '../../../core/campus_clock.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../amathuba_updates_page.dart';
import '../news/news_line.dart';
import '../update_row.dart' show distinctUpdates;
import '../updates_seen.dart';

/// The top of a course: what is new in it, or the latest thing that was. Draws
/// nothing until there is something to say.
class CourseNews extends StatefulWidget {
  const CourseNews({
    super.key,
    required this.courseId,
    required this.client,
    required this.onAll,
  });

  final String courseId;
  final AmathubaClient client;
  final VoidCallback onAll;

  @override
  State<CourseNews> createState() => _CourseNewsState();
}

class _CourseNewsState extends State<CourseNews> {
  static const _shown = 3;

  List<AmathubaUpdate> items = const [];

  @override
  void initState() {
    super.initState();
    UpdatesSeen.instance.load();
    _load();
  }

  @override
  void didUpdateWidget(covariant CourseNews old) {
    super.didUpdateWidget(old);
    if (old.courseId != widget.courseId || old.client != widget.client) {
      items = const [];
      _load();
    }
  }

  Future<void> _load() async {
    final course = widget.courseId, client = widget.client;
    try {
      final page = await client.updates(preferCached: true);
      if (!mounted || course != widget.courseId || client != widget.client) {
        return;
      }
      setState(() {
        items = distinctUpdates(
          page.items.where((item) => item.courseId == course),
        );
      });
    } catch (_) {
      // The updates page says what went wrong. Here it is an extra.
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: UpdatesSeen.instance,
      builder: (context, _) {
        final seen = UpdatesSeen.instance;
        final fresh = items.where(seen.isNew).toList();
        final shown = fresh.isEmpty ? items.take(1) : fresh.take(_shown);
        return RidgeArrival(
          stamp: shown.isEmpty
              ? null
              : [
                  fresh.isEmpty,
                  for (final update in shown) update.id,
                ].join(' '),
          child: shown.isEmpty
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(bottom: RidgeSpace.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RidgeSection(
                        fresh.isEmpty ? 'Latest news' : 'What’s new',
                        first: true,
                        action: 'All updates',
                        onAction: widget.onAll,
                      ),
                      RidgeGroup(
                        inset: NewsLine.inset(context),
                        children: [
                          for (final update in shown)
                            NewsLine(
                              key: ValueKey(update.id),
                              update: update,
                              now: ClockScope.now(context),
                              isNew: seen.isNew(update),
                              showCourse: false,
                              arrow: true,
                              onOpen: switch (updatePage(
                                update,
                                widget.client,
                              )) {
                                final page? => () {
                                  seen.open(update);
                                  RidgeListDetail.open(
                                    context,
                                    page,
                                    id: update.id,
                                  );
                                },
                                null => null,
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
