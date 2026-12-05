import 'dart:async';
import 'dart:convert';

import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/data/amathuba/amathuba_overview.dart';
import 'package:ridge/features/amathuba/amathuba_learning_page.dart';
import 'package:ridge/features/amathuba/amathuba_overview.dart';
import 'package:ridge/features/amathuba/amathuba_page.dart';
import 'package:ridge/features/amathuba/amathuba_work_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_refresh.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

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
          overview.forums.value != null &&
          overview.groups.value != null &&
          !overview.forums.loading &&
          !overview.groups.loading,
    );

Map<String, dynamic> overviewCourse(
  String id,
  int year, {
  bool pinned = false,
}) => {
  'pinned': pinned,
  'notifications': {'assignmentsCount': 2, 'discussionsCount': 3},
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

http.Response overviewResponse(http.Request request) {
  if (request.url.path == '/graphql') {
    final body = jsonDecode(request.body) as Map;
    final data = switch (body['operationName']) {
      'EnrollmentPage' => {
        'enrollmentPage': {
          'enrollments': [
            overviewCourse('old', 2025, pinned: true),
            overviewCourse('current', 2026),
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

  test('course focus restores the selected course and filters', () async {
    final api = await learningClient((r) async => overviewResponse(r));
    final overview = AmathubaOverviewController(api, now: () => overviewNow);
    addTearDown(overview.dispose);
    await overview.refresh();
    await waitForDetails(overview);
    await overview.setCourseFocusFilters(year: 2025, pinnedOnly: true);
    await overview.selectCourse('old');

    final reopened = AmathubaOverviewController(api, now: () => overviewNow);
    addTearDown(reopened.dispose);
    await reopened.refresh();
    await waitForDetails(reopened);

    expect(reopened.focusedCourseId, 'old');
    expect(reopened.courseFocusFilters, (year: 2025, pinnedOnly: true));
    expect(reopened.forums.value!.single.name, 'Other course forum');
  });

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
    expect(find.text('Your learning.'), findsOneWidget);
    expect(find.byKey(const ValueKey('ridge-refresh-indicator')), findsNothing);
    expect(requests.where(core.contains), unorderedEquals(core));
    expect(requests, containsAll(['UserGrade', 'versions']));
  });

  testWidgets(
    'the overview shows real progress for the toolbar and pull refresh',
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
      await tester.tap(find.byTooltip('Refresh learning overview'));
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
      await tester.drag(find.byType(ListView).first, const Offset(0, 300));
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
    expect(overview.currentCourses.single.discussionUpdates, 3);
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
        expect(overview.work.value, isNotEmpty);
        expect(overview.updates.value, isNotEmpty);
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
        expect(
          groupRequests,
          unorderedEquals([
            '/d2l/api/lp/1.64/123/groups/',
            '/d2l/api/lp/1.64/123/groups/selfEnrollmentAvailable',
          ]),
        );
      } finally {
        activities.complete();
        await refresh;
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
    expect(overview.updates.error, isNotNull);
    expect(overview.updates.value, hasLength(2));
    expect(overview.courses.error, isNull);
    expect(overview.work.error, isNull);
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
      expect(overview.work.value, isNull);
      expect(overview.work.error, isNotNull);
      expect(overview.courses.value, hasLength(2));
    },
  );
  test('switching focus cannot display a previous course response that arrives late', () async {
    final started = Completer<void>(), pending = Completer<http.Response>();
    final api = await learningClient((r) async {
      if (r.url.path.endsWith('/123/discussions/forums/')) {
        started.complete();
        return pending.future;
      }
      return overviewResponse(r);
    });
    final overview = AmathubaOverviewController(api, now: () => overviewNow);
    addTearDown(overview.dispose);
    final refresh = overview.refresh();
    await started.future;
    await overview.selectCourse('old');
    pending.complete(
      learningResponse([
        {'ForumId': 1, 'Name': 'Stale forum'},
      ]),
    );
    await refresh;
    expect(overview.focusedCourseId, 'old');
    expect(overview.forums.value!.single.name, 'Other course forum');
  });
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
    expect(
      find.textContaining('Showing the learning snapshot'),
      findsOneWidget,
    );
    pending.complete([
      AmathubaActivity.fromJson({
        'id': 'shared',
        'source': {'name': 'Shared deadline'},
      }),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Shared deadline'), findsOneWidget);
    expect(find.textContaining('Showing the learning snapshot'), findsNothing);
    expect(requests, 0);
    await tester.tap(find.byTooltip('Refresh work'));
    await tester.pumpAndSettle();
    expect(requests, 6);
  });
  testWidgets('swipes between distinct published marks from both alert types', (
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
    final opened = <Widget>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(1.5)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: AmathubaOverview(
              controller: overview,
              open: opened.add,
              openWork: (_) {},
            ),
          ),
        ),
      ),
    );
    final deck = find.byType(PageView);
    await tester.ensureVisible(deck);
    await tester.pumpAndSettle();
    final pages = tester.widget<PageView>(deck).controller!;
    expect(pages.page, 0);
    final title = find.descendant(of: deck, matching: find.text('Mark newest'));
    final card = find.ancestor(of: title, matching: find.byType(RidgeCard));
    expect(tester.getSize(card).width, tester.getSize(deck).width);
    expect(tester.getSize(deck).width, 320);
    expect(
      find.descendant(of: card, matching: find.text('AI: Machine Learning')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('CSC2042S · 2026')),
      findsOneWidget,
    );
    await tester.fling(deck, const Offset(-225, 0), 1100);
    await tester.pumpAndSettle();
    expect(pages.page, 1);
    final older = find.byTooltip('Older mark');
    await tester.ensureVisible(older);
    await tester.tap(older);
    await tester.pumpAndSettle();
    expect(pages.page, 2);
    await tester.ensureVisible(deck);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: deck, matching: find.text('Mark oldest')),
    );
    expect((opened.single as AmathubaGradeLoadPage).id, 'oldest');
    await tester.fling(deck, const Offset(225, 0), 1100);
    await tester.pumpAndSettle();
    expect(pages.page, 1);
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
          final api = await learningClient((r) async => overviewResponse(r));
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
                    open: opened.add,
                    openWork: filters.add,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Your learning.'), findsOneWidget);
        expect(find.text('Exam venue changed'), findsOneWidget);
        expect(find.text('18 / 20'), findsOneWidget);
        expect(find.text('Practical questions'), findsOneWidget);
        expect(find.text('Tutorial 8'), findsOneWidget);
        expect(find.text('Practical report'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Due soon'));
        await tester.tap(find.text('Due soon'));
        await tester.pumpAndSettle();
        expect(filters, [AmathubaWorkFilter.dueSoon]);
        await tester.ensureVisible(find.text('All marks'));
        await tester.tap(find.text('All marks'));
        final coursesPage = opened.last as AmathubaCoursesPage;
        expect(coursesPage.initialTab, 3);
        expect(coursesPage.initialCourses, overview.courses.value);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
