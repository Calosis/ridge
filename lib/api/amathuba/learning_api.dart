import '../../data/amathuba/address_shape.dart';
import '../../data/amathuba/amathuba_learning.dart';
import '../transport/request_log.dart';
import 'amathuba_client.dart';
import 'page_trail.dart';

export '../../data/amathuba/amathuba_learning.dart';

/// Read-only queries extracted from Pulse and verified against UCT's tenant.
extension AmathubaLearning on AmathubaClient {
  Future<List<AmathubaCourse>> courses({
    bool preferCached = false,
    Duration maxAge = const Duration(minutes: 5),
  }) => learningRead(
    ('courses', null),
    preferCached: preferCached,
    maxAge: maxAge,
    fetch: _fetchCourses,
  );

  /// The graph calls a course by an id of its own. Whoever asks Amathuba itself
  /// about it needs its number, and only the list of courses has both.
  Future<OrgUnit?> orgUnitOf(String courseId) async {
    if (courseId.isEmpty) {
      logAnswer('course number', 'no course given');
      return null;
    }
    AmathubaCourse? of(List<AmathubaCourse> all) =>
        all.where((course) => course.id == courseId).firstOrNull;
    // A course keeps its number, so any list with the course in it will do.
    var all = await courses(
      preferCached: true,
      maxAge: const Duration(hours: 12),
    );
    if (of(all) == null) all = await courses(preferCached: true);
    final course = of(all);
    final number = course?.orgUnitId;
    logAnswer(
      'course number',
      course == null
          ? 'not among ${all.length} courses'
          : number == null
          ? 'none in ${addressShape(course.homeUrl ?? '')}'
          : 'found',
    );
    return number;
  }

  Future<List<AmathubaCourse>> _fetchCourses() async {
    final rows = await coursePages.walk('courses', _coursePage);
    // A course that moved to the next page meanwhile is in there twice.
    return {for (final course in rows) course.id: course}.values.toList()..sort(
      (a, b) =>
          a.active != b.active ? (a.active ? -1 : 1) : a.name.compareTo(b.name),
    );
  }

  Future<TrailPage<AmathubaCourse>> _coursePage(String? place) async {
    final data = await graphql(
      r'''query EnrollmentPage($id: String) {
        enrollmentPage(id: $id) {
          enrollments { pinned notifications { assignmentsCount discussionsCount } organization { id name code homeUrl isActive hasGradesEnabled semester { name } } }
          next
        }
      }''',
      {'id': place},
      operationName: 'EnrollmentPage',
    );
    final page = data['enrollmentPage'] as Map?;
    final rows = page?['enrollments'];
    if (rows is! List) {
      throw const AmathubaException.of(
        Trouble.noAnswer,
        detail: 'No list of courses',
      );
    }
    return (
      items: [
        for (final row in rows)
          AmathubaCourse.fromJson(Map<String, dynamic>.from(row as Map)),
      ],
      next: page?['next'] as String?,
    );
  }

  Future<List<AmathubaGrade>> grades(
    String courseId, {
    bool preferCached = false,
  }) => learningRead(
    ('grades', courseId),
    maxAge: const Duration(minutes: 1),
    preferCached: preferCached,
    fetch: () => _fetchGrades(courseId),
  );

  Future<List<AmathubaGrade>> _fetchGrades(String courseId) async {
    final data = await graphql(
      r'''query UserGrades($orgId: String!) {
      userGrades(organization: $orgId) { id name value feedback { text viewUrl } }
    }''',
      {'orgId': courseId},
      operationName: 'UserGrades',
    );
    final rows = data['userGrades'];
    if (rows is! List) {
      throw const AmathubaException.of(
        Trouble.noAnswer,
        detail: 'No list of grades',
      );
    }

    return rows
        .map(
          (row) =>
              AmathubaGrade.fromJson(Map<String, dynamic>.from(row as Map)),
        )
        .toList();
  }

  Future<AmathubaGrade> grade(String id, {bool preferCached = false}) =>
      learningRead(
        ('grade', id),
        maxAge: const Duration(minutes: 1),
        preferCached: preferCached,
        fetch: () => _fetchGrade(id),
      );

  Future<AmathubaGrade> _fetchGrade(String id) async {
    final data = await graphql(
      r'''query UserGrade($gradeId: String!) {
      userGrade(gradeId: $gradeId) { id name value feedback { text viewUrl } }
    }''',
      {'gradeId': id},
      operationName: 'UserGrade',
    );
    if (data['userGrade'] is! Map) {
      throw const AmathubaException.of(
        Trouble.gone,
        message:
            'Amathuba no longer has this mark. Go back and refresh the list.',
      );
    }

    return AmathubaGrade.fromJson(
      Map<String, dynamic>.from(data['userGrade'] as Map),
    );
  }

  Future<AmathubaUpdatePage> updates({
    String? cursor,
    bool preferCached = false,
  }) => cursor != null
      ? _fetchUpdates(cursor)
      : learningRead(
          ('updates', null),
          maxAge: const Duration(minutes: 1),
          preferCached: preferCached,
          fetch: () => _fetchUpdates(null),
        );

  Future<AmathubaUpdatePage> _fetchUpdates(String? cursor) async {
    final data = await graphql(
      r'''query UpdateAlertsPage($id: String, $pageSize: Int) {
      updateAlertsPage(id: $id, pageSize: $pageSize) {
        next alerts { id message date organization { id name }
          ... on AnnouncementAvailableAlert { announcementId }
          ... on AnnouncementUpdatedAlert { announcementId }
          ... on GradeReleasedAlert { gradeId }
          ... on GradeUpdatedAlert { gradeId }
        }
      }
    }''',
      {'id': cursor, 'pageSize': 30},
      operationName: 'UpdateAlertsPage',
    );
    final page = data['updateAlertsPage'] as Map?;
    final rows = page?['alerts'];
    if (rows is! List) {
      throw const AmathubaException.of(
        Trouble.noAnswer,
        detail: 'No list of updates',
      );
    }

    final next = page?['next'] as String?;
    return (
      items: rows
          .map(
            (row) =>
                AmathubaUpdate.fromJson(Map<String, dynamic>.from(row as Map)),
          )
          .toList(),
      next: next == null || next.isEmpty ? null : next,
    );
  }

  Future<AmathubaAnnouncement> announcement(
    String id, {
    bool preferCached = false,
  }) => learningRead(
    ('announcement', id),
    preferCached: preferCached,
    fetch: () => _fetchAnnouncement(id),
  );

  Future<AmathubaAnnouncement> _fetchAnnouncement(String id) async {
    final data = await graphql(
      r'''query Announcement($announcementId: String!) {
      announcement(id: $announcementId) { title body bodyHtml }
    }''',
      {'announcementId': id},
      operationName: 'Announcement',
    );
    if (data['announcement'] is! Map) {
      throw const AmathubaException.of(
        Trouble.gone,
        message: 'Amathuba no longer has this announcement. Go back and refresh the list.',
      );
    }

    return AmathubaAnnouncement.fromJson(
      Map<String, dynamic>.from(data['announcement'] as Map),
    );
  }
}
