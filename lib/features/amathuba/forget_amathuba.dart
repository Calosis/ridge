import '../../core/course_names.dart';
import '../../core/home_widgets/coursework_feed.dart';
import 'amathuba_account.dart';
import 'course_pins.dart';
import 'discussions/topics_seen.dart';
import 'files_saved.dart';
import 'known_courses.dart';
import 'open_activity.dart';
import 'updates_seen.dart';

/// Removes what Ridge itself keeps about a student's Amathuba: the shared work
/// list, courses and their names, a waiting link, which updates were read, when
/// each discussion was last looked at, when files were saved, and pins, of every
/// account that was used on this phone. Call this when the student signs out,
/// also when the Amathuba tab was never opened.
Future<void> forgetAmathuba() async {
  CourseworkFeed.instance.clear();
  CourseNames.instance.fromAmathuba(const {});
  requestedActivity.value = null;
  await Future.wait([
    AmathubaAccount.instance.ended(),
    UpdatesSeen.instance.forget(),
    TopicsSeen.instance.forget(),
    FilesSaved.instance.forget(),
    CoursePins.instance.forget(),
    KnownCourses.instance.forget(),
  ]);
}
