import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';

import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/course_tools_api.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/features/amathuba/amathuba_groups_pane.dart';
import 'package:ridge/features/amathuba/assignments/amathuba_assignment_page.dart';
import 'package:ridge/features/amathuba/assignments/amathuba_assignments_pane.dart';
import 'package:ridge/features/amathuba/discussions/amathuba_discussion_posts_page.dart';
import 'package:ridge/features/amathuba/amathuba_updates_page.dart';
import 'package:ridge/features/amathuba/courses/amathuba_course_page.dart';
import 'package:ridge/features/amathuba/learning_blank.dart';
import 'package:ridge/features/amathuba/marks/mark_row.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/subjects/course_scene.dart';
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
    DateTime? now,
  }) async {
    CampusClock? clock;
    if (now != null) {
      // Paused, so that it stays at the time the test is about.
      clock = CampusClock()
        ..didChangeAppLifecycleState(AppLifecycleState.paused)
        ..value = now;
      addTearDown(clock.dispose);
    }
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
        home: clock == null
            ? Scaffold(body: child)
            : ClockScope(
                clock: clock,
                child: Scaffold(body: child),
              ),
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
          orgUnitId: orgUnit(123),
          assignment: assignment,
          client: api,
        ),
        // Campus time, the day before it is due.
        now: DateTime.utc(2026, 11, 14, 12),
      );
      expect(find.text('Marked'), findsOneWidget);
      expect(find.text('Handed in today, 11:00'), findsOneWidget);
      expect(find.text('Amathuba has 1 file'), findsOneWidget);
      expect(find.text('Opened'), findsOneWidget);
      expect(find.text('1 Nov, 10:00'), findsOneWidget);
      expect(find.text('Due'), findsOneWidget);
      expect(find.text('15 Nov, 14:00'), findsOneWidget);
      expect(find.text('Closes'), findsOneWidget);
      expect(find.text('20 Nov, 17:00'), findsOneWidget);
      expect(find.text('report.pdf'), findsOneWidget);
      // A mark of nothing is still a mark.
      expect(find.bySemanticsLabel(RegExp('^Mark: 0')), findsOneWidget);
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
    final courseId = graphId(123);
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
                      'organization': {
                        'id': graphId(456),
                        'name': 'Another course',
                      },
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
    // Both are on 7 November in Cape Town, although one is not in UTC.
    expect(find.textContaining('Saturday 7 November'), findsOneWidget);
    expect(find.text('Exam prep session'), findsOneWidget);
    expect(find.text('Practice questions uploaded'), findsOneWidget);
    expect(find.text('An update for a different course'), findsNothing);
    await tester.ensureVisible(find.text('Exam prep session'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exam prep session'));
    await settle(tester);
    expect(find.text('Computer Science 2002'), findsOneWidget);
    // Campus time. Large text shortens the day so that the time is not cut off.
    expect(find.text('Sat 7 Nov, 00:30'), findsOneWidget);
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
    expect(
      find.textContaining('The picture “Missing diagram” didn’t load.'),
      findsOneWidget,
    );

    await tester.pageBack();
    await settle(tester);
    await tester.ensureVisible(find.text('Load older updates'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Load older updates'));
    await settle(tester);
    await tester.scrollUntilVisible(
      find.text('Tutorial material published'),
      100,
      scrollable: find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      ),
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
          ? learningResponse({}, status: 500)
          : learningResponse([]),
    );
    await show(
      tester,
      AmathubaAssignmentPage(
        orgUnitId: orgUnit(123),
        assignment: AmathubaAssignment.fromJson({
          'Id': 5,
          'Name': 'Project report',
          'DueDate': '2026-11-15T12:00:00Z',
          'Availability': {'EndDate': '2026-11-15T14:00:00+02:00'},
        }),
        client: api,
      ),
      now: DateTime.utc(2026, 11, 10, 9),
    );
    expect(find.text('Due, and closes'), findsOneWidget);
    expect(find.text('Closes'), findsNothing);
    expect(find.text('Due Sunday,\n14:00'), findsOneWidget);
    expect(find.text('No submission on Amathuba'), findsNothing);
    expect(find.text('Ridge couldn’t check your submission'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    // Nothing is known, so nothing is claimed about handing in.
    expect(find.text('Open Amathuba to hand in'), findsNothing);
    expect(find.text('Open Assignments in Amathuba'), findsOneWidget);
    await tester.ensureVisible(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    await settle(tester);
    expect(reads, 2);
    expect(find.text('No submission on Amathuba'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    expect(find.text('Open Amathuba to hand in'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('what Amathuba keeps from Ridge is asked for once', (
    tester,
  ) async {
    var reads = 0;
    final api = await widgetClient(tester, (r) async {
      if (r.url.path.endsWith('/dropbox/folders/')) {
        return learningResponse([
          for (final (i, due) in const [
            '2026-10-16',
            '2026-11-20',
            '2026-12-01',
          ].indexed)
            {'Id': i, 'Name': 'Work $i', 'DueDate': '${due}T10:00:00Z'},
        ]);
      }
      reads++;
      return learningResponse({}, status: 403);
    });
    final now = DateTime.utc(2026, 11, 10, 9);
    Future<void> list() => show(
      tester,
      AmathubaAssignmentsPane(orgUnitId: orgUnit(123), client: api),
      now: now,
    );
    await list();
    expect(reads, 3);
    // The two that can still be handed in, and nothing about the past one.
    expect(find.text('Only Amathuba shows your submission'), findsNWidgets(2));
    expect(find.text('Try again'), findsNothing);
    expect(find.textContaining('couldn’t check'), findsNothing);
    expect(find.text('Open Assignments in Amathuba'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await list();
    expect(reads, 3);

    await tester.pumpWidget(const SizedBox());
    await show(
      tester,
      AmathubaAssignmentPage(
        orgUnitId: orgUnit(123),
        assignment: AmathubaAssignment.fromJson({
          'Id': 1,
          'Name': 'Work 1',
          'DueDate': '2026-11-20T10:00:00Z',
        }),
        client: api,
      ),
      now: now,
    );
    expect(reads, 3);
    expect(find.text('Only Amathuba shows your submission'), findsOneWidget);
    expect(
      find.textContaining('Ridge isn’t allowed to see it'),
      findsOneWidget,
    );
    expect(find.text('Open Assignments in Amathuba'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    expect(find.text('No submission on Amathuba'), findsNothing);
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
              'id': graphId(123),
              'homeUrl': courseHome(123),
              'name': 'Computer Science',
              'code': 'CSC2002S',
              'hasGradesEnabled': true,
              'isActive': true,
            },
          }),
          initialTab: 3,
        ),
      );
      expect(find.text('78.3%'), findsOneWidget);
      expect(find.text('average of 2 of your 4 marks'), findsOneWidget);
      await tester.ensureVisible(find.text('With feedback'));
      await settle(tester);
      await tester.tap(find.text('With feedback'));
      await settle(tester);
      // In the list. The picture above it names its mountains as well.
      expect(find.widgetWithText(MarkRow, 'Quiz'), findsOneWidget);
      expect(find.widgetWithText(MarkRow, 'Project'), findsNothing);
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
      expect(find.widgetWithText(MarkRow, 'Project'), findsNothing);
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
              'id': graphId(123),
              'homeUrl': courseHome(123),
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
      // The large title at rest, the small one in the bar once it is folded.
      final title = find.text('Computer Science');
      final large = title.first;
      expect(tester.getRect(large).top, greaterThanOrEqualTo(24));
      final list = find.byType(ListView);
      final content = find.text('Assessment 0');
      final updates = find.byTooltip('Course updates').hitTestable();
      final open = tester.getRect(content);
      final button = tester.getRect(updates);
      expect(open.top, greaterThan(tester.getRect(large).bottom));

      // The content takes the space back as it is scrolled.
      await tester.drag(list, const Offset(0, -60));
      await tester.pumpAndSettle();
      expect(tester.getRect(content).top, lessThan(open.top));
      await tester.drag(list, const Offset(0, -300));
      await tester.pumpAndSettle();
      // The bar stays below the status bar with its title and its buttons.
      expect(tester.getRect(updates), button);
      expect(button.top, greaterThanOrEqualTo(24));
      expect(find.byTooltip('Back').hitTestable(), findsOneWidget);
      final folded = tester.getRect(title.last);
      expect(folded.center.dy, closeTo(button.center.dy, 1));

      await tester.drag(list, const Offset(0, 500));
      await tester.pumpAndSettle();
      expect(tester.getRect(content), open);

      // A drag that starts on the header scrolls the section too.
      await tester.dragFrom(tester.getCenter(large), const Offset(0, -60));
      await tester.pumpAndSettle();
      expect(tester.getRect(content).top, lessThan(open.top));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('checked work settles without a jump', (tester) async {
    final checks = Completer<void>();
    final api = await widgetClient(tester, (request) async {
      if (!request.url.path.contains('/submissions/')) {
        return learningResponse([
          for (var i = 0; i < 4; i++)
            {
              'Id': i,
              'Name': 'Practical $i',
              'DueDate': '2026-11-0${i + 1}T10:00:00Z',
            },
        ]);
      }
      await checks.future;
      return http.Response('', 403);
    });
    await show(
      tester,
      AmathubaAssignmentsPane(orgUnitId: orgUnit(123), client: api),
      now: DateTime.utc(2026, 11, 20, 10),
    );
    expect(find.text('Checking what you have handed in'), findsOneWidget);
    expect(find.text('Checking submission'), findsNWidgets(4));

    final last = find.text('Practical 0');
    final before = tester.getTopLeft(last).dy;
    checks.complete();
    var at = before, step = 0.0, frames = 0;
    for (var i = 0; i < 120; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
      await tester.pump(const Duration(milliseconds: 8));
      final now = tester.getTopLeft(last).dy;
      step = math.max(step, (now - at).abs());
      if (now != at) frames++;
      at = now;
    }
    expect(find.text('Nothing to hand in'), findsOneWidget);
    expect(find.text('Checking submission'), findsNothing);
    // Four lines have gone above it, a little with every frame.
    expect(before - at, greaterThan(50));
    expect(step, lessThan((before - at) / 5));
    expect(frames, greaterThan(12));
  });
  for (final reduced in [false, true]) {
    testWidgets(
      'the header stays folded in the next section${reduced ? ', with less motion' : ''}',
      (tester) async {
        final api = await widgetClient(
          tester,
          (r) async => r.url.path == '/graphql'
              ? learningResponse({
                  'data': {
                    'userGrades': [
                      for (var i = 0; i < 18; i++)
                        {'id': '$i', 'name': 'Assessment $i', 'value': '80%'},
                    ],
                  },
                })
              : learningResponse([]),
        );
        await show(
          tester,
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
              child: AmathubaCoursePage(
                client: api,
                course: AmathubaCourse.fromJson({
                  'organization': {
                    'id': graphId(123),
                    'homeUrl': courseHome(123),
                    'name': 'CSC2002S 2026 | Computer Science',
                    'hasGradesEnabled': true,
                    'isActive': true,
                  },
                }),
                initialTab: 3,
              ),
            ),
          ),
          topInset: 24,
        );
        final scene = find.byType(CourseScene).first;
        double top() => tester.getTopLeft(scene).dy;
        Future<void> choose(String section) async {
          // The dock is small while one reads, and opens with a touch.
          final item = find.descendant(
            of: find.byType(RidgeDock),
            matching: find.text(section),
          );
          if (item.hitTestable().evaluate().isEmpty) {
            await tester.tap(find.byType(RidgeDock));
            await tester.pumpAndSettle();
          }
          await tester.tap(item.hitTestable());
          await settle(tester);
        }

        final open = top();
        expect(open, 0);

        // While it folds, the picture is only moved.
        final painted = <RenderObject>[];
        debugOnProfilePaint = painted.add;
        try {
          final drag = await tester.startGesture(
            tester.getCenter(find.byType(ListView)) + const Offset(0, 80),
          );
          for (var i = 0; i < 40; i++) {
            await drag.moveBy(const Offset(0, -10));
            await tester.pump(const Duration(milliseconds: 16));
          }
          await drag.up();
          await tester.pumpAndSettle();
        } finally {
          debugOnProfilePaint = null;
        }
        expect(painted, isNotEmpty);
        expect(
          painted.whereType<RenderCustomPaint>().where(
            (o) => o.painter is CourseScenePainter,
          ),
          isEmpty,
        );
        final folded = top();
        expect(folded, lessThan(open - 150));

        // A section that is too short to be scrolled stays below the bar too.
        await choose('Assignments');
        expect(find.text('No assignments').hitTestable(), findsOneWidget);
        expect(top(), folded);
        // Right below it, without a gap where the open header was.
        double gap(Finder first) =>
            tester.getTopLeft(first).dy -
            tester.getBottomLeft(find.byTooltip('Course updates')).dy;
        expect(gap(find.text('No assignments')), inInclusiveRange(0, 60));
        await choose('Discussions');
        expect(top(), folded);
        expect(
          gap(find.byType(LearningBlank).hitTestable()),
          inInclusiveRange(0, 60),
        );
        await choose('Assignments');
        expect(top(), folded);

        // Only its own section opens it again, and the next one goes by that.
        await tester.drag(find.text('No assignments'), const Offset(0, 300));
        await settle(tester);
        expect(top(), open);
        await choose('Discussions');
        expect(top(), open);
        expect(tester.takeException(), isNull);
      },
    );
  }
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
          orgUnitId: orgUnit(123),
          forum: forum,
          topic: topic(),
          client: api,
        ),
      );
      await tester.tap(find.text('Question'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'My reply');
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Post reply'));
      await settle(tester);
      expect(find.text('My reply'), findsOneWidget);
      expect(
        find.text('Not sent. Amathuba doesn’t allow this from Ridge.'),
        findsOneWidget,
      );
      await tester.tap(find.bySemanticsLabel('Post reply'));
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
        orgUnitId: orgUnit(123),
        forum: forum,
        topic: topic(locked: true),
        client: api,
      ),
    );
    void expectReadOnly() {
      expect(find.text('Reply'), findsNothing);
      expect(find.text('Start a discussion'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(
        find.text('Posting is locked here.').hitTestable(),
        findsOneWidget,
      );
    }

    expectReadOnly();
    await tester.tap(find.text('Question'));
    await settle(tester);
    expectReadOnly();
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
      await show(
        tester,
        AmathubaGroupsPane(orgUnitId: orgUnit(123), client: api),
      );
      await tester.tap(find.text('Join'));
      await settle(tester);
      // Joining says what it means before anything is sent.
      expect(find.text('Join Tutorial 9?'), findsOneWidget);
      expect(writes, 0);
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
    await show(
      tester,
      AmathubaGroupsPane(orgUnitId: orgUnit(123), client: api),
    );
    expect(find.text('Leave group'), findsNothing);
    expect(
      find.textContaining('You can’t leave this group yourself.'),
      findsOneWidget,
    );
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
      AmathubaAssignmentsPane(orgUnitId: orgUnit(123), client: api),
      largeText: true,
    );
    expect(find.textContaining('No submission on Amathuba'), findsOneWidget);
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
          {'Id': 4, 'Name': 'Practice hand-in'},
          {'Id': 5, 'Name': 'Second practice'},
        ]);
      }
      if (path.endsWith('/2/submissions/mysubmissions/')) {
        return learningResponse({}, status: 500);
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
    await show(
      tester,
      AmathubaAssignmentsPane(orgUnitId: orgUnit(123), client: api),
    );
    expect(find.text('Ridge couldn’t check your submission'), findsOneWidget);
    expect(
      find.textContaining('Ridge couldn’t check one assignment.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Not handed in'));
    await settle(tester);
    expect(find.text('No receipt found'), findsOneWidget);
    expect(find.text('Confirmed submission'), findsNothing);
    expect(find.text('Unverified status'), findsNothing);
    expect(
      find.textContaining(
        'Ridge couldn’t check one assignment, so it isn’t listed here.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('past work that Amathuba says nothing about stays quiet', (
    tester,
  ) async {
    var withOpen = false;
    Future<http.Response> answer(http.Request request) async {
      if (request.url.path.endsWith('/dropbox/folders/')) {
        return learningResponse([
          for (var i = 1; i < 6; i++)
            {
              'Id': i,
              'Name': 'Assignment $i',
              // 23:30 in Cape Town, so still the 16th there.
              'DueDate': '2026-10-16T21:30:00Z',
            },
          if (withOpen)
            {
              'Id': 6,
              'Name': 'Assignment 6',
              'DueDate': '2026-11-20T21:30:00Z',
            },
        ]);
      }
      return learningResponse({}, status: 500);
    }

    final api = await widgetClient(tester, answer);
    await show(
      tester,
      AmathubaAssignmentsPane(orgUnitId: orgUnit(123), client: api),
      now: DateTime.utc(2026, 11, 10, 9),
    );
    expect(find.text('Assignment 1'), findsOneWidget);
    expect(find.textContaining('couldn’t check'), findsNothing);
    expect(find.text('Try again'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Friday 16 October')), findsWidgets);
    expect(find.bySemanticsLabel(RegExp('October 16, 2026')), findsNothing);
    final day = tester.getSemantics(
      find.bySemanticsLabel(RegExp('Friday 16 October')).first,
    );
    expect(day.flagsCollection.isHeader, isFalse);

    // A filter would hide them without a word.
    await tester.tap(find.text('Not handed in'));
    await settle(tester);
    expect(
      find.textContaining('Amathuba doesn’t say what was handed in for 5'),
      findsOneWidget,
    );

    // With one that can still be handed in, the count is of all of them.
    withOpen = true;
    await tester.pumpWidget(const SizedBox());
    final another = await widgetClient(tester, answer);
    await show(
      tester,
      AmathubaAssignmentsPane(orgUnitId: orgUnit(123), client: another),
      now: DateTime.utc(2026, 11, 10, 9),
    );
    expect(find.text('Ridge couldn’t check one assignment.'), findsOneWidget);
    await tester.tap(find.text('Not handed in'));
    await settle(tester);
    expect(
      find.text(
        'Ridge couldn’t check 6 assignments, so they aren’t listed here.',
      ),
      findsOneWidget,
    );
  });
}
