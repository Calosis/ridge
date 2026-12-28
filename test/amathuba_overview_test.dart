import 'dart:async';
import 'dart:convert';

import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/course_names.dart';
import 'package:ridge/core/home_widgets/coursework_feed.dart';
import 'package:ridge/data/amathuba/amathuba_overview.dart';
import 'package:ridge/features/amathuba/amathuba_account.dart';
import 'package:ridge/features/amathuba/amathuba_updates_page.dart';
import 'package:ridge/features/amathuba/courses/amathuba_course_page.dart';
import 'package:ridge/features/amathuba/courses/amathuba_courses_page.dart';
import 'package:ridge/features/amathuba/courses/course_marks.dart';
import 'package:ridge/features/amathuba/amathuba_marks_page.dart';
import 'package:ridge/features/amathuba/amathuba_overview.dart';
import 'package:ridge/features/amathuba/amathuba_page.dart';
import 'package:ridge/features/amathuba/course_pins.dart';
import 'package:ridge/features/amathuba/courses/course_cover.dart';
import 'package:ridge/features/amathuba/open_activity.dart';
import 'package:ridge/features/amathuba/amathuba_work_page.dart';
import 'package:ridge/features/study/study_entries.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_navigation.dart';
import 'package:ridge/ui/ridge_refresh.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'gallery/study_fixture.dart';
import 'support/amathuba_fixtures.dart';

final overviewNow = DateTime.utc(2026, 11, 15, 8);

Future<void> waitForOverview(
  AmathubaOverviewController overview,
  bool Function() ready,
) async {
  final completed = Completer<void>();
  void observe() {
    if (ready() && !completed.isCompleted) completed.complete();
  }

  overview.addListener(observe);
  try {
    observe();
    await completed.future.timeout(const Duration(seconds: 5));
  } finally {
    overview.removeListener(observe);
  }
}

Future<void> waitForDetails(AmathubaOverviewController overview) =>
    waitForOverview(
      overview,
      () =>
          !overview.releasedMarksLoading &&
          !overview.work.loading &&
          // With unread discussions there is something better to say.
          (overview.forums.value != null ||
              overview.currentCourses.any((c) => c.discussionUpdates! > 0)) &&
          overview.groups.value != null &&
          !overview.forums.loading &&
          !overview.groups.loading,
    );

Map<String, dynamic> overviewCourse(
  String id,
  int year, {
  bool pinned = false,
  int discussions = 3,
}) => {
  'pinned': pinned,
  'notifications': {'assignmentsCount': 2, 'discussionsCount': discussions},
  'organization': {
    'id': id,
    'name': 'CSC2001F $year | Computer Science',
    'code': 'CSC2001F_$year',
    'isActive': true,
    'homeUrl':
        'https://amathuba.uct.ac.za/d2l/home/${id == 'current' ? 123 : 124}',
  },
};

const overviewActivities = [
  {
    'id': 'due',
    'completed': false,
    'dueDate': '2026-11-16T10:00:00Z',
    'source': {
      'name': 'Practical report',
      'organization': {'id': 'current', 'name': 'Computer Science'},
    },
  },
  {
    'id': 'late',
    'completed': false,
    'dueDate': '2026-11-14T10:00:00Z',
    'source': {'name': 'Lab questions'},
  },
  {
    'id': 'done',
    'completed': true,
    'dueDate': '2026-11-13T10:00:00Z',
    'source': {'name': 'Quiz'},
  },
];

