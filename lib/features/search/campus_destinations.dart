import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_navigation.dart';
import '../campus_info/academic_dates_page.dart';
import '../campus_info/campus_events_page.dart';
import '../campus_info/campus_info_page.dart';
import '../campus_info/computer_labs_page.dart';
import '../campus_info/library_hours_page.dart';
import '../campus_info/uct_files_page.dart';
import '../campus_info/wellness_page.dart';
import '../clubs/clubs_page.dart';
import '../hub/hub_services.dart';
import '../notices/notices_page.dart';
import '../personal/tasks_page.dart';
import '../practical/practical_page.dart';
import '../practical/practical_topics.dart';
import '../profile/saved_page.dart';
import '../safety/safety_page.dart';
import '../shuttles/shuttles_page.dart';
import '../start/start_now.dart';
import '../student/student_service_page.dart';
import '../study/study_entries.dart';
import 'campus_search.dart';

/// Somewhere Ridge can take the student, with the other words for it.
class CampusDestination {
  const CampusDestination(
    this.title,
    this.icon,
    this.hue,
    this.open, {
    this.detail,
    this.words = '',
    this.external = false,
    this.id = '',
  });

  /// What a pin on Today remembers it by, so it never changes: the id of the
  /// service in the Hub, or a name of its own. No two have the same.
  final String id;
  final String title;
  final IconData icon;

  /// Null for Campus Protection, which is always the signal colour.
  final RidgeHue? hue;
  final Future<void> Function(BuildContext context) open;

  /// Tells apart what could be confused, such as the two places for marks.
  final String? detail;

  /// What students also call it. Searched, never shown.
  final String words;

  /// Leaves Ridge for a browser or another app.
  final bool external;

  Color tone(RidgeColors c) => hue == null ? c.signal : c.paint(hue!).tone;
}

/// What students call the services the Hub lists by their proper names.
const _otherWords = {
  'Amathuba':
      'courses assignments marks grades vula brightspace discussions quizzes',
  'Mail': 'email inbox outlook',
  'Jammie': 'shuttle bus transport times timetable route',
  'exams': 'exam timetable seat venue',
  'Results': 'marks grades transcript gpa results',
  'planner': 'study plan revise revision prep marks needed weights dp pass predict calculator',
  'library': 'library books journals study space primo',
  'booking': 'venue room laptop study space reserve',
  'writing': 'essay consultation',
  'fees': 'money balance payment tuition',
  'aid': 'nsfas bursary funding money',
  'careers': 'jobs internship cv work',
  'clubs':
      'sports society student organisations join member volunteering $_clubWords',
  'wellness': 'doctor counselling mental health clinic sick',
  'card': 'id campus access lost number identity',
  'welcome': 'first year orientation',
  'start':
      'registration register orientation o week oweek first year fresher new '
      'student beginning checklist to do list parking disc wifi '
      'returning international pre registration',
  'status':
      'amathuba mail email outlook uct mobile library website peoplesoft vula '
      'wifi wi fi eduroam internet network printing papercut not working isnt '
      'wont load loading offline outage broken error problem slow maintenance '
      'service status icts',
};

/// What a student looks for a club by. The page itself knows them all.
const _clubWords =
    'archery athletics badminton basketball cheerleading chess cricket cycling '
    'esports fencing football soccer golf gymnastics hiking hockey judo karate '
    'kickboxing mountain netball rowing rugby sailing yachting squash surfing '
    'swimming diving tennis frisbee volleyball polo choir dance debating drama '
    'faith church christian muslim jewish hindu culture politics photography '
    'film';

const _details = {
  'clubs': 'Sport, faith, culture, politics and more',
  'Amathuba': 'Courses, work due and released marks',
  'Results': 'Your official marks from UCT',
  'planner': 'Exam revision, and the marks you still need',
  'card': 'Your student number',
  'start': 'Everything to do before lectures, by date',
  'status': 'What UCT says when something doesn’t work',
};

