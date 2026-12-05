import 'dart:async';
import 'dart:convert';

import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(
    () => FlutterSecureStorage.setMockInitialValues({
      'amathuba.mobile.oauth.v1': jsonEncode({
        'access': 'test-access',
        'refresh': 'test-refresh',
        'expires': '2099-01-01T00:00:00Z',
      }),
    }),
  );
  Future<AmathubaClient> client(
    Future<http.Response> Function(http.Request) handler,
  ) async {
    final result = AmathubaClient(httpClient: MockClient(handler));
    await result.restore();
    return result;
  }

  Map<String, dynamic> course(String id, String name) => {
    'organization': {
      'id': id,
      'name': name,
      'isActive': true,
      'hasGradesEnabled': true,
    },
  };
  http.Response response(Object data) =>
      http.Response(jsonEncode({'data': data}), 200);

  test(
    'navigation reuses grades by ID and refresh replaces the cached result',
    () async {
      var requests = 0;
      final api = await client((r) async {
        final id = jsonDecode(r.body)['variables']['gradeId'];
        return response({
          'userGrade': {'id': id, 'value': '${++requests}'},
        });
      });
      expect((await api.grade('mark')).value, '1');
      expect((await api.grade('mark', preferCached: true)).value, '1');
      expect((await api.grade('other', preferCached: true)).value, '2');
      expect((await api.grade('mark')).value, '3');
      expect((await api.grade('mark', preferCached: true)).value, '3');

      await api.disconnect();
      FlutterSecureStorage.setMockInitialValues({
        'amathuba.mobile.oauth.v1': jsonEncode({
          'access': 'other-account',
          'expires': '2099-01-01T00:00:00Z',
        }),
      });
      await api.restore();
      expect((await api.grade('mark', preferCached: true)).value, '4');
    },
  );

  test(
    'overlapping enrollment reads share a request and failed pages are retried',
    () async {
      final waiting = Completer<http.Response>();
      var requests = 0;
      final api = await client((_) async {
        if (++requests == 1) return waiting.future;
        return response({
          'enrollmentPage': {
            'enrollments': [course('a', 'Algebra')],
          },
        });
      });
      final overview = api.courses();
      final navigation = api.courses(preferCached: true);
      final rejected = [
        expectLater(overview, throwsA(isA<AmathubaException>())),
        expectLater(navigation, throwsA(isA<AmathubaException>())),
      ];
      waiting.complete(response({'enrollmentPage': null}));
      await Future.wait(rejected);
      expect(requests, 1);
      expect((await api.courses(preferCached: true)).single.id, 'a');
      expect((await api.courses(preferCached: true)).single.id, 'a');
      expect(requests, 2);
    },
  );

  test(
    'courses follow next cursors, merge duplicate IDs and sort names',
    () async {
      final cursors = <Object?>[];
      final api = await client((r) async {
        expect(r.headers['Authorization'], 'Bearer test-access');
        final body = jsonDecode(r.body) as Map;
        expect(body['operationName'], 'EnrollmentPage');
        expect(body['query'], contains('pinned'));
        final cursor = (body['variables'] as Map)['id'];
        cursors.add(cursor);
        return response({
          'enrollmentPage': {
            'enrollments': cursor == null
                ? [course('b', 'Biology'), course('a', 'Algebra')]
                : [course('a', 'Algebra'), course('c', 'Chemistry')],
            'next': cursor == null ? 'second-page' : '',
          },
        });
      });
      final courses = await api.courses();
      expect(cursors, [null, 'second-page']);
      expect(courses.map((c) => c.id), ['a', 'b', 'c']);
    },
  );
  test('repeated course cursor fails instead of hanging or claiming complete results', () async {
    final api = await client(
      (_) async => response({
        'enrollmentPage': {'enrollments': <Object>[], 'next': 'same'},
      }),
    );
    await expectLater(api.courses(), throwsA(isA<AmathubaException>()));
  });
  test('grade values and published feedback are preserved without inventing averages', () async {
    final api = await client((r) async {
      final body = jsonDecode(r.body) as Map;
      expect((body['variables'] as Map)['orgId'], 'course-id');
      return response({
        'userGrades': [
          {
            'id': 'one',
            'name': 'Essay',
            'value': '16 / 20',
            'feedback': {'text': '<p>Clear argument.</p>'},
          },
          {
            'id': 'two',
            'name': 'Exam',
            'value': 'Not released',
            'feedback': null,
          },
        ],
      });
    });
    final grades = await api.grades('course-id');
    expect(grades.first.value, '16 / 20');
    expect(grades.first.feedback, '<p>Clear argument.</p>');
    expect(grades.last.feedback, isNull);
  });
  test(
    'updates keep announcement and grade identifiers plus next-page cursor',
    () async {
      final api = await client((r) async {
        final body = jsonDecode(r.body) as Map;
        expect((body['variables'] as Map)['id'], 'cursor');
        return response({
          'updateAlertsPage': {
            'next': 'older',
            'alerts': [
              {
                'id': 'a',
                'message': 'Exam venue changed',
                'date': '2026-11-14T12:00:00Z',
                'organization': {'id': 'course', 'name': 'Maths'},
                'announcementId': 'notice',
              },
              {'id': 'b', 'message': 'Mark released', 'gradeId': 'grade'},
            ],
          },
        });
      });
      final page = await api.updates(cursor: 'cursor');
      expect(page.next, 'older');
      expect(page.items.first.announcementId, 'notice');
      expect(page.items.last.gradeId, 'grade');
    },
  );
  test('announcement content loads by its own identifier and rejects unavailable data', () async {
    var calls = 0;
    final api = await client((r) async {
      calls++;
      expect(
        (jsonDecode(r.body)['variables'] as Map)['announcementId'],
        'notice',
      );
      return response({
        'announcement': calls == 1
            ? {'title': 'Exam venue', 'bodyHtml': '<p>New room</p>'}
            : null,
      });
    });
    expect((await api.announcement('notice')).body, '<p>New room</p>');
    await expectLater(
      api.announcement('notice'),
      throwsA(isA<AmathubaException>()),
    );
  });
  test('a blank HTML announcement falls back to the supplied body', () {
    final announcement = AmathubaAnnouncement.fromJson({
      'title': 'Exam venue',
      'bodyHtml': '  ',
      'body': 'Check the updated venue.',
    });
    expect(announcement.body, 'Check the updated venue.');
  });
  test('due-soon and overdue filters respect exact deadlines, completion and undated work', () {
    final now = DateTime.utc(2026, 11, 14, 12);
    AmathubaActivity item(String id, DateTime? due, {bool completed = false}) =>
        AmathubaActivity.fromJson({
          'id': id,
          'dueDate': due?.toIso8601String(),
          'completed': completed,
          'source': {'name': id},
        });
    final items = [
      item('overdue', now.subtract(const Duration(seconds: 1))),
      item('now', now),
      item('week', now.add(const Duration(days: 7))),
      item('done', now.subtract(const Duration(days: 1)), completed: true),
      item('undated', null),
    ];
    expect(
      filterAmathubaWork(
        items,
        AmathubaWorkFilter.overdue,
        now,
      ).map((i) => i.id),
      ['overdue'],
    );
    expect(
      filterAmathubaWork(
        items,
        AmathubaWorkFilter.dueSoon,
        now,
      ).map((i) => i.id),
      ['now'],
    );
    expect(
      filterAmathubaWork(
        items,
        AmathubaWorkFilter.completed,
        now,
      ).map((i) => i.id),
      ['done'],
    );
    expect(filterAmathubaWork(items, AmathubaWorkFilter.toDo, now).length, 4);
  });
  test('course year and pinned filters combine with search and preserve undated courses', () {
    AmathubaCourse course(
      String code,
      String name,
      bool pinned, {
      String? semester,
    }) => AmathubaCourse.fromJson({
      'pinned': pinned,
      'organization': {
        'id': code,
        'code': code,
        'name': name,
        'semester': semester == null ? null : {'name': semester},
      },
    });
    final courses = [
      course('CSC2001F_2026', 'Computer Science', true),
      course('ACC1021F_2025', 'Accounting', true),
      course('CSC2002S_2026', 'Computer Science II', false),
      course('SSC', 'Student Council', true),
      course('MAM2001F', 'Maths', false),
      course('ECO', 'Economics 2026 | Course', false),
      course('LAB', 'Lab', false, semester: 'Semester 1 2026'),
    ];
    expect(courses[0].year, 2026);
    expect(courses[1].year, 2025);
    expect(courses[3].year, isNull);
    expect(courses[4].year, isNull);
    expect(courses[5].year, 2026);
    expect(courses[6].year, 2026);
    expect(
      filterAmathubaCourses(
        courses,
        year: 2026,
        pinnedOnly: true,
        search: 'COMPUTER',
      ).map((c) => c.code),
      ['CSC2001F_2026'],
    );
    expect(
      filterAmathubaCourses(
        courses,
        year: 0,
        pinnedOnly: true,
      ).map((c) => c.code),
      ['SSC'],
    );
    expect(filterAmathubaCourses(courses, pinnedOnly: true).length, 3);
    expect(filterAmathubaCourses(courses).length, 7);
  });
  test('year and pinned selections survive filter-store recreation and can be reset', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await AmathubaCourseFilterStore(preferences)
        .save(year: 2026, pinnedOnly: true);
    final stored = preferences.getString(AmathubaCourseFilterStore.key)!;
    SharedPreferences.setMockInitialValues({
      AmathubaCourseFilterStore.key: stored,
    });
    final restored = AmathubaCourseFilterStore(
      await SharedPreferences.getInstance(),
    );
    expect(restored.read(), (year: 2026, pinnedOnly: true));
    await restored.save(pinnedOnly: false);
    expect(
      AmathubaCourseFilterStore(await SharedPreferences.getInstance()).read(),
      (year: null, pinnedOnly: false),
    );
  });
  test('invalid stored filter data restores safe defaults', () async {
    SharedPreferences.setMockInitialValues({
      AmathubaCourseFilterStore.key: 'broken JSON',
    });
    expect(
      AmathubaCourseFilterStore(await SharedPreferences.getInstance()).read(),
      (year: null, pinnedOnly: false),
    );
    SharedPreferences.setMockInitialValues({
      AmathubaCourseFilterStore.key: '{"year":99999,"pinnedOnly":true}',
    });
    expect(
      AmathubaCourseFilterStore(await SharedPreferences.getInstance()).read(),
      (year: null, pinnedOnly: true),
    );
  });
}
