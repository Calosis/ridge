import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/places/corridor_doors.dart';
import '../../../ui/ridge_components.dart';
import '../amathuba_marks_page.dart';
import '../amathuba_overview.dart';
import '../update_row.dart' show distinctUpdates;
import '../updates_seen.dart';
import 'course_doors.dart';
import 'door_words.dart';
import 'news_plan.dart';

/// Marks, discussions and groups of all courses. Without a course there is
/// nothing behind them.
class OverviewDoors extends StatelessWidget {
  const OverviewDoors({super.key, required this.overview});

  final AmathubaOverview overview;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: UpdatesSeen.instance,
    builder: (context, _) {
      final controller = overview.controller;
      if (controller.courses.value?.isEmpty ?? true) {
        return const RidgeArrival(
          stamp: null,
          child: SizedBox(width: double.infinity),
        );
      }

      final news = NewsPlan.of(
        distinctUpdates(controller.updates.value ?? const []),
        UpdatesSeen.instance.isNew,
      );
      final latest = controller.releasedMarks.firstOrNull?.update.gradeId;
      final marks = DoorWords.marks(
        controller,
        stands:
            latest != null &&
            news.shown.any((update) => update.gradeId == latest),
      );
      final talk = DoorWords.talk(controller);
      final groups = DoorWords.groups(controller);
      return RidgeArrival(
        stamp: [marks.first, talk.first, groups.first].join(' '),
        child: Padding(
          padding: const EdgeInsets.only(top: RidgeSpace.xxl),
          child: CourseDoors(
            doors: [
              (
                room: DoorRoom.marks,
                name: 'Marks',
                words: marks,
                heard: DoorWords.heard(marks),
                onOpen: () => overview.open(
                  AmathubaMarksPage(
                    overview: controller,
                    store: overview.store,
                  ),
                ),
              ),
              (
                room: DoorRoom.talk,
                name: 'Discussions',
                words: talk,
                heard: DoorWords.heard(talk),
                onOpen: () => overview.openCourses(1),
              ),
              (
                room: DoorRoom.groups,
                name: 'Groups',
                words: groups,
                heard: DoorWords.heard(groups),
                onOpen: () => overview.openCourses(2),
              ),
            ],
          ),
        ),
      );
    },
  );
}
