import '../../data/amathuba/amathuba_learning.dart';
import 'amathuba_client.dart';

export '../../data/amathuba/amathuba_learning.dart';

/// Read-only queries extracted from Pulse and verified against UCT's tenant.
extension AmathubaLearning on AmathubaClient {
  Future<List<AmathubaCourse>> courses({bool preferCached = false}) =>
      learningRead(
        ('courses', null),
        preferCached: preferCached,
        fetch: _fetchCourses,
      );

  Future<List<AmathubaCourse>> _fetchCourses() async {
    final result = <String, AmathubaCourse>{};
    final cursors = <String>{};
    String? next;
    do {
      final data = await graphql(
        r'''query EnrollmentPage($id: String) {
        enrollmentPage(id: $id) {
          enrollments { pinned notifications { assignmentsCount discussionsCount } organization { id name code homeUrl isActive hasGradesEnabled semester { name } } }
          next
        }
      }''',
        {'id': next},
        operationName: 'EnrollmentPage',
      );
      final page = data['enrollmentPage'] as Map?;
      final rows = page?['enrollments'];
      if (rows is! List) {
        throw const AmathubaException(
          'Your course list could not load. Try again.',
        );
      }
      for (final row in rows) {
        final course = AmathubaCourse.fromJson(
          Map<String, dynamic>.from(row as Map),
        );
        result[course.id] = course;
      }
      next = page?['next'] as String?;
      if (next != null && next.isEmpty) next = null;
      if (next != null && !cursors.add(next)) {
        throw const AmathubaException(
          'Amathuba repeated a course page. Please retry.',
        );
      }
    } while (next != null);
    return result.values.toList()..sort(
      (a, b) =>
          a.active != b.active ? (a.active ? -1 : 1) : a.name.compareTo(b.name),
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
      throw const AmathubaException('Grades could not load. Try again.');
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
      throw const AmathubaException('This grade is no longer available.');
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
      throw const AmathubaException(
        'Your course updates could not load. Try again.',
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
      throw const AmathubaException(
        'This announcement is no longer available.',
      );
    }

    return AmathubaAnnouncement.fromJson(
      Map<String, dynamic>.from(data['announcement'] as Map),
    );
  }
}
