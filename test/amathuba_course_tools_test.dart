import 'dart:async';
import 'dart:convert';

import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/course_tools_api.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support/amathuba_fixtures.dart';

class _UnwritablePhotoCache extends Fake implements BaseCacheManager {
  @override
  Future<FileInfo?> getFileFromCache(
    String key, {
    bool ignoreMemCache = false,
  }) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #putFile) {
      throw const FormatException('Cache offline');
    }

    return super.noSuchMethod(invocation);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('opaque course IDs resolve from the trusted course home URL', () {
    AmathubaCourse course(String url) => AmathubaCourse.fromJson({
      'organization': {'id': 'opaque-id', 'homeUrl': url},
    });
    expect(
      course('https://amathuba.uct.ac.za/d2l/home/123').orgUnitId?.number,
      '123',
    );
    expect(
      course('https://amathuba.uct.ac.za/d2l/home?ou=456').orgUnitId?.number,
      '456',
    );
    expect(course('https://other.example/d2l/home/123').orgUnitId, isNull);
    expect(course('https://amathuba.uct.ac.za/d2l/home/x').orgUnitId, isNull);
    // Not even when it looks like a number.
    expect(
      AmathubaCourse.fromJson({
        'organization': {'id': '123'},
      }).orgUnitId,
      isNull,
    );
  });
  test(
    'REST versions negotiate supported versions and share discovery',
    () async {
      final api = await learningClient((r) async {
        expect(r.headers['Authorization'], 'Bearer own-access');
        expect(r.followRedirects, isFalse);
        expect(r.url.path, '/d2l/api/le/1.95/123/dropbox/folders/');
        return learningResponse([]);
      });
      expect(await api.assignments(orgUnit(123)), isEmpty);
      expect(
        await api.lmsPath('lp', '123/groups/'),
        '/d2l/api/lp/1.64/123/groups/',
      );
      // What the graph calls a course has no place in an address.
      await expectLater(
        api.lmsPath('le', '${graphId(123)}/news/'),
        throwsA(isA<AssertionError>()),
      );
    },
  );
  test(
    'Opening a receipt reuses the list request and retry fetches it again',
    () async {
      final firstRequest = Completer<http.Response>();
      var requests = 0;
      final api = await learningClient((request) async {
        expect(request.url.path, endsWith('/5/submissions/mysubmissions/'));
        if (++requests == 1) return firstRequest.future;
        return learningResponse([]);
      });

      final list = api.assignmentRecords(orgUnit(123), '5');
      final detail = api.assignmentRecords(
        orgUnit(123),
        '5',
        preferCached: true,
      );
      firstRequest.complete(learningResponse([]));
      await Future.wait([list, detail]);
      expect(requests, 1);

      await api.assignmentRecords(orgUnit(123), '5', preferCached: true);
      expect(requests, 1);
      await api.assignmentRecords(orgUnit(123), '5');
      expect(requests, 2);

      await api.disconnect();
      await expectLater(
        api.assignmentRecords(orgUnit(123), '5', preferCached: true),
        throwsA(isA<AmathubaException>()),
      );
      expect(requests, 2);
    },
  );
  test('assignment receipt preserves files, group feedback, dates and an actual zero score', () async {
    final api = await learningClient((r) async {
      expect(
        r.url.path,
        endsWith('/123/dropbox/folders/5/submissions/mysubmissions/'),
      );
      return learningResponse([
        {
          'Entity': {'EntityId': 18, 'EntityType': 'Group'},
          'Status': 3,
          'Feedback': {
            'Score': 0,
            'Feedback': {'Html': '<p>Please revise</p>'},
            'Files': [
              {'FileId': 4, 'FileName': 'feedback.pdf'},
            ],
          },
          'Submissions': [
            {
              'Id': 8,
              'SubmissionDate': '2026-11-13T10:30:00Z',
              'SubmittedBy': {'DisplayName': 'Partner'},
              'Comment': {'Text': 'Our report'},
              'Files': [
                {'FileId': 9, 'FileName': 'report.pdf', 'Size': 64},
              ],
            },
          ],
        },
      ]);
    });
    final record = (await api.assignmentRecords(orgUnit(123), '5')).single;
    expect(record.submitted, isTrue);
    expect(record.score, 0);
    expect(record.entityType, 'group');
    expect(record.submissions.single.date, DateTime.utc(2026, 11, 13, 10, 30));
    expect(
      await api.assignmentFilePath(
        orgUnit(123),
        '5',
        record.feedbackFiles.single,
        feedbackRecord: record,
      ),
      endsWith('/feedback/group/18/attachments/4'),
    );
    expect(
      await api.assignmentFilePath(
        orgUnit(123),
        '5',
        record.submissions.single.files.single,
        submissionId: '8',
      ),
      endsWith('/submissions/8/files/9'),
    );
  });
  test(
    'completed work and published feedback do not invent a submission receipt',
    () {
      final record = AmathubaAssignmentRecord.fromJson({
        'Entity': {'EntityId': 1, 'EntityType': 'User'},
        'Status': 3,
        'CompletionDate': '2026-11-15T10:00:00Z',
        'Submissions': [],
        'Feedback': {'Score': 10},
      });
      expect(record.submitted, isFalse);
      expect(record.completed, isNotNull);
    },
  );
  test(
    'submission failures remain errors instead of becoming not submitted',
    () async {
      final api = await learningClient(
        (_) async => learningResponse({}, status: 403),
      );
      await expectLater(
        api.assignmentRecords(orgUnit(123), '5'),
        throwsA(
          isA<AmathubaException>().having((e) => e.statusCode, 'status', 403),
        ),
      );
    },
  );
  test('download blocks redirects and HTML sign-in responses', () async {
    var calls = 0;
    final api = await learningClient((r) async {
      calls++;
      if (calls == 1) {
        return http.Response(
          '',
          302,
          headers: {'location': 'https://other.example/file'},
        );
      }
      return http.Response(
        '<html>Sign in</html>',
        200,
        headers: {'content-type': 'text/html'},
      );
    });
    await expectLater(
      api.downloadLearningFile('/d2l/api/le/1.95/123/file'),
      throwsA(isA<AmathubaException>()),
    );
    await expectLater(
      api.downloadLearningFile('/d2l/api/le/1.95/123/file'),
      throwsA(isA<AmathubaException>()),
    );
    await expectLater(
      api.downloadLearningFile('https://other.example/file'),
      throwsA(isA<AmathubaException>()),
    );
    expect(calls, 2);
  });
  test('download returns file bytes and content type', () async {
    final api = await learningClient(
      (_) async => http.Response.bytes(
        [1, 2, 3],
        200,
        headers: {'content-type': 'application/pdf'},
      ),
    );
    final file = await api.downloadLearningFile('/d2l/api/le/1.95/123/file');
    expect(file.bytes, [1, 2, 3]);
    expect(file.contentType, 'application/pdf');
  });
  test('in-flight tenant response cannot survive disconnect', () async {
    final started = Completer<void>(), response = Completer<http.Response>();
    final api = await learningClient((_) {
      started.complete();
      return response.future;
    });
    final pending = api.lms('GET', '/d2l/api/le/1.95/123/dropbox/folders/');
    final assertion = expectLater(
      pending,
      throwsA(
        isA<AmathubaException>().having(
          (e) => e.signInRequired,
          'requires reconnect',
          true,
        ),
      ),
    );
    await started.future;
    await api.disconnect();
    response.complete(
      learningResponse([
        {'Name': 'Private'},
      ]),
    );
    await assertion;
  });
  test('discussion pages use page numbers and thread filters', () async {
    final api = await learningClient((r) async {
      expect(r.url.queryParameters['pageNumber'], '2');
      expect(r.url.queryParameters['threadId'], '7');
      expect(r.url.queryParameters['threadsOnly'], isNull);
      expect(r.url.queryParameters['sort'], 'creationdate');
      return learningResponse([postFixture(9, parent: 7)]);
    });
    final page = await api.discussionPosts(
      orgUnit(123),
      '2',
      '3',
      page: 2,
      threadId: '7',
    );
    expect(page.items.single.parentId, '7');
    expect(page.hasMore, isFalse);
  });

  test('the newest threads are read once, until the student writes', () async {
    var reads = 0, writes = 0, status = 200;
    final api = await learningClient((r) async {
      r.method == 'GET' ? reads++ : writes++;
      return r.method == 'GET'
          ? learningResponse([postFixture(7)])
          : learningResponse(postFixture(8), status: status);
    });
    Future<void> read({bool preferCached = true, int page = 1}) =>
        api.discussionPosts(
          orgUnit(123),
          '2',
          '3',
          page: page,
          preferCached: preferCached,
        );
    Future<void> write() => api.createDiscussionPost(
      orgUnit(123),
      '2',
      '3',
      subject: 'Question',
      message: 'Which venue?',
    );

    await read();
    await read();
    expect(reads, 1, reason: 'the list of topics has just read it');
    await read(preferCached: false);
    await read(page: 2);
    await read(page: 2);
    expect(reads, 4);
    await write();
    await read();
    expect(reads, 5);
    // Nobody knows whether this one arrived.
    status = 503;
    await expectLater(write(), throwsA(isA<AmathubaException>()));
    await read();
    expect((reads, writes), (6, 2));
  });

  test('discussion photos share an authenticated request and suppress anonymous IDs', () async {
    var reads = 0;
    final api = await learningClient((request) async {
      reads++;
      expect(request.url.path, '/d2l/api/lp/1.64/profile/user/42/image');
      expect(request.url.queryParameters['size'], '128');
      expect(request.headers['Authorization'], 'Bearer own-access');
      expect(request.followRedirects, isFalse);
      return http.Response.bytes(
        [1, 2, 3],
        200,
        headers: {'content-type': 'image/png'},
      );
    }, profileImageCache: _UnwritablePhotoCache());
    final post = {...postFixture(7), 'PostingUserId': 42};
    expect(AmathubaDiscussionPost.fromJson(post).authorId, '42');
    expect(
      AmathubaDiscussionPost.fromJson({...post, 'IsAnonymous': true}).authorId,
      isNull,
    );
    expect(
      AmathubaDiscussionPost.fromJson({...post, 'IsDeleted': true}).authorId,
      isNull,
    );
    expect(await api.profilePhoto('0'), isNull);
    expect(
      await Future.wait([api.profilePhoto('42'), api.profilePhoto('42')]),
      [
        [1, 2, 3],
        [1, 2, 3],
      ],
    );
    expect(await api.profilePhoto('42'), [1, 2, 3]);
    expect(reads, 1);
    await api.disconnect();
    await expectLater(
      api.profilePhoto('42'),
      throwsA(isA<AmathubaException>()),
    );
  });
  test('reply uses documented plain text payload and correct parent without retrying rejected writes', () async {
    var calls = 0;
    final api = await learningClient((r) async {
      calls++;
      expect(r.method, 'POST');
      expect(jsonDecode(r.body), {
        'ParentPostId': 7,
        'Subject': 'Re: question',
        'Message': {'Content': '<literal text>', 'Type': 'Text'},
        'IsAnonymous': false,
      });
      return learningResponse({}, status: 403);
    });
    await expectLater(
      api.createDiscussionPost(
        orgUnit(123),
        '2',
        '3',
        subject: ' Re: question ',
        message: ' <literal text> ',
        parentId: '7',
      ),
      throwsA(isA<AmathubaException>()),
    );
    expect(calls, 1);
    await expectLater(
      api.createDiscussionPost(
        orgUnit(123),
        '2',
        '3',
        subject: ' ',
        message: 'Body',
      ),
      throwsA(isA<AmathubaException>()),
    );
    expect(calls, 1);
  });
  test(
    'group pagination consumes Objects and only follows safe bookmarks',
    () async {
      final api = await learningClient((r) async {
        if (r.url.path.endsWith('/groups/')) {
          final second = r.url.queryParameters['bookmark'] != null;
          return learningResponse({
            'Objects': [groupFixture(second ? 9 : 8)],
            'Next': second
                ? null
                : '/d2l/api/lp/1.64/123/groups/?bookmark=next%2Bpage',
          });
        }
        if (r.url.path.endsWith('selfEnrollmentAvailable')) {
          return learningResponse({'Objects': [], 'Next': null});
        }
        return learningResponse([categoryFixture()]);
      });
      expect((await api.courseGroups(orgUnit(123))).mine.map((g) => g.id), [
        '8',
        '9',
      ]);
      final unsafe = await learningClient(
        (_) async => learningResponse({
          'Objects': [],
          'Next': 'https://other.example/?bookmark=x',
        }),
      );
      await expectLater(
        unsafe.courseGroups(orgUnit(123)),
        throwsA(isA<AmathubaException>()),
      );
    },
  );
  test(
    'repeated group bookmarks fail instead of claiming all groups were loaded',
    () async {
      final api = await learningClient(
        (_) async =>
            learningResponse({'Objects': [], 'Next': '?bookmark=same'}),
      );
      await expectLater(
        api.courseGroups(orgUnit(123)),
        throwsA(isA<AmathubaException>()),
      );
    },
  );
  test(
    'one line about groups asks for the open ones only without own',
    () async {
      for (final own in [true, false]) {
        final asked = <String>[];
        final api = await learningClient((r) async {
          asked.add(r.url.pathSegments.lastWhere((part) => part.isNotEmpty));
          final mine = asked.last == 'groups';
          return learningResponse({
            'Objects': [if (own || !mine) groupFixture(mine ? 8 : 9)],
            'Next': null,
          });
        });
        final groups = await api.courseGroups(orgUnit(123), brief: true);
        expect(groups.mine, hasLength(own ? 1 : 0));
        expect(groups.available, hasLength(own ? 0 : 1));
        expect(asked, ['groups', if (!own) 'selfEnrollmentAvailable']);
      }
    },
  );

  test(
    'unavailable join list retains enrolled groups and category restrictions',
    () async {
      final api = await learningClient((r) async {
        if (r.url.path.endsWith('/groups/')) {
          return learningResponse({
            'Objects': [groupFixture(8)],
            'Next': null,
          });
        }
        return learningResponse({}, status: 403);
      });
      final groups = await api.courseGroups(orgUnit(123));
      expect(groups.mine, hasLength(1));
      expect(groups.availableError, isNotNull);
      expect(groups.categoryError, isNotNull);
    },
  );
  test(
    'join and leave always use current user and re-check membership',
    () async {
      final mutations = <http.Request>[];
      final api = await learningClient((r) async {
        if (r.method != 'GET') {
          mutations.add(r);
          return http.Response('', 200);
        }
        if (r.url.path.endsWith('/groups/')) {
          return learningResponse({
            'Objects': [groupFixture(8)],
            'Next': null,
          });
        }
        if (r.url.path.endsWith('selfEnrollmentAvailable')) {
          return learningResponse({
            'Objects': [groupFixture(9)],
            'Next': null,
          });
        }
        if (r.url.path.endsWith('whoami')) {
          return learningResponse({'Identifier': '42'});
        }
        return learningResponse([categoryFixture()]);
      });
      await api.joinCourseGroup(
        orgUnit(123),
        AmathubaGroup.fromJson(groupFixture(9)),
      );
      await api.leaveCourseGroup(
        orgUnit(123),
        AmathubaGroup.fromJson(groupFixture(8)),
      );
      expect(mutations.map((r) => r.method), ['POST', 'DELETE']);
      expect(jsonDecode(mutations.first.body), {'UserId': 42});
      expect(
        mutations.last.url.path,
        endsWith('/groupcategories/4/groups/8/enrollments/42'),
      );
      await expectLater(
        api.joinCourseGroup(
          orgUnit(123),
          AmathubaGroup.fromJson(groupFixture(12)),
        ),
        throwsA(isA<AmathubaException>()),
      );
      expect(mutations, hasLength(2));
    },
  );
  test('assigned, expired and not-yet-open groups cannot be left through self-enrolment', () {
    final now = DateTime.utc(2026, 11, 15);
    expect(
      AmathubaGroupCategory.fromJson(categoryFixture(style: 0))
          .canSelfEnroll(now),
      isFalse,
    );
    expect(
      AmathubaGroupCategory.fromJson({
        ...categoryFixture(),
        'SelfEnrollmentExpiryDate': now.toIso8601String(),
      }).canSelfEnroll(now),
      isFalse,
    );
    expect(
      AmathubaGroupCategory.fromJson({
        ...categoryFixture(),
        'SelfEnrollmentStartDate': '2026-11-16T00:00:00Z',
      }).canSelfEnroll(now),
      isFalse,
    );
    expect(
      AmathubaGroupCategory.fromJson(categoryFixture()).canSelfEnroll(now),
      isTrue,
    );
  });
  test(
    'a write bound to an old account session never reaches the server',
    () async {
      var requests = 0;
      final api = await learningClient((_) async {
        requests++;
        return learningResponse({});
      });
      final session = api.sessionRevision;
      await api.disconnect();
      await expectLater(
        api.lms(
          'POST',
          '/d2l/api/le/1.95/123/discussions',
          body: {},
          expectedSession: session,
        ),
        throwsA(isA<AmathubaException>()),
      );
      expect(requests, 0);
    },
  );
  test('discussion participation respects start and closing instants', () {
    final now = DateTime.utc(2026, 11, 15);
    AmathubaDiscussion topic(Map<String, dynamic> dates) =>
        AmathubaDiscussion.fromJson({'TopicId': 3, ...dates}, isTopic: true);
    expect(topic({'StartDate': now.toIso8601String()}).canPost(now), isTrue);
    expect(
      topic({
        'StartDate': now.add(const Duration(seconds: 1)).toIso8601String(),
      }).canPost(now),
      isFalse,
    );
    expect(topic({'EndDate': now.toIso8601String()}).canPost(now), isFalse);
  });
}
