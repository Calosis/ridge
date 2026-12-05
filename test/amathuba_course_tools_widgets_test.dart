import 'dart:convert';

import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/course_tools_api.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/features/amathuba/amathuba_course_tools_page.dart';
import 'package:ridge/features/amathuba/amathuba_learning_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_navigation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support/amathuba_fixtures.dart';

Future<AmathubaClient> widgetClient(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) handler,
) async => (await tester.runAsync(() => learningClient(handler)))!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 25));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
    }
    await tester.pumpAndSettle();
  }

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    bool largeText = false,
    double topInset = 0,
  }) async {
    tester.view.physicalSize = largeText
        ? const Size(320, 568)
        : const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(largeText ? 1.5 : 1),
            padding: EdgeInsets.only(top: topInset),
          ),
          child: child!,
        ),
        home: Scaffold(body: child),
      ),
    );
    await settle(tester);
  }

  final assignment = AmathubaAssignment.fromJson({
    'Id': 5,
    'Name': 'Project report',
    'DueDate': '2026-11-15T12:00:00Z',
    'Availability': {
      'StartDate': '2026-11-01T08:00:00Z',
      'EndDate': '2026-11-20T15:00:00Z',
    },
  });
  final forum = AmathubaDiscussion.fromJson({
    'ForumId': 2,
    'Name': 'Questions',
  }, isTopic: false);
  AmathubaDiscussion topic({bool locked = false}) =>
      AmathubaDiscussion.fromJson({
        'TopicId': 3,
        'Name': 'Week one',
        'IsLocked': locked,
      }, isTopic: true);

  testWidgets(
    'assignment details show actual receipt, dates, downloadable file and feedback',
    (tester) async {
      final api = await widgetClient(
        tester,
        (_) async => learningResponse([
          {
            'Entity': {'EntityId': 42, 'EntityType': 'User'},
            'Status': 3,
            'Feedback': {
              'Score': 0,
              'Feedback': {'Text': 'Please revise'},
            },
            'Submissions': [
              {
                'Id': 8,
                'SubmissionDate': '2026-11-14T09:00:00Z',
                'Files': [
                  {'FileId': 9, 'FileName': 'report.pdf', 'Size': 64},
                ],
              },
            ],
          },
        ]),
      );
      await show(
        tester,
        AmathubaAssignmentPage(
          orgUnitId: '123',
          assignment: assignment,
          client: api,
        ),
      );
      expect(find.text('Submitted'), findsOneWidget);
      expect(find.text('Due date'), findsOneWidget);
      expect(find.text('Sun, 15 Nov 2026'), findsOneWidget);
      expect(find.text('2:00 PM SAST'), findsOneWidget);
      expect(find.text('Starts'), findsOneWidget);
      expect(find.text('Closes'), findsOneWidget);
      expect(find.text('report.pdf'), findsOneWidget);
      expect(find.text('Mark: 0'), findsOneWidget);
      expect(
        find.textContaining('Please revise', findRichText: true),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('course updates group by SAST and open the full announcement', (
    tester,
  ) async {
    const courseId = '123';
    const course = 'CSC2002S 2026 | Computer Science 2002';
    const venueMap =
        'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAEklEQVR4nGOwrDhrWXGWAUIBACeGBfnPeo9hAAAAAElFTkSuQmCC';
    final api = await widgetClient(tester, (request) async {
      final body = jsonDecode(request.body) as Map;
      final variables = body['variables'] as Map;
      final data = switch (body['operationName']) {
        'UpdateAlertsPage' => {
          'updateAlertsPage': variables['id'] == 'older'
              ? {
                  'next': null,
                  'alerts': [
                    {
                      'id': 'older',
                      'message': 'Tutorial material published',
                      'date': '2026-11-05T08:00:00Z',
                      'organization': {'id': courseId, 'name': course},
                    },
                  ],
                }
              : {
                  'next': 'older',
                  'alerts': [
                    {
                      'id': 'notice',
                      'message': 'Exam prep session',
                      'date': '2026-11-06T22:30:00Z',
                      'announcementId': 'announcement',
                      'organization': {'id': courseId, 'name': course},
                    },
                    {
                      'id': 'activity',
                      'message': 'Practice questions uploaded',
                      'date': '2026-11-07T02:00:00Z',
                      'organization': {'id': courseId, 'name': course},
                    },
                    {
                      'id': 'unrelated',
                      'message': 'An update for a different course',
                      'organization': {'id': '456', 'name': 'Another course'},
                    },
                  ],
                },
        },
        'Announcement' => {
          'announcement': {
            'title': 'Exam prep session',
            'bodyHtml':
                '<p>Meet in <strong>Lecture Theatre 1</strong> at 10:00.</p>'
                '<img src="data:image/png;base64,$venueMap" alt="Venue map">'
                '<img src="data:image/png;base64,AAAA" alt="Missing diagram">',
          },
        },
        _ => throw StateError('Unexpected operation ${body['operationName']}'),
      };
      return learningResponse({'data': data});
    });
    await show(
      tester,
      AmathubaUpdatesPage(client: api, courseId: courseId),
      largeText: true,
    );

    expect(find.text('Computer Science 2002'), findsOneWidget);
    expect(find.text('Sat, Nov 7, 2026'), findsOneWidget);
    expect(find.text('Exam prep session'), findsOneWidget);
    expect(find.text('Practice questions uploaded'), findsOneWidget);
    expect(find.text('An update for a different course'), findsNothing);
    await tester.ensureVisible(find.text('Exam prep session'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exam prep session'));
    await settle(tester);
    expect(find.text('Computer Science 2002'), findsOneWidget);
    expect(find.text('Sat, Nov 7, 2026 · 12:30 AM SAST'), findsOneWidget);
    final paragraph = tester.widget<RichText>(
      find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText() == 'Meet in Lecture Theatre 1 at 10:00.',
      ),
    );
    var boldVenue = false;
    paragraph.text.visitChildren((span) {
      if (span is TextSpan && span.text == 'Lecture Theatre 1') {
        boldVenue = span.style?.fontWeight == FontWeight.bold;
      }
      return true;
    });
    expect(boldVenue, isTrue);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is RawImage &&
            widget.image?.width == 2 &&
            widget.image?.height == 2,
      ),
      findsOneWidget,
    );
    expect(find.text('Image unavailable · Missing diagram'), findsOneWidget);

    await tester.pageBack();
    await settle(tester);
    await tester.ensureVisible(find.text('Load older updates'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Load older updates'));
    await settle(tester);
    await tester.scrollUntilVisible(
      find.text('Tutorial material published'),
      100,
    );
    expect(find.text('Tutorial material published'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('assignment receipt failure stays unknown and has a retry', (
    tester,
  ) async {
    var reads = 0;
    final api = await widgetClient(
      tester,
      (_) async => ++reads == 1
          ? learningResponse({}, status: 403)
          : learningResponse([]),
    );
    await show(
      tester,
      AmathubaAssignmentPage(
        orgUnitId: '123',
        assignment: AmathubaAssignment.fromJson({
          'Id': 5,
          'Name': 'Project report',
          'DueDate': '2026-11-15T12:00:00Z',
          'Availability': {'EndDate': '2026-11-15T14:00:00+02:00'},
        }),
        client: api,
      ),
    );
    expect(find.text('Due date and closing time'), findsOneWidget);
    expect(find.text('Closes'), findsNothing);
    expect(find.text('2:00 PM SAST'), findsOneWidget);
    expect(find.text('No submission recorded'), findsNothing);
    expect(find.text('Retry submission status'), findsOneWidget);
    expect(find.text('Open Assignments in Amathuba'), findsOneWidget);
    await tester.ensureVisible(find.text('Retry submission status'));
    await tester.tap(find.text('Retry submission status'));
    await settle(tester);
    expect(reads, 2);
    expect(find.text('No submission recorded'), findsOneWidget);
    expect(find.text('Retry submission status'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'marks average only comparable scores and stay stable while filtering',
    (tester) async {
      final api = await widgetClient(
        tester,
        (request) async => request.url.path != '/graphql'
            ? learningResponse([])
            : learningResponse({
                'data': {
                  'userGrades': [
                    {
                      'id': '1',
                      'name': 'Quiz',
                      'value': '66.67 %',
                      'feedback': {'text': 'Good work'},
                    },
                    {'id': '2', 'name': 'Project', 'value': '9 / 10'},
                    {'id': '3', 'name': 'Reflection', 'value': 'Complete'},
                    {'id': '4', 'name': 'Raw points', 'value': '12'},
                  ],
                },
              }),
      );
      await show(
        tester,
        AmathubaCoursePage(
          client: api,
          course: AmathubaCourse.fromJson({
            'organization': {
              'id': '123',
              'name': 'Computer Science',
              'code': 'CSC2002S',
              'hasGradesEnabled': true,
              'isActive': true,
            },
          }),
          initialTab: 3,
        ),
      );
      expect(find.text('Unweighted average'), findsOneWidget);
      expect(find.text('78.3%'), findsOneWidget);
      expect(find.text('2 of 4 published marks included'), findsOneWidget);
      await tester.tap(find.text('With feedback'));
      await settle(tester);
      expect(find.text('Quiz'), findsOneWidget);
      expect(find.text('Project'), findsNothing);
      expect(find.text('78.3%'), findsOneWidget);
      final dock = find.byType(RidgeDock);
      expect(
        tester.widget<RidgeDock>(dock).destinations.map((tool) => tool.label),
        orderedEquals(['Assignments', 'Discussions', 'Groups', 'Marks']),
      );
      await tester.tap(
        find.descendant(of: dock, matching: find.text('Assignments')),
      );
      await tester.pump();
      expect(tester.widget<RidgeDock>(dock).index, 0);
      await settle(tester);
      expect(find.text('No assignments'), findsOneWidget);
      final pager = find.byType(TabBarView);
      final swipe = await tester.startGesture(
        tester.getCenter(pager) + const Offset(120, 0),
      );
      await swipe.moveBy(const Offset(-30, 0));
      await swipe.moveBy(const Offset(-230, 0));
      await tester.pump();
      expect(tester.widget<RidgeDock>(dock).index, 1);
      await swipe.up();
      await settle(tester);
      expect(tester.widget<RidgeDock>(dock).index, 1);
      await tester.tap(find.descendant(of: dock, matching: find.text('Marks')));
      await settle(tester);
      expect(find.text('78.3%'), findsOneWidget);
      expect(find.text('Project'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'scrolling hides the full course header and preserves the system inset',
    (tester) async {
      final api = await widgetClient(
        tester,
        (_) async => learningResponse({
          'data': {
            'userGrades': [
              for (var i = 0; i < 18; i++)
                {'id': '$i', 'name': 'Assessment $i', 'value': '80%'},
            ],
          },
        }),
      );
      await show(
        tester,
        AmathubaCoursePage(
          client: api,
          course: AmathubaCourse.fromJson({
            'organization': {
              'id': '123',
              'name': 'Computer Science',
              'code': 'CSC2002S',
              'hasGradesEnabled': true,
              'isActive': true,
            },
          }),
          initialTab: 3,
        ),
        topInset: 24,
      );
      final title = find.text('Computer Science');
      final toolbarTitle = find.descendant(
        of: find.byType(AppBar),
        matching: title,
      );
      expect(title, findsOneWidget);
      expect(tester.widget<Text>(toolbarTitle).style?.fontFamily, 'Fraunces');
      final pager = find.byType(TabBarView);
      final list = find.byType(ListView);
      final expanded = tester.getRect(pager);
      await tester.drag(list, const Offset(0, -160));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(tester.getRect(pager).top, lessThan(expanded.top));
      await tester.pumpAndSettle();
      final collapsed = tester.getRect(pager);
      expect(collapsed.top, 24);
      expect(collapsed.bottom, expanded.bottom);
      expect(toolbarTitle.hitTestable(), findsNothing);
      expect(find.byTooltip('Course updates').hitTestable(), findsNothing);

      await tester.drag(list, const Offset(0, 60));
      await tester.pumpAndSettle();
      expect(tester.getRect(pager), expanded);
      expect(find.byTooltip('Course updates').hitTestable(), findsOneWidget);

      await tester.drag(list, const Offset(0, -160));
      await tester.pumpAndSettle();
      expect(tester.getRect(pager).top, 24);

      final scrollable = tester.state<ScrollableState>(
        find.descendant(of: list, matching: find.byType(Scrollable)),
      );
      scrollable.position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(tester.getRect(pager), expanded);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'reply keeps draft on rejected post and sends the selected parent once on success',
    (tester) async {
      var sends = 0;
      Map? posted;
      final api = await widgetClient(tester, (r) async {
        if (r.method == 'POST') {
          sends++;
          posted = jsonDecode(r.body) as Map;
          return sends == 1
              ? learningResponse({}, status: 403)
              : learningResponse(postFixture(9, parent: 7, approval: true));
        }
        return learningResponse([postFixture(7)]);
      });
      await show(
        tester,
        AmathubaDiscussionPostsPage(
          orgUnitId: '123',
          forum: forum,
          topic: topic(),
          client: api,
        ),
      );
      await tester.tap(find.text('Reply'));
      await settle(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Message'),
        'My reply',
      );
      await tester.tap(find.text('Post'));
      await settle(tester);
      expect(find.text('My reply'), findsOneWidget);
      expect(find.textContaining('hasn’t permitted'), findsOneWidget);
      await tester.tap(find.text('Post'));
      await settle(tester);
      expect(sends, 2);
      expect(posted?['ParentPostId'], 7);
      expect(find.text('Post sent for approval.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('locked discussion has no reply or start controls', (
    tester,
  ) async {
    final api = await widgetClient(
      tester,
      (_) async => learningResponse([postFixture(7)]),
    );
    await show(
      tester,
      AmathubaDiscussionPostsPage(
        orgUnitId: '123',
        forum: forum,
        topic: topic(locked: true),
        client: api,
      ),
    );
    expect(find.text('Reply'), findsNothing);
    expect(find.text('Start a discussion'), findsNothing);
    expect(
      find.text('Posting is closed or locked for this discussion.'),
      findsOneWidget,
    );
  });
  testWidgets(
    'groups update after joining and cancelled leave does not send a request',
    (tester) async {
      var joined = false, writes = 0;
      final api = await widgetClient(tester, (r) async {
        if (r.method != 'GET') {
          writes++;
          joined = true;
          return http.Response('', 200);
        }
        if (r.url.path.endsWith('/groups/')) {
          return learningResponse({
            'Objects': joined ? [groupFixture(9)] : [],
            'Next': null,
          });
        }
        if (r.url.path.endsWith('selfEnrollmentAvailable')) {
          return learningResponse({
            'Objects': joined ? [] : [groupFixture(9)],
            'Next': null,
          });
        }
        if (r.url.path.endsWith('whoami')) {
          return learningResponse({'Identifier': 42});
        }
        return learningResponse([categoryFixture()]);
      });
      await show(tester, AmathubaGroupsPane(orgUnitId: '123', client: api));
      await tester.tap(find.text('Join group'));
      await settle(tester);
      expect(writes, 1);
      expect(find.text('You joined Tutorial 9.'), findsOneWidget);
      expect(find.text('Leave group'), findsOneWidget);
      await tester.tap(find.text('Leave group'));
      await settle(tester);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(writes, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('assigned group has no leave control', (tester) async {
    final api = await widgetClient(tester, (r) async {
      if (r.url.path.endsWith('/groups/')) {
        return learningResponse({
          'Objects': [groupFixture(8)],
          'Next': null,
        });
      }
      if (r.url.path.endsWith('selfEnrollmentAvailable')) {
        return learningResponse({'Objects': [], 'Next': null});
      }
      return learningResponse([categoryFixture(style: 0)]);
    });
    await show(tester, AmathubaGroupsPane(orgUnitId: '123', client: api));
    expect(find.text('Leave group'), findsNothing);
    expect(find.textContaining('Leaving is unavailable'), findsOneWidget);
  });
  testWidgets('assignment list supports a small phone with large text', (
    tester,
  ) async {
    final api = await widgetClient(tester, (r) async {
      if (r.url.path.endsWith('/dropbox/folders/')) {
        return learningResponse([
          {
            'Id': 5,
            'Name': 'A long assignment title that wraps over multiple lines',
            'DueDate': '2026-11-15T12:00:00Z',
          },
        ]);
      }
      return learningResponse([]);
    });
    await show(
      tester,
      AmathubaAssignmentsPane(orgUnitId: '123', client: api),
      largeText: true,
    );
    expect(find.textContaining('No submission recorded'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('assignment receipt filter keeps unavailable statuses separate', (
    tester,
  ) async {
    final api = await widgetClient(tester, (request) async {
      final path = request.url.path;
      if (path.endsWith('/dropbox/folders/')) {
        return learningResponse([
          {'Id': 1, 'Name': 'Confirmed submission'},
          {'Id': 2, 'Name': 'Unverified status'},
          {'Id': 3, 'Name': 'No receipt found'},
        ]);
      }
      if (path.endsWith('/2/submissions/mysubmissions/')) {
        return learningResponse({}, status: 403);
      }
      return learningResponse([
        if (path.endsWith('/1/submissions/mysubmissions/'))
          {
            'Entity': {'EntityId': 42, 'EntityType': 'User'},
            'Status': 1,
            'Submissions': [],
          },
      ]);
    });
    await show(tester, AmathubaAssignmentsPane(orgUnitId: '123', client: api));
    expect(find.text('Submission status unavailable'), findsOneWidget);

    await tester.tap(find.text('All statuses'));
    await settle(tester);
    await tester.tap(find.text('No receipt'));
    await settle(tester);
    expect(find.text('No receipt found'), findsOneWidget);
    expect(find.text('Confirmed submission'), findsNothing);
    expect(find.text('Unverified status'), findsNothing);
    expect(
      find.textContaining('One assignment has an unavailable status'),
      findsOneWidget,
    );
  });
}