/// Every page and service with a name, in the Hub's order. The page of clubs
/// opens with [club] in its search. With [now], what has its time in the year is
/// only there in that time.
List<CampusDestination> campusDestinations(
  CampusStore store, {
  String club = '',
  DateTime? now,
}) => [
  for (final service in [...hubServices, ...otherServices(store.content)])
    if (service.available(store.content) &&
        (service.screen != HubScreen.start ||
            now == null ||
            StartNow.of(store, now).inSeason))
      CampusDestination(
        service.title,
        service.icon,
        service.hue,
        (context) => service.screen == HubScreen.clubs && club.isNotEmpty
            ? ridgePush(context, ClubsPage(store: store, query: club))
            : openHubService(
                context,
                store,
                service,
                onShuttle: () => ridgePush(context, ShuttlesPage(store: store)),
              ),
        detail: _details[service.id],
        words: _otherWords[service.id] ?? '',
        external: service.external(store.content),
        id: service.id,
      ),
  CampusDestination(
    'Notices',
    PhosphorIconsDuotone.megaphoneSimple,
    RidgeHue.disa,
    (context) => ridgePush(context, NoticesPage(store: store)),
    words: 'alerts announcements',
    id: 'notices',
  ),
  CampusDestination(
    'Timetable',
    PhosphorIconsDuotone.calendarBlank,
    RidgeHue.atlantic,
    (context) => ridgePush(
      context,
      StudentServicePage(
        portal: store.studentPortal,
        area: StudentArea.timetable,
        classes: store.classes,
      ),
    ),
    words: 'classes lectures schedule calendar',
    id: 'timetable',
  ),
  CampusDestination(
    'Your tasks',
    PhosphorIconsDuotone.checkCircle,
    RidgeHue.kelp,
    (context) => ridgePush(context, TasksPage(store: store)),
    words: 'to do todo list',
    id: 'tasks',
  ),
  CampusDestination(
    'Focus timer',
    PhosphorIconsDuotone.timer,
    RidgeHue.erica,
    (context) => openFocusTimer(context, store),
    words: 'pomodoro concentrate break study time',
    id: 'focus',
  ),
  CampusDestination(
    'What’s on',
    PhosphorIconsDuotone.confetti,
    RidgeHue.disa,
    (context) => ridgePush(context, CampusInfoPage(store: store)),
    words: 'campus information today happening',
    id: 'whats-on',
  ),
  CampusDestination(
    'Library hours',
    PhosphorIconsDuotone.clock,
    RidgeHue.atlantic,
    (context) => ridgePush(context, LibraryHoursPage(store: store)),
    words: 'opening times open closing study space 24 hour',
    id: 'library-hours',
  ),
  CampusDestination(
    'Events',
    PhosphorIconsDuotone.calendarStar,
    RidgeHue.disa,
    (context) => ridgePush(context, CampusEventsPage(store: store)),
    words: 'what’s on talks lectures workshops short courses',
    id: 'events',
  ),
  CampusDestination(
    'Academic dates',
    PhosphorIconsDuotone.calendarDots,
    RidgeHue.protea,
    (context) => ridgePush(context, AcademicDatesPage(store: store)),
    words: 'terms quarters vacation vac holidays exam period registration calendar',
    id: 'academic-dates',
  ),
  CampusDestination(
    'UCT handbooks',
    PhosphorIconsDuotone.bookOpenText,
    RidgeHue.atlantic,
    (context) => openHandbooks(context, store),
    words: 'faculty handbook rules courses curriculum degree fees booklet',
    id: 'handbooks',
  ),
  CampusDestination(
    'Campus maps',
    PhosphorIconsDuotone.mapTrifold,
    RidgeHue.kelp,
    (context) => openCampusMaps(context, store),
    words: 'official map upper middle lower hiddingh medical breakwater',
    id: 'campus-maps',
  ),
  CampusDestination(
    'Computer labs',
    PhosphorIconsDuotone.desktop,
    RidgeHue.erica,
    (context) => ridgePush(context, ComputerLabsPage(store: store)),
    words: 'computers pc printing icts lab',
    id: 'computer-labs',
  ),
  CampusDestination(
    'Wellness and gym',
    PhosphorIconsDuotone.heartbeat,
    RidgeHue.fynbos,
    (context) => ridgePush(context, WellnessPage(store: store)),
    words: 'clinic doctor counselling health sport fitness',
    id: 'wellness-gym',
  ),
  CampusDestination(
    'How do I',
    PhosphorIconsDuotone.signpost,
    RidgeHue.erica,
    (context) => ridgePush(context, PracticalPage(store: store)),
    detail: 'Answers from UCT’s own pages',
    words: 'guides help how to practical information faq',
    id: 'how-do-i',
  ),
  CampusDestination(
    'Campus Protection',
    PhosphorIconsDuotone.shieldCheck,
    null,
    (context) => ridgePush(context, const SafetyPage(), modal: true),
    words: 'emergency security police safety help cps sos ambulance',
    id: 'campus-protection',
  ),
  CampusDestination(
    'Saved',
    PhosphorIconsDuotone.bookmarkSimple,
    RidgeHue.atlantic,
    (context) => ridgePush(context, SavedPage(store: store)),
    words: 'bookmarks favourites favorites',
    id: 'saved',
  ),
];

/// UCT's practical guides, each under what a student wants to get done.
List<(int, PracticalTopic)> searchGuides(String query) {
  final named = query.trim().length < 3;
  final ranked = [
    for (final (index, topic) in practicalTopics.indexed)
      if (searchRank(query, topic.title, more: named ? '' : topic.words)
          case final rank?)
        (rank, index, topic),
  ]..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  return [for (final (rank, _, topic) in ranked) (rank, topic)];
}

/// The destinations that answer [query], best first, each with its rank.
List<(int, CampusDestination)> searchDestinations(
  CampusStore store,
  String query, {
  DateTime? now,
}) {
  // One or two letters are the start of a name, not of another word for it.
  final named = query.trim().length < 3;
  final club = !named && searchRank(query, '', more: _clubWords) != null
      ? query.trim()
      : '';
  final ranked = [
    for (final (index, destination) in campusDestinations(
      store,
      club: club,
      now: now,
    ).indexed)
      if (searchRank(
            query,
            destination.title,
            more: named ? '' : destination.words,
          )
          case final rank?)
        (rank, index, destination),
  ]..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  return [for (final (rank, _, destination) in ranked) (rank, destination)];
}