http.Response overviewResponse(http.Request request, {int discussions = 0}) {
  if (request.url.path == '/graphql') {
    final body = jsonDecode(request.body) as Map;
    final data = switch (body['operationName']) {
      'EnrollmentPage' => {
        'enrollmentPage': {
          'enrollments': [
            overviewCourse('old', 2025, pinned: true),
            overviewCourse('current', 2026, discussions: discussions),
          ],
          'next': null,
        },
      },
      'Activities' => {'activities': overviewActivities},
      'ActivitiesSnapshot' => {
        'previous': [],
        'recent': [],
        'upcoming': overviewActivities,
      },
      'UpdateAlertsPage' => {
        'updateAlertsPage': {
          'alerts': [
            {
              'id': 'notice',
              'message': 'Exam venue changed',
              'date': '2026-11-15T07:00:00Z',
              'organization': {'id': 'current', 'name': 'Computer Science'},
              'announcementId': 'announcement',
            },
            {
              '__typename': 'GradeUpdatedAlert',
              'id': 'grade',
              'message': 'Practical mark updated',
              'date': '2026-11-14T10:00:00Z',
              'organization': {'id': 'current', 'name': 'Computer Science'},
              'gradeId': 'grade',
            },
          ],
          'next': null,
        },
      },
      'UserGrade' => {
        'userGrade': {
          'id': 'grade',
          'name': 'Practical 2',
          'value': '18 / 20',
          'feedback': {'text': '<p>Clear explanation.</p>'},
        },
      },
      _ => <String, dynamic>{},
    };
    return learningResponse({'data': data});
  }
  if (request.url.path.endsWith('/discussions/forums/')) {
    return learningResponse([
      {
        'ForumId': 2,
        'Name': request.url.path.contains('/123/')
            ? 'Practical questions'
            : 'Other course forum',
      },
    ]);
  }
  if (request.url.path.endsWith('/groups/')) {
    return learningResponse({
      'Objects': [groupFixture(8)],
      'Next': null,
    });
  }
  if (request.url.path.endsWith('selfEnrollmentAvailable')) {
    return learningResponse({
      'Objects': [groupFixture(9)],
      'Next': null,
    });
  }
  if (request.url.path.endsWith('/groupcategories/')) {
    return learningResponse([categoryFixture()]);
  }

  throw StateError('Unexpected overview request ${request.url.path}');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('opening a preloaded tab reuses the main feeds', (tester) async {
    final requests = <String>[];
    final api = await learningClient(
      (request) async {
        requests.add(
          request.url.path == '/graphql'
              ? jsonDecode(request.body)['operationName'] as String
              : request.url.path,
        );
        return overviewResponse(request);
      },
      versions: (_) async {
        requests.add('versions');
        return learningResponse(apiVersions);
      },
    );

    Future<void> show({required bool preload}) => tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Offstage(
          offstage: preload,
          child: AmathubaPage(client: api, preload: preload),
        ),
      ),
    );

    await show(preload: true);
    await tester.pumpAndSettle();
    const core = ['EnrollmentPage', 'ActivitiesSnapshot', 'UpdateAlertsPage'];
    expect(requests, unorderedEquals(core));

    await show(preload: false);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
    }
    await tester.pumpAndSettle();
    expect(find.text('Your courses'), findsOneWidget);
    expect(find.byKey(const ValueKey('ridge-refresh-indicator')), findsNothing);
    expect(requests.where(core.contains), unorderedEquals(core));
    expect(requests, containsAll(['UserGrade', 'versions']));
  });

  testWidgets(
    'the overview shows real progress for the menu and pull refresh',
    (tester) async {
      Future<void> settleRefresh() async {
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
        }
        await tester.pumpAndSettle();
      }

      Completer<void>? gate;
      Completer<void>? otherFeeds;
      var enrollments = 0;
      final api = await learningClient((r) async {
        if (r.url.path == '/graphql') {
          final operation = jsonDecode(r.body)['operationName'];
          if (operation == 'EnrollmentPage') {
            enrollments++;
            await gate?.future;
          } else if (operation == 'ActivitiesSnapshot' ||
              operation == 'UpdateAlertsPage') {
            await otherFeeds?.future;
          }
        }
        return overviewResponse(r);
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: AmathubaPage(client: api),
        ),
      );
      await settleRefresh();
      expect(find.byType(RidgeRefresh), findsOneWidget);
      expect(enrollments, 1);

      const indicator = ValueKey('ridge-refresh-indicator');
      gate = Completer<void>();
      otherFeeds = Completer<void>();
      await tester.tap(find.byTooltip('Amathuba options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Refresh now'));
      // The sheet closes first.
      await tester.pump();
      await tester.pump(RidgeMotion.emphasized);
      await tester.pump();
      expect(enrollments, 2);
      expect(find.byKey(indicator), findsOneWidget);
      expect(find.text('Refreshing Amathuba'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      otherFeeds.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      final number = find.descendant(
        of: find.byKey(indicator),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Text && RegExp(r'^\d+%$').hasMatch(widget.data ?? ''),
        ),
      );
      final displayed = tester.widget<Text>(number).data!;
      expect(int.parse(displayed.replaceAll('%', '')), inExclusiveRange(0, 66));
      await tester.pump(RidgeMotion.emphasized);
      expect(find.text('66%'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('66%'), findsOneWidget);
      gate.complete();
      await settleRefresh();
      expect(find.byKey(indicator), findsNothing);

      gate = Completer<void>();
      otherFeeds = Completer<void>();
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, 300),
      );
      await tester.pump();
      expect(enrollments, 3);
      expect(find.byKey(indicator), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      otherFeeds.complete();
      gate.complete();
      await settleRefresh();
      expect(find.byKey(indicator), findsNothing);
    },
  );
  test('overview combines real feeds, prioritises current courses and loads one course focus', () async {
    final api = await learningClient((r) async => overviewResponse(r));
    final overview = AmathubaOverviewController(api, now: () => overviewNow);
    addTearDown(overview.dispose);
    await overview.refresh();
    await waitForDetails(overview);
    expect(overview.currentCourses.map((c) => c.id), ['current']);
    expect(overview.focusedCourseId, 'current');
    expect(overview.work.value, hasLength(3));
    expect(overview.updates.value!.first.id, 'notice');
    expect(overview.releasedMarks.single.grade.value!.value, '18 / 20');
    expect(overview.forums.value!.single.name, 'Practical questions');
    expect(overview.groups.value!.mine, hasLength(1));
    expect(overview.refreshPercent, 100);
    expect(overview.refreshing, isFalse);
  });
  test(
    'main feeds and first mark finish while older alerts and forums wait',
    () async {
      final olderAlerts = Completer<void>();
      final forums = Completer<void>();
      final api = await learningClient((request) async {
        if (request.url.path.endsWith('/discussions/forums/')) {
          await forums.future;
        }
        final response = overviewResponse(request);
        if (request.url.path == '/graphql') {
          final input = jsonDecode(request.body) as Map;
          if (input['operationName'] == 'UpdateAlertsPage') {
            if (input['variables']['id'] != null) {
              await olderAlerts.future;
              return learningResponse({
                'data': {
                  'updateAlertsPage': {'alerts': [], 'next': null},
                },
              });
            }
            final output = jsonDecode(response.body) as Map;
            output['data']['updateAlertsPage']['next'] = 'older';
            return learningResponse(output);
          }
        }
        return response;
      });
      final overview = AmathubaOverviewController(api, now: () => overviewNow);
      addTearDown(overview.dispose);
      try {
        await overview.refresh().timeout(const Duration(seconds: 5));
        expect(overview.refreshing, isFalse);
        expect(overview.refreshPercent, 100);
        expect(overview.courses.value, isNotEmpty);
        expect(overview.updates.value, isNotEmpty);
        await overview.workSettled;
        expect(overview.work.value, isNotEmpty);
        await waitForOverview(
          overview,
          () =>
              overview.releasedMarks.firstOrNull?.grade.value != null &&
              overview.forums.loading,
        );
        expect(overview.releasedMarksLoading, isTrue);
        expect(overview.releasedMarks.single.grade.value!.value, '18 / 20');
      } finally {
        olderAlerts.complete();
        forums.complete();
      }
      await waitForDetails(overview);
    },
  );
  test(
    'feedback and course previews finish while deadlines are still loading',
    () async {
      final activities = Completer<void>();
      final groupRequests = <String>[];
      final api = await learningClient((r) async {
        if (r.url.path == '/graphql' &&
            jsonDecode(r.body)['operationName'] == 'ActivitiesSnapshot') {
          await activities.future;
        }
        if (r.url.path.contains('/group')) groupRequests.add(r.url.path);
        return overviewResponse(r);
      });
      final overview = AmathubaOverviewController(api, now: () => overviewNow);
      addTearDown(overview.dispose);
      final previewsReady = Completer<void>();
      overview.addListener(() {
        if (!previewsReady.isCompleted &&
            overview.releasedMarks.firstOrNull?.grade.value != null &&
            overview.forums.value != null &&
            overview.groups.value != null) {
          previewsReady.complete();
        }
      });
      final refresh = overview.refresh();
      try {
        await previewsReady.future.timeout(const Duration(seconds: 5));
        expect(overview.work.loading, isTrue);
        expect(overview.work.pending, isNotNull);
        // Nobody asks which ones are open as long as there is one of their own.
        expect(groupRequests, ['/d2l/api/lp/1.64/123/groups/']);
        await refresh;
        expect(overview.refreshPercent, 100);
        expect(overview.work.loading, isTrue);
      } finally {
        activities.complete();
        await overview.workSettled;
      }
      expect(overview.work.value, hasLength(3));
    },
  );
  test('one snapshot request loads three weeks and full work adds only the missing weeks', () async {
    final courseResponse = Completer<void>();
    final versionsStarted = Completer<void>();
    final starts = <DateTime>[];
    var snapshotRequests = 0;
    var versionsRequests = 0;
    final api = await learningClient(
      (r) async {
        if (r.url.path == '/graphql') {
          final body = jsonDecode(r.body) as Map;
          if (body['operationName'] == 'EnrollmentPage') {
            await courseResponse.future;
          } else if (body['operationName'] == 'ActivitiesSnapshot') {
            snapshotRequests++;
            final variables = body['variables'] as Map;
            expect(variables, {
              for (final (name, days) in [
                ('start', -14),
                ('middle', -7),
                ('now', 0),
                ('end', 7),
                ('later', 14),
              ])
                name: overviewNow.add(Duration(days: days)).toIso8601String(),
            });
            return learningResponse({
              'data': {
                for (final (alias, start) in [
                  ('previous', 'start'),
                  ('recent', 'middle'),
                  ('upcoming', 'now'),
                ])
                  alias: [
                    {'id': variables[start]},
                    {'id': 'boundary'},
                  ],
              },
            });
          } else if (body['operationName'] == 'Activities') {
            final start = DateTime.parse(body['variables']['start'] as String);
            starts.add(start);
            return learningResponse({
              'data': {
                'activities': [
                  {'id': start.toIso8601String()},
                  {'id': 'boundary'},
                ],
              },
            });
          }
        }
        return overviewResponse(r);
      },
      versions: (r) async {
        expect(r.headers['Authorization'], isNull);
        expect(r.followRedirects, isFalse);
        versionsRequests++;
        versionsStarted.complete();
        return learningResponse(apiVersions);
      },
    );
    final overview = AmathubaOverviewController(api, now: () => overviewNow);
    addTearDown(overview.dispose);
    final refresh = overview.refresh();
    try {
      await versionsStarted.future.timeout(const Duration(seconds: 5));
    } finally {
      courseResponse.complete();
      await refresh;
      await overview.workSettled;
    }
    expect(versionsRequests, 1);
    expect(snapshotRequests, 1);
    expect(starts, isEmpty);
    expect(overview.work.value, hasLength(4));
    final full = await overview.fullWork();
    expect(full, hasLength(7));
    expect(starts, [
      for (final days in [7, 14, 21]) overviewNow.add(Duration(days: days)),
    ]);
    expect(await overview.fullWork(), same(full));
    expect(starts, hasLength(3));
    expect(snapshotRequests, 1);
  });
  test('an update feed failure preserves old updates and does not hide successful sections', () async {
    var fail = false;
    final api = await learningClient((r) async {
      if (r.url.path == '/graphql' &&
          jsonDecode(r.body)['operationName'] == 'UpdateAlertsPage' &&
          fail) {
        return http.Response('', 503);
      }
      return overviewResponse(r);
    });
    final overview = AmathubaOverviewController(api, now: () => overviewNow);
    addTearDown(overview.dispose);
    await overview.refresh();
    await waitForDetails(overview);
    fail = true;
    await overview.refresh();
    expect(overview.updates.trouble, isNotNull);
    // What came before is good enough to say nothing about it.
    expect(overview.updates.error, isNull);
    expect(overview.updates.value, hasLength(2));
    expect(overview.courses.trouble, isNull);
    await overview.workSettled;
    expect(overview.work.trouble, isNull);
    expect(overview.groups.value!.mine, hasLength(1));
    expect(overview.refreshing, isFalse);
  });
  test(
    'an unavailable feed stays unknown instead of inventing zero deadlines',
    () async {
      final api = await learningClient((r) async {
        if (r.url.path == '/graphql' &&
            jsonDecode(r.body)['operationName'] == 'ActivitiesSnapshot') {
          return http.Response('', 503);
        }
        return overviewResponse(r);
      });
      final overview = AmathubaOverviewController(api, now: () => overviewNow);
      addTearDown(overview.dispose);
      await overview.refresh();
      await overview.workSettled;
      expect(overview.work.value, isNull);
      expect(overview.work.error, isNotNull);
      expect(overview.courses.value, hasLength(2));
    },
  );
  test(
    'disconnect clears all overview data and rejects in-flight feed results',
    () async {
      final started = Completer<void>(), pending = Completer<http.Response>();
      final api = await learningClient((r) async {
        if (r.url.path == '/graphql' &&
            jsonDecode(r.body)['operationName'] == 'EnrollmentPage') {
          started.complete();
          return pending.future;
        }
        return overviewResponse(r);
      });
      final overview = AmathubaOverviewController(api, now: () => overviewNow);
      addTearDown(overview.dispose);
      final refresh = overview.refresh();
      await started.future;
      await api.disconnect();
      overview.clear();
      pending.complete(
        learningResponse({
          'data': {
            'enrollmentPage': {
              'enrollments': [overviewCourse('current', 2026)],
              'next': null,
            },
          },
        }),
      );
      await refresh;
      expect(overview.courses.value, isNull);
      expect(overview.work.value, isNull);
      expect(overview.updates.value, isNull);
      expect(overview.focusedCourseId, isNull);
    },
  );
  testWidgets('a requested activity opens once, when its work has loaded', (
    tester,
  ) async {
    addTearDown(() => requestedActivity.value = null);
    final started = Completer<void>(), work = Completer<void>();
    final api = (await tester.runAsync(
      () => learningClient((request) async {
        if (request.url.path == '/graphql' &&
            jsonDecode(request.body)['operationName'] == 'ActivitiesSnapshot') {
          if (!started.isCompleted) started.complete();
          await work.future;
        }
        return overviewResponse(request);
      }),
    ))!;
    Future<void> show({bool preload = false}) => tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: AmathubaPage(client: api, embedded: true, preload: preload),
      ),
    );
    Future<void> load() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    // A link that no work matches: the tab is still in the background, and
    // then still loading. Neither may open or drop it.
    requestedActivity.value = 'https://example.com/not-an-activity';
    await show(preload: true);
    await load();
    await show();
    await load();
    expect(started.isCompleted, isTrue);
    expect(requestedActivity.value, isNotNull);
    expect(find.byType(AmathubaWorkPage), findsNothing);

    // Loaded, and not in it: the list of all work, never the text of the link.
    work.complete();
    await load();
    await tester.pumpAndSettle();
    expect(requestedActivity.value, isNull);
    expect(find.byType(AmathubaWorkPage), findsOneWidget);
    expect(find.textContaining('example.com'), findsNothing);
    await tester.tap(find.byTooltip('Back').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(AmathubaWorkPage), findsNothing);

    // Without a connection it is dropped instead of opening after sign-in.
    await tester.runAsync(api.disconnect);
    requestedActivity.value = 'later';
    await tester.pumpAndSettle();
    expect(requestedActivity.value, isNull);
    expect(find.byType(AmathubaWorkPage), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('every way to a course\'s marks offers what is still needed', (
    tester,
  ) async {
    final study = (await tester.runAsync(studyFixture))!;
    final api = (await tester.runAsync(
      () => learningClient((request) async => overviewResponse(request)),
    ))!;
    Future<void> load() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
    }

    Future<void> choose(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await load();
    }

    Finder dock(String section) => find.descendant(
      of: find.byType(RidgeDock),
      matching: find.text(section),
    );
    Future<void> show(CampusStore? store) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: Scaffold(
            body: AmathubaPage(client: api, embedded: true, store: store),
          ),
        ),
      );
      await load();
    }

    for (final store in [study.store, null]) {
      final matcher = store == null ? findsNothing : findsOneWidget;
      await show(store);
      await choose(find.byType(CourseCover).first);
      await choose(dock('Marks'));
      expect(find.byType(CourseMarks), findsOneWidget);
      expect(find.byType(WhatDoINeedCard), matcher);

      await show(store);
      await choose(find.text('All courses'));
      await choose(find.byType(CourseCover).hitTestable().first);
      await choose(dock('Marks'));
      expect(find.byType(CourseMarks), findsOneWidget);
      expect(find.byType(WhatDoINeedCard), matcher);

      await show(store);
      await tester.scrollUntilVisible(
        find.text('Marks'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await choose(find.text('Marks'));
      expect(find.byType(AmathubaMarksPage), findsOneWidget);
      await choose(
        find
            .descendant(
              of: find.byType(AmathubaMarksPage),
              matching: find.text('Computer Science'),
            )
            .last,
      );
      expect(find.byType(CourseMarks), findsOneWidget);
      expect(find.byType(WhatDoINeedCard), matcher);
    }
    expect(tester.takeException(), isNull);
  });
  testWidgets('loaded work is shared until Amathuba is disconnected', (
    tester,
  ) async {
    final feed = CourseworkFeed.instance;
    addTearDown(feed.clear);
    var fail = false;
    final api = (await tester.runAsync(
      () => learningClient((request) async {
        if (fail && request.url.path == '/graphql') {
          return http.Response('unavailable', 503);
        }
        return overviewResponse(request);
      }),
    ))!;
    Future<void> load() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
    }

    Future<void> choose(String option) async {
      await tester.tap(find.byTooltip('Amathuba options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option));
      await load();
    }

    feed.clear();
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(body: AmathubaPage(client: api, embedded: true)),
      ),
    );
    await load();
    final items = feed.items, synced = feed.synced;
    expect(items, isNotEmpty);
    expect(synced, isNotNull);

    // A failed refresh keeps the older list with its older time.
    fail = true;
    await choose('Refresh now');
    expect(
      find.text('Not updated. Amathuba isn’t answering right now.'),
      findsOneWidget,
    );
    expect(feed.items, items);
    expect(feed.synced, synced);

    expect(CourseNames.instance.nameOf('CSC2001F'), isNotNull);

    await choose('Sign out of Amathuba');
    expect(feed.items, isNull);
    expect(feed.synced, isNull);
    expect(CourseNames.instance.nameOf('CSC2001F'), isNull);
    // The student did this, so nothing "ended".
    expect(find.text('Sign in to Amathuba'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('deadlines from the last time wait with the student', (
    tester,
  ) async {
    // As tall as a phone, so that the courses are in view below the deadlines.
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(412, 892);
    addTearDown(tester.view.reset);
    final feed = CourseworkFeed.instance;
    addTearDown(feed.clear);
    final work = Completer<void>();
    final api = (await tester.runAsync(
      () => learningClient((request) async {
        if (request.url.path == '/graphql' &&
            jsonDecode(request.body)['operationName'] == 'ActivitiesSnapshot') {
          await work.future;
        }
        return overviewResponse(request);
      }),
    ))!;
    RememberedWork last() => RememberedWork([
      AmathubaActivity.fromJson({
        'id': 'remembered',
        'dueDate': DateTime.now()
            .toUtc()
            .add(const Duration(days: 2))
            .toIso8601String(),
        'source': {
          'name': 'Tutorial from yesterday',
          'organization': {'name': 'CSC2001F'},
        },
      }),
    ], DateTime.now().subtract(const Duration(days: 1)));
    Future<void> load() async {
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    feed.clear();
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(body: AmathubaPage(client: api, embedded: true)),
      ),
    );
    await load();
    // Everything else is here, and nothing turns any more.
    expect(find.text('Your courses'), findsOneWidget);
    expect(find.byKey(const ValueKey('ridge-refresh-indicator')), findsNothing);
    expect(find.text('Still looking for your deadlines'), findsOneWidget);
    expect(find.textContaining('Nothing due'), findsNothing);

    // The widgets' file was read a moment later.
    feed.remembered.value = last();
    await load();
    expect(find.text('Tutorial from yesterday'), findsOneWidget);
    expect(
      find.text('Updated yesterday. Still checking for changes.'),
      findsOneWidget,
    );
    expect(feed.items, isNull);
    // It has no page of its own yet, but a course.
    await tester.tap(find.text('Tutorial from yesterday'));
    await load();
    expect(find.byType(AmathubaCoursePage), findsOneWidget);
    await tester.tap(find.byTooltip('Back').hitTestable());
    await load();

    work.complete();
    await load();
    await tester.pumpAndSettle();
    expect(find.text('Tutorial from yesterday'), findsNothing);
    expect(find.textContaining('Still checking'), findsNothing);
    expect(feed.items, hasLength(3));

    // After a sign-out nothing brings them back.
    await tester.tap(find.byTooltip('Amathuba options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out of Amathuba'));
    await load();
    feed.remembered.value = last();
    await load();
    expect(find.text('Tutorial from yesterday'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('a connection that ended reads differently from none', (
    tester,
  ) async {
    addTearDown(CourseworkFeed.instance.clear);
    addTearDown(CourseNames.instance.clear);
    addTearDown(AmathubaAccount.instance.ended);
    final api = (await tester.runAsync(
      () => learningClient(
        (request) async => request.url.path.endsWith('/users/whoami')
            ? learningResponse({'Identifier': '7'})
            : overviewResponse(request),
      ),
    ))!;
    Future<void> load() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
    }

    Future<void> show(Key key) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: AmathubaPage(key: key, client: api, embedded: true),
        ),
      );
      await load();
    }

    await show(const ValueKey('first'));
    expect(CourseworkFeed.instance.items, isNotEmpty);
    // Known now, so this student's own pins and read marks apply.
    expect(AmathubaAccount.instance.id, '7');
    final course = AmathubaCourse.fromJson(overviewCourse('current', 2026));
    await tester.runAsync(() => CoursePins.instance.toggle(course));
    expect(CoursePins.instance.contains(course), isTrue);
    // Amathuba ends the session while the student reads another page.
    await tester.tap(find.text('All work'));
    await load();
    await tester.runAsync(api.disconnect);
    await tester.tap(find.byTooltip('Back').hitTestable());
    await load();
    expect(find.text('Your Amathuba sign-in ended'), findsOneWidget);
    expect(find.text('Sign in again'), findsOneWidget);
    expect(find.text('Sign in to Amathuba'), findsNothing);
    expect(CourseworkFeed.instance.items, isNull);
    // The next one to sign in may be somebody else.
    expect(AmathubaAccount.instance.id, isNull);
    expect(CoursePins.instance.contains(course), isFalse);

    // The next start finds no connection. That is not one that just ended.
    await show(const ValueKey('second'));
    expect(find.text('Sign in to Amathuba'), findsOneWidget);
    expect(find.text('Your Amathuba sign-in ended'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('opening Upcoming work shares the pending overview fetch', (
    tester,
  ) async {
    var requests = 0;
    final client = (await tester.runAsync(
      () => learningClient((r) async {
        requests++;
        return overviewResponse(r);
      }),
    ))!;
    final pending = Completer<List<AmathubaActivity>>();
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: AmathubaWorkPage(
          client: client,
          initialItems: [
            AmathubaActivity.fromJson({
              'id': 'snapshot',
              'source': {'name': 'Snapshot deadline'},
            }),
          ],
          pendingItems: pending.future,
        ),
      ),
    );
    await tester.pump();
    expect(requests, 0);
    expect(find.text('Snapshot deadline'), findsOneWidget);
    expect(find.text('Loading the full list'), findsOneWidget);
    pending.complete([
      AmathubaActivity.fromJson({
        'id': 'shared',
        'source': {'name': 'Shared deadline'},
      }),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Shared deadline'), findsOneWidget);
    expect(find.text('Loading the full list'), findsNothing);
    expect(requests, 0);
    await tester.tap(find.byTooltip('Refresh work'));
    await tester.pumpAndSettle();
    expect(requests, 6);
  });
  testWidgets('lists distinct published marks from both alert types', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final overview = (await tester.runAsync(() async {
      final api = await learningClient((request) async {
        if (request.url.path == '/graphql') {
          final body = jsonDecode(request.body) as Map;
          final variables = body['variables'] as Map;
          if (body['operationName'] == 'UpdateAlertsPage') {
            Map<String, dynamic> alert(
              int day,
              String gradeId, {
              bool edited = false,
            }) => {
              '__typename': edited ? 'GradeUpdatedAlert' : 'GradeReleasedAlert',
              'id': 'alert-$day',
              'gradeId': gradeId,
              'date': '2026-11-${day.toString().padLeft(2, '0')}T10:00:00Z',
              'organization': {
                'id': 'current',
                'name': 'CSC2042S 2026 | AI: Machine Learning',
              },
            };
            final firstPage = variables['id'] == null;
            return learningResponse({
              'data': {
                'updateAlertsPage': {
                  'alerts': firstPage
                      ? [alert(15, 'newest', edited: true)]
                      : [
                          alert(14, 'newest'),
                          alert(13, 'middle', edited: true),
                          alert(12, 'oldest'),
                          alert(10, 'fourth'),
                        ],
                  'next': firstPage ? 'older' : null,
                },
              },
            });
          }
          if (body['query'].toString().contains('query UserGrade')) {
            final id = variables['gradeId'];
            return learningResponse({
              'data': {
                'userGrade': {'id': id, 'name': 'Mark $id', 'value': '89%'},
              },
            });
          }
        }
        return overviewResponse(request);
      });
      final overview = AmathubaOverviewController(api, now: () => overviewNow);
      await overview.refresh();
      await waitForDetails(overview);
      return overview;
    }))!;
    addTearDown(overview.dispose);
    expect(overview.releasedMarks.map((mark) => mark.update.gradeId), [
      'newest',
      'middle',
      'oldest',
    ]);
    expect(overview.releasedMarks.first.update.id, 'alert-15');
    expect(
      overview.releasedMarks.every((mark) => mark.grade.value != null),
      isTrue,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(1.5)),
          child: child!,
        ),
        home: AmathubaMarksPage(overview: overview),
      ),
    );
    await tester.pumpAndSettle();
    // The newest one leads, with its course and exact value.
    final latest = find.byType(RidgeCover);
    expect(
      find.descendant(of: latest, matching: find.text('Mark newest')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        RegExp('Latest mark, Mark newest, 89%, AI: Machine Learning'),
      ),
      findsOneWidget,
    );
    expect(tester.getSize(latest).width, 320 - 2 * RidgeSpace.gutter);
    expect(find.text('Mark middle'), findsOneWidget);
    expect(find.text('Mark fourth'), findsNothing);
    final oldest = find.text('Mark oldest');
    await tester.ensureVisible(oldest);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Mark middle')).dy,
      lessThan(tester.getTopLeft(oldest).dy),
    );
    await tester.tap(oldest);
    await tester.pump();
    await tester.pump(RidgeMotion.emphasized);
    expect(
      tester
          .widget<AmathubaGradeLoadPage>(find.byType(AmathubaGradeLoadPage))
          .id,
      'oldest',
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final variant in [
    (const Size(390, 844), Brightness.dark, 1.0),
    (const Size(320, 568), Brightness.light, 1.5),
    (const Size(1280, 900), Brightness.light, 1.0),
  ]) {
    testWidgets(
      'overview offers all learning sections at ${variant.$1} with text scale ${variant.$3}',
      (tester) async {
        tester.view.physicalSize = variant.$1;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final overview = (await tester.runAsync(() async {
          final api = await learningClient(
            (r) async => overviewResponse(r, discussions: 3),
          );
          final overview = AmathubaOverviewController(
            api,
            now: () => overviewNow,
          );
          await overview.refresh();
          await waitForDetails(overview);
          return overview;
        }))!;
        addTearDown(overview.dispose);
        final opened = <Widget>[];
        final filters = <AmathubaWorkFilter>[];
        await tester.pumpWidget(
          MaterialApp(
            theme: ridgeTheme(variant.$2),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(variant.$3)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: AmathubaOverview(
                    controller: overview,
                    open: (page, {from}) => opened.add(page),
                    openWork: filters.add,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Your courses'), findsOneWidget);
        expect(find.text('Exam venue changed'), findsOneWidget);
        // The mark is in the news, so its door doesn't say it again.
        expect(find.textContaining('90%'), findsOneWidget);
        expect(
          find.textContaining(RegExp(r'^All\smarks\sand\sfeedback$')),
          findsOneWidget,
        );
        expect(
          find.textContaining(RegExp(r'^3\snew\sin\sCSC2001F$')),
          findsOneWidget,
        );
        expect(find.textContaining('Tutorial 8'), findsOneWidget);
        expect(find.text('Practical report'), findsOneWidget);
        expect(tester.takeException(), isNull);

        Future<void> tap(String label) async {
          await tester.ensureVisible(find.text(label));
          await tester.pumpAndSettle();
          await tester.tap(find.text(label));
          await tester.pumpAndSettle();
        }

        await tap('All work');
        expect(filters, [AmathubaWorkFilter.toDo]);
        for (final (label, tab) in [
          ('Discussions', 1),
          ('Groups', 2),
          ('All courses', 0),
        ]) {
          await tap(label);
          final page = opened.last as AmathubaCoursesPage;
          expect(page.initialTab, tab);
          expect(page.initialCourses, overview.courses.value);
        }
        await tap('Marks');
        expect((opened.last as AmathubaMarksPage).overview, overview);
        await tap('All updates');
        expect(opened.last, isA<AmathubaUpdatesPage>());
        await tap('Exam venue changed');
        expect((opened.last as AmathubaAnnouncementPage).id, 'announcement');
        expect(tester.takeException(), isNull);
      },
    );
  }
}
