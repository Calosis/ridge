import '../../data/amathuba/brightspace_json.dart';
import '../../data/amathuba/course_tools_models.dart';
import 'amathuba_client.dart';
import 'told_read.dart';

export '../../data/amathuba/course_tools_models.dart';

extension AmathubaCourseTools on AmathubaClient {
  Future<List<AmathubaAssignment>> assignments(
    OrgUnit orgUnitId, {
    bool preferCached = false,
  }) => learningRead(
    ('assignments', orgUnitId.number),
    preferCached: preferCached,
    fetch: () async => brightspaceRows(
      await lms('GET', await lmsPath('le', '$orgUnitId/dropbox/folders/')),
    ).map(AmathubaAssignment.fromJson).toList(),
  );

  Future<List<AmathubaAssignmentRecord>> assignmentRecords(
    OrgUnit orgUnitId,
    String folderId, {
    bool preferCached = false,
  }) => learningRead(
    ('assignmentRecords', '$orgUnitId:$folderId'),
    refusalStays: true,
    preferCached: preferCached,
    maxAge: const Duration(minutes: 1),
    fetch: () => toldRead(
      'assignment status',
      read: () async => lms(
        'GET',
        await lmsPath(
          'le',
          '$orgUnitId/dropbox/folders/${brightspaceId(folderId)}/submissions/mysubmissions/',
        ),
      ),
      understand: (answer) =>
          brightspaceRows(answer)
              .map(AmathubaAssignmentRecord.fromJson)
              .toList(),
    ),
  );

