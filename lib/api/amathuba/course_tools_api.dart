import '../../data/amathuba/brightspace_json.dart';
import '../../data/amathuba/course_tools_models.dart';
import 'amathuba_client.dart';

export '../../data/amathuba/course_tools_models.dart';

extension AmathubaCourseTools on AmathubaClient {
  Future<List<AmathubaAssignment>> assignments(
    String orgUnitId, {
    bool preferCached = false,
  }) => learningRead(
    ('assignments', orgUnitId),
    preferCached: preferCached,
    fetch: () async => brightspaceRows(
      await lms(
        'GET',
        await lmsPath('le', '${brightspaceId(orgUnitId)}/dropbox/folders/'),
      ),
    ).map(AmathubaAssignment.fromJson).toList(),
  );

  Future<List<AmathubaAssignmentRecord>> assignmentRecords(
    String orgUnitId,
    String folderId, {
    bool preferCached = false,
  }) => learningRead(
    ('assignmentRecords', '$orgUnitId:$folderId'),
    preferCached: preferCached,
    maxAge: const Duration(minutes: 1),
    fetch: () async => brightspaceRows(
      await lms(
        'GET',
        await lmsPath(
          'le',
          '${brightspaceId(orgUnitId)}/dropbox/folders/${brightspaceId(folderId)}/submissions/mysubmissions/',
        ),
      ),
    ).map(AmathubaAssignmentRecord.fromJson).toList(),
  );

  Future<String> assignmentFilePath(
    String orgUnitId,
    String folderId,
    LearningFile file, {
    String? submissionId,
    AmathubaAssignmentRecord? feedbackRecord,
  }) => lmsPath(
    'le',
    '${brightspaceId(orgUnitId)}/dropbox/folders/${brightspaceId(folderId)}/${submissionId != null
        ? 'submissions/${brightspaceId(submissionId)}/files/${brightspaceId(file.id)}'
        : feedbackRecord != null
        ? 'feedback/${feedbackRecord.entityType}/${brightspaceId(feedbackRecord.entityId)}/attachments/${brightspaceId(file.id)}'
        : 'attachments/${brightspaceId(file.id)}'}',
  );

  Future<List<AmathubaDiscussion>> discussionForums(
    String orgUnitId, {
    bool preferCached = false,
  }) => learningRead(
    ('forums', orgUnitId),
    maxAge: const Duration(minutes: 1),
    preferCached: preferCached,
    fetch: () async => brightspaceRows(
      await lms(
        'GET',
        await lmsPath('le', '${brightspaceId(orgUnitId)}/discussions/forums/'),
      ),
    ).map((r) => AmathubaDiscussion.fromJson(r, isTopic: false)).toList(),
  );

  Future<List<AmathubaDiscussion>> discussionTopics(
    String orgUnitId,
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
          '${brightspaceId(orgUnitId)}/discussions/forums/${brightspaceId(forumId)}/topics/',
        ),
      ),
    ).map((r) => AmathubaDiscussion.fromJson(r, isTopic: true)).toList(),
  );

  Future<DiscussionPostPage> discussionPosts(
    String orgUnitId,
    String forumId,
    String topicId, {
    int page = 1,
    String? threadId,
  }) async {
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
        '${await lmsPath('le', '${brightspaceId(orgUnitId)}/discussions/forums/${brightspaceId(forumId)}/topics/${brightspaceId(topicId)}/posts/')}?$query',
      ),
    );
    return (
      items: rows.map(AmathubaDiscussionPost.fromJson).toList(),
      hasMore: rows.length == 50,
    );
  }

  Future<AmathubaDiscussionPost> createDiscussionPost(
    String orgUnitId,
    String forumId,
    String topicId, {
    required String subject,
    required String message,
    String? parentId,
  }) async {
    final session = sessionRevision;
    if (subject.trim().isEmpty || message.trim().isEmpty) {
      throw const AmathubaException(
        'Add a subject and message before posting.',
      );
    }

    final response = await lms(
      'POST',
      await lmsPath(
        'le',
        '${brightspaceId(orgUnitId)}/discussions/forums/${brightspaceId(forumId)}/topics/${brightspaceId(topicId)}/posts/',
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
        throw const AmathubaException(
          'Amathuba returned an invalid group page. Please retry.',
        );
      }
      bookmark = uri.queryParameters['bookmark'];
      if (bookmark == null || bookmark.isEmpty || !seen.add(bookmark)) {
        throw const AmathubaException(
          'Amathuba repeated a group page. Please retry.',
        );
      }
    } while (true);
    return result.values.toList();
  }

  Future<AmathubaGroupList> courseGroups(
    String orgUnitId, {
    bool includeCategories = true,
  }) async {
    final id = brightspaceId(orgUnitId);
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

    await Future.wait([
      loadMine(),
      loadAvailable(),
      if (includeCategories) loadCategories(),
    ]);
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

  Future<void> joinCourseGroup(String orgUnitId, AmathubaGroup group) async {
    // Re-read eligibility immediately before a membership change. The server
    // remains authoritative for limits, category rules and enrolment windows.
    final session = sessionRevision;
    final list = await courseGroups(orgUnitId);
    if (!list.available.any(
      (g) => g.id == group.id && g.categoryId == group.categoryId && !g.full,
    )) {
      throw const AmathubaException(
        'This group is no longer available to join. Refresh the group list.',
      );
    }

    final userId = await _currentLmsUserId();
    await lms(
      'POST',
      await lmsPath(
        'lp',
        '${brightspaceId(orgUnitId)}/groupcategories/${brightspaceId(group.categoryId)}/groups/${brightspaceId(group.id)}/enrollments/',
      ),
      expectedSession: session,
      body: {'UserId': int.parse(userId)},
    );
  }

  Future<void> leaveCourseGroup(String orgUnitId, AmathubaGroup group) async {
    final session = sessionRevision;
    final list = await courseGroups(orgUnitId);
    if (!list.mine.any(
          (g) => g.id == group.id && g.categoryId == group.categoryId,
        ) ||
        list.categories[group.categoryId]?.canSelfEnroll(DateTime.now()) !=
            true) {
      throw const AmathubaException(
        'You cannot leave this group through self-enrolment now. Open Amathuba or contact your lecturer.',
      );
    }

    final userId = await _currentLmsUserId();
    await lms(
      'DELETE',
      await lmsPath(
        'lp',
        '${brightspaceId(orgUnitId)}/groupcategories/${brightspaceId(group.categoryId)}/groups/${brightspaceId(group.id)}/enrollments/$userId',
      ),
      expectedSession: session,
    );
  }
}