  Future<String> assignmentFilePath(
    OrgUnit orgUnitId,
    String folderId,
    LearningFile file, {
    String? submissionId,
    AmathubaAssignmentRecord? feedbackRecord,
  }) => lmsPath(
    'le',
    '$orgUnitId/dropbox/folders/${brightspaceId(folderId)}/${submissionId != null
        ? 'submissions/${brightspaceId(submissionId)}/files/${brightspaceId(file.id)}'
        : feedbackRecord != null
        ? 'feedback/${feedbackRecord.entityType}/${brightspaceId(feedbackRecord.entityId)}/attachments/${brightspaceId(file.id)}'
        : 'attachments/${brightspaceId(file.id)}'}',
  );

  Future<List<AmathubaDiscussion>> discussionForums(
    OrgUnit orgUnitId, {
    bool preferCached = false,
  }) => learningRead(
    ('forums', orgUnitId.number),
    maxAge: const Duration(minutes: 1),
    preferCached: preferCached,
    fetch: () async => brightspaceRows(
      await lms('GET', await lmsPath('le', '$orgUnitId/discussions/forums/')),
    ).map((r) => AmathubaDiscussion.fromJson(r, isTopic: false)).toList(),
  );

  Future<List<AmathubaDiscussion>> discussionTopics(
    OrgUnit orgUnitId,
    String forumId, {
    bool preferCached = false,
  }) => learningRead(
    ('topics', '$orgUnitId:$forumId'),
    maxAge: const Duration(minutes: 1),
    preferCached: preferCached,
    fetch: () async => brightspaceRows(
      await lms(
        'GET',
        await lmsPath(
          'le',
          '$orgUnitId/discussions/forums/${brightspaceId(forumId)}/topics/',
        ),
      ),
    ).map((r) => AmathubaDiscussion.fromJson(r, isTopic: true)).toList(),
  );

  /// The newest threads of a topic stand in the list of topics and at the top
  /// of the topic itself, so that page is kept for a moment. The others are not.
  Future<DiscussionPostPage> discussionPosts(
    OrgUnit orgUnitId,
    String forumId,
    String topicId, {
    int page = 1,
    String? threadId,
    bool preferCached = false,
  }) => page == 1 && threadId == null
      ? learningRead(
          _newestThreads(orgUnitId, forumId, topicId),
          maxAge: const Duration(minutes: 1),
          preferCached: preferCached,
          fetch: () => _fetchPosts(orgUnitId, forumId, topicId, 1, null),
        )
      : _fetchPosts(orgUnitId, forumId, topicId, page, threadId);

  static (String, String?) _newestThreads(
    OrgUnit orgUnitId,
    String forumId,
    String topicId,
  ) => ('threads', '$orgUnitId:$forumId:$topicId');

  Future<DiscussionPostPage> _fetchPosts(
    OrgUnit orgUnitId,
    String forumId,
    String topicId,
    int page,
    String? threadId,
  ) async {
    if (page < 1) throw ArgumentError.value(page, 'page');

    final query = Uri(
      queryParameters: {
        'pageSize': '50',
        'pageNumber': '$page',
        'sort': threadId == null ? '-creationdate' : 'creationdate',
        if (threadId == null) 'threadsOnly': 'true',
        if (threadId != null) 'threadId': brightspaceId(threadId),
      },
    ).query;
    final rows = brightspaceRows(
      await lms(
        'GET',
        '${await lmsPath('le', '$orgUnitId/discussions/forums/${brightspaceId(forumId)}/topics/${brightspaceId(topicId)}/posts/')}?$query',
      ),
    );
    return (
      items: rows.map(AmathubaDiscussionPost.fromJson).toList(),
      hasMore: rows.length == 50,
    );
  }

  Future<AmathubaDiscussionPost> createDiscussionPost(
    OrgUnit orgUnitId,
    String forumId,
    String topicId, {
    required String subject,
    required String message,
    String? parentId,
  }) async {
    final session = sessionRevision;
    if (subject.trim().isEmpty || message.trim().isEmpty) {
      throw const AmathubaException('Write a subject and a message first.');
    }

    final Object? response;
    try {
      response = await lms(
        'POST',
        await lmsPath(
          'le',
          '$orgUnitId/discussions/forums/${brightspaceId(forumId)}/topics/${brightspaceId(topicId)}/posts/',
        ),
        expectedSession: session,
        body: {
          'ParentPostId': parentId == null
              ? null
              : int.parse(brightspaceId(parentId)),
          'Subject': subject.trim(),
          'Message': {'Content': message.trim(), 'Type': 'Text'},
          'IsAnonymous': false,
        },
      );
    } finally {
      // Without an answer it may have arrived all the same.
      forgetRead(_newestThreads(orgUnitId, forumId, topicId));
    }
    return AmathubaDiscussionPost.fromJson(brightspaceObject(response));
  }

  /// Only bookmark values are read from response paging metadata. Never follow
  /// a Next URL with the bearer token.
  Future<List<AmathubaGroup>> _groupPages(String path) async {
    final result = <String, AmathubaGroup>{};
    final seen = <String>{};
    String? bookmark;
    do {
      final data = brightspaceObject(
        await lms(
          'GET',
          '$path${bookmark == null ? '' : '?${Uri(queryParameters: {'bookmark': bookmark}).query}'}',
        ),
      );
      for (final row in brightspaceRows(data['Objects'])) {
        final group = AmathubaGroup.fromJson(row);
        result['${group.categoryId}:${group.id}'] = group;
      }
      final next = data['Next'];
      if (next == null || next == '') break;
      final uri = Uri.tryParse(next.toString());
      if (uri == null ||
          (uri.hasAuthority &&
              (uri.scheme != 'https' || uri.host != 'amathuba.uct.ac.za')) ||
          (uri.path.isNotEmpty && uri.path != path)) {
        throw const AmathubaException.of(
          Trouble.noAnswer,
          detail: 'The group list leads somewhere else',
        );
      }
      bookmark = uri.queryParameters['bookmark'];
      if (bookmark == null || bookmark.isEmpty || !seen.add(bookmark)) {
        throw const AmathubaException.of(
          Trouble.noAnswer,
          detail: 'The group list does not end',
        );
      }
    } while (true);
    return result.values.toList();
  }

  /// With [brief] only what one line about them needs: the student's own, and
  /// those that are open to join only when there are none.
  Future<AmathubaGroupList> courseGroups(
    OrgUnit orgUnitId, {
    bool brief = false,
  }) async {
    final id = orgUnitId;
    var mine = <AmathubaGroup>[];
    Future<void> loadMine() async {
      mine = await _groupPages(
        await lmsPath('lp', '$id/groups/', minimumMinor: 64),
      );
    }

    var available = <AmathubaGroup>[];
    var categories = <String, AmathubaGroupCategory>{};
    String? availableError, categoryError;
    Future<void> loadAvailable() async {
      try {
        available = await _groupPages(
          await lmsPath(
            'lp',
            '$id/groups/selfEnrollmentAvailable',
            minimumMinor: 64,
          ),
        );
      } on AmathubaException catch (e) {
        if (e.signInRequired) rethrow;
        availableError = e.message;
      }
    }

    Future<void> loadCategories() async {
      try {
        final rows = brightspaceRows(
          await lms('GET', await lmsPath('lp', '$id/groupcategories/')),
        );
        categories = {
          for (final row in rows)
            brightspaceId(row['GroupCategoryId']):
                AmathubaGroupCategory.fromJson(row),
        };
      } on AmathubaException catch (e) {
        if (e.signInRequired) rethrow;
        categoryError = e.message;
      }
    }

    if (brief) {
      await loadMine();
      if (mine.isEmpty) await loadAvailable();
    } else {
      await Future.wait([loadMine(), loadAvailable(), loadCategories()]);
    }
    return (
      mine: mine,
      available: available,
      categories: categories,
      availableError: availableError,
      categoryError: categoryError,
    );
  }

  Future<String> _currentLmsUserId() async {
    final data = brightspaceObject(
      await lms('GET', await lmsPath('lp', 'users/whoami')),
    );
    return brightspaceId(data['Identifier']);
  }

  Future<void> joinCourseGroup(OrgUnit orgUnitId, AmathubaGroup group) async {
    // Re-read eligibility immediately before a membership change. The server
    // remains authoritative for limits, category rules and enrolment windows.
    final session = sessionRevision;
    final list = await courseGroups(orgUnitId);
    if (!list.available.any(
      (g) => g.id == group.id && g.categoryId == group.categoryId && !g.full,
    )) {
      throw const AmathubaException(
        'You can’t join this group any more. Refresh the groups to see what is open.',
      );
    }

    final userId = await _currentLmsUserId();
    await lms(
      'POST',
      await lmsPath(
        'lp',
        '$orgUnitId/groupcategories/${brightspaceId(group.categoryId)}/groups/${brightspaceId(group.id)}/enrollments/',
      ),
      expectedSession: session,
      body: {'UserId': int.parse(userId)},
    );
  }

  Future<void> leaveCourseGroup(OrgUnit orgUnitId, AmathubaGroup group) async {
    final session = sessionRevision;
    final list = await courseGroups(orgUnitId);
    if (!list.mine.any(
          (g) => g.id == group.id && g.categoryId == group.categoryId,
        ) ||
        list.categories[group.categoryId]?.canSelfEnroll(DateTime.now()) !=
            true) {
      throw const AmathubaException(
        'You can’t leave this group yourself right now. Ask your lecturer to move you.',
      );
    }

    final userId = await _currentLmsUserId();
    await lms(
      'DELETE',
      await lmsPath(
        'lp',
        '$orgUnitId/groupcategories/${brightspaceId(group.categoryId)}/groups/${brightspaceId(group.id)}/enrollments/$userId',
      ),
      expectedSession: session,
    );
  }
}
