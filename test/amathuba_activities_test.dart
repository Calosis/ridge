import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/course_tools_api.dart';
import 'package:ridge/data/amathuba/assignment_deadline.dart';
import 'package:ridge/features/amathuba/assignments/amathuba_assignment_page.dart';
import 'package:ridge/features/amathuba/discussions/amathuba_discussion_posts_page.dart';
import 'package:ridge/features/amathuba/discussions/discussion_thread.dart';
import 'package:ridge/theme/ridge_theme.dart';

import 'support/amathuba_fixtures.dart';
import 'support/spoken.dart';

AmathubaAssignment _work(
  String name, {
  String? due,
  String? start,
  String? close,
}) => AmathubaAssignment.fromJson({
  'Id': 1,
  'Name': name,
  'DueDate': due,
  'Availability': {'StartDate': start, 'EndDate': close},
});

AmathubaDiscussionPost _post(
  int id, {
  int? parent,
  String author = 'Student',
  String date = '2026-11-15T08:00:00Z',
}) => AmathubaDiscussionPost.fromJson({
  ...postFixture(id, parent: parent),
  'PostingUserDisplayName': author,
  'DatePosted': date,
});

const _phone = Size(390, 844);
const _phoneSide = Size(844, 390);
const _tablet = Size(1194, 834);

void main() {
  group('deadlines', () {
    // Saturday 14 November 2026 at noon in Cape Town.
    final now = DateTime.utc(2026, 11, 14, 12);

    test('are placed by what the student can still do', () {
      const none = AssignmentReceipt(ReceiptState.none);
      AssignmentStage stage(
        AmathubaAssignment work, [
        AssignmentReceipt? receipt = none,
      ]) => assignmentStage(work, receipt, now);

      expect(
        stage(_work('Soon', due: '2026-11-15T10:00:00Z')),
        AssignmentStage.soon,
      );
      expect(
        stage(_work('Later', due: '2026-12-15T10:00:00Z')),
        AssignmentStage.later,
      );
      expect(stage(_work('No date')), AssignmentStage.undated);
      expect(
        stage(
          _work(
            'Overdue',
            due: '2026-11-13T10:00:00Z',
            close: '2026-11-16T10:00:00Z',
          ),
        ),
        AssignmentStage.overdue,
      );
      // Without a closing time nobody promised that late work is taken.
      expect(
        stage(_work('Past', due: '2026-11-13T10:00:00Z')),
        AssignmentStage.past,
      );
      expect(
        stage(_work('Closed', close: '2026-11-13T10:00:00Z')),
        AssignmentStage.past,
      );
      expect(
        stage(
          _work('Done', due: '2026-11-15T10:00:00Z'),
          const AssignmentReceipt(ReceiptState.submitted),
        ),
        AssignmentStage.done,
      );
      // A failed check never counts as handed in, and never as nothing found.
      const failed = AssignmentReceipt(ReceiptState.unavailable);
      expect(failed.known, isFalse);
      expect(
        stage(_work('Unknown', due: '2026-11-15T10:00:00Z'), failed),
        AssignmentStage.soon,
      );
    });

    test('are named by the campus day, not the UTC one', () {
      // 00:30 on the 15th in Cape Town is still the 14th in UTC.
      final midnight = DateTime.parse('2026-11-14T22:30:00Z');
      expect(plainDeadline(midnight, now), 'Tomorrow, 00:30');
      expect(fullDeadline(midnight, now), 'Sunday 15 November, 00:30');
      expect(
        plainDeadline(DateTime.parse('2026-11-18T15:00:00Z'), now),
        'Wednesday, 17:00',
      );
      // A week away would be the same weekday again, so it gets its date.
      expect(
        plainDeadline(DateTime.parse('2026-11-21T15:00:00Z'), now),
        '21 Nov, 17:00',
      );
      expect(
        plainDeadline(DateTime.parse('2027-01-05T15:00:00Z'), now),
        '5 Jan 2027, 17:00',
      );
    });

    test('never promise more time than is left', () {
      ({int value, String unit}) left(String date) =>
          timeLeft(DateTime.parse(date), now);
      expect(left('2026-11-17T09:00:00Z'), (value: 2, unit: 'days'));
      expect(left('2026-11-15T21:59:00Z'), (value: 35, unit: 'hours'));
      expect(left('2026-11-14T11:30:00Z'), (value: 90, unit: 'min'));
      expect(left('2026-11-14T09:00:00Z'), (value: 0, unit: 'min'));
    });
  });

  group('threads', () {
    test('keep a reply and all that was said about it together', () {
      final strands = replyStrands([
        _post(7),
        _post(10, parent: 7),
        _post(11, parent: 7),
        _post(12, parent: 10, author: 'First'),
        _post(13, parent: 12, author: 'Second'),
        _post(14, parent: 13, author: 'Third'),
        _post(15, parent: 10, author: 'Fourth'),
      ], rootId: '7');
      expect(
        [
          for (final strand in strands)
            [for (final reply in strand) (reply.post.id, reply.answers?.id)],
        ],
        [
          // Whoever answers the question itself doesn't have to say so.
          [
            ('10', null),
            ('12', '10'),
            ('13', '12'),
            ('14', '13'),
            ('15', '10'),
          ],
          [('11', null)],
        ],
      );
    });

    test('show every post once, even when its parent is missing or a loop', () {
      final strands = replyStrands([
        _post(10, parent: 99),
        _post(11, parent: 12),
        _post(12, parent: 11),
      ], rootId: '7');
      expect([
        for (final strand in strands)
          for (final reply in strand) reply.post.id,
      ], unorderedEquals(['10', '11', '12']));
    });

    test('call people by name and never by title', () {
      expect(shortName('Naledi Sample'), 'Naledi');
      expect(shortName('Dr Lindiwe Fictional'), 'Lindiwe');
      expect(shortName('Fictional, Lindiwe (Dr)'), 'Lindiwe');
      expect(shortName('Prof. Fictional'), 'Prof. Fictional');
      expect(shortName('Anonymous'), 'Anonymous');
    });

    test('keep one Re: in the subject', () {
      expect(replySubject('Question'), 'Re: Question');
      expect(replySubject('RE: re: Question'), 'Re: Question');
    });
  });

  group('on every screen', () {
    Future<AmathubaClient> client(
      WidgetTester tester,
      Future<http.Response> Function(http.Request) handler,
    ) async => (await tester.runAsync(() => learningClient(handler)))!;

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 25));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
    }

    Future<void> resize(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      await settle(tester);
      expect(tester.takeException(), isNull);
    }

    Future<void> show(WidgetTester tester, Widget page, Size size) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(theme: ridgeTheme(Brightness.light), home: page),
      );
      await settle(tester);
    }

    final forum = AmathubaDiscussion.fromJson({
      'ForumId': 2,
      'Name': 'Questions',
    }, isTopic: false);
    final topic = AmathubaDiscussion.fromJson({
      'TopicId': 3,
      'Name': 'Week one',
    }, isTopic: true);

    Future<AmathubaClient> twoThreads(WidgetTester tester) =>
        client(tester, (request) async {
          final thread = request.url.queryParameters['threadId'];
          return learningResponse([
            for (final post in [
              {...postFixture(7), 'Subject': 'First question'},
              {...postFixture(8), 'ThreadId': 8, 'Subject': 'Second question'},
            ])
              if (thread == null || thread == '${post['ThreadId']}') post,
          ]);
        });

    testWidgets('a screen reader gets each part of an assignment apart', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final api = await client(tester, (_) async => learningResponse([]));
      await show(
        tester,
        AmathubaAssignmentPage(
          orgUnitId: orgUnit(123),
          assignment: AmathubaAssignment.fromJson({
            'Id': 1,
            'Name': 'Project report',
            'DueDate': '2099-11-15T12:00:00Z',
            'CustomInstructions': {
              'Html': '<p>Work in pairs.</p><p>Hand in one report.</p>',
            },
            'Attachments': [
              {'FileId': 4, 'FileName': 'Brief.pdf', 'Size': 2048},
            ],
          }),
          client: api,
        ),
        const Size(390, 1600),
      );
      expectApart(
        tester,
        text: ['Work in pairs.', 'Hand in one report.'],
        buttons: [RegExp(r'Brief\.pdf\nPDF · 2 KB')],
      );
      expectApart(tester, headings: ['Instructions']);
      handle.dispose();
    });

    testWidgets('a screen reader gets a post and its reply button apart', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final api = await client(
        tester,
        (_) async => learningResponse([
          {
            ...postFixture(7),
            'Message': {'Html': '<p>Where is it?</p><p>I looked twice.</p>'},
          },
          {
            ...postFixture(9, parent: 7),
            'PostingUserDisplayName': 'Tutor',
            'Message': {'Html': '<p>Behind the library.</p>'},
          },
        ]),
      );
      await show(
        tester,
        AmathubaDiscussionPostsPage(
          orgUnitId: orgUnit(123),
          forum: forum,
          topic: topic,
          client: api,
        ),
        const Size(390, 1600),
      );
      await tester.tap(find.text('Question').first);
      await settle(tester);
      expectApart(
        tester,
        text: ['Where is it?', 'I looked twice.', 'Behind the library.'],
        buttons: ['Reply to Tutor'],
      );
      handle.dispose();
    });

    testWidgets('a half-written reply survives rotating and unfolding', (
      tester,
    ) async {
      final api = await twoThreads(tester);
      await show(
        tester,
        AmathubaDiscussionPostsPage(
          orgUnitId: orgUnit(123),
          forum: forum,
          topic: topic,
          client: api,
        ),
        _phone,
      );
      await tester.tap(find.text('First question'));
      await settle(tester);
      await tester.enterText(find.byType(EditableText), 'Half a thought');
      for (final size in [_phoneSide, _tablet, _phone, _tablet]) {
        await resize(tester, size);
        expect(find.text('Half a thought'), findsOneWidget, reason: '$size');
      }
      expect(find.text('Second question').hitTestable(), findsOneWidget);
    });

    testWidgets('a draft waits while another thread is open', (tester) async {
      final api = await twoThreads(tester);
      await show(
        tester,
        AmathubaDiscussionPostsPage(
          orgUnitId: orgUnit(123),
          forum: forum,
          topic: topic,
          client: api,
        ),
        _tablet,
      );
      await tester.tap(find.text('First question').first);
      await settle(tester);
      await tester.enterText(find.byType(EditableText).last, 'For the first');
      await settle(tester);
      expect(find.text('Your reply isn’t posted yet'), findsOneWidget);

      await tester.tap(find.text('Second question').first);
      await settle(tester);
      expect(find.text('For the first'), findsNothing);
      await tester.tap(find.text('First question').first);
      await settle(tester);
      expect(find.text('For the first'), findsOneWidget);
    });

    testWidgets('a running download survives rotating and unfolding', (
      tester,
    ) async {
      // A PDF opens in Ridge. A Word file is what still gets downloaded.
      final file = Completer<http.Response>();
      var downloads = 0;
      final saved = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('ridge/session'),
        (call) async {
          if (call.method != 'saveMailAttachment') return null;
          saved.add((call.arguments as Map)['name']);
          return true;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('ridge/session'),
          null,
        ),
      );
      final api = await client(tester, (request) {
        final path = request.url.path;
        if (path.contains('/attachments/')) {
          downloads++;
          return file.future;
        }
        if (path.endsWith('/dropbox/folders/')) {
          return Future.value(
            learningResponse([
              {
                'Id': 5,
                'Name': 'Project report',
                'Attachments': [
                  {'FileId': 9, 'FileName': 'brief.docx', 'Size': 64},
                ],
              },
            ]),
          );
        }
        return Future.value(learningResponse([]));
      });
      await show(
        tester,
        AmathubaAssignmentPage(
          orgUnitId: orgUnit(123),
          assignment: AmathubaAssignment.fromJson({
            'Id': 5,
            'Name': 'Project report',
            'Attachments': [
              {'FileId': 9, 'FileName': 'brief.docx', 'Size': 64},
            ],
          }),
          client: api,
        ),
        _phone,
      );
      await tester.tap(find.text('brief.docx'));
      await settle(tester);
      expect(find.textContaining('Downloading'), findsOneWidget);
      for (final size in [_phoneSide, _tablet, _phone]) {
        await resize(tester, size);
        expect(
          find.textContaining('Downloading', skipOffstage: false),
          findsOneWidget,
        );
      }
      file.complete(
        http.Response.bytes(
          [1, 2, 3],
          200,
          headers: {'content-type': 'application/octet-stream'},
        ),
      );
      await settle(tester);
      expect(find.textContaining('Saved'), findsOneWidget);
      expect(saved, ['brief.docx']);
      expect(downloads, 1);
    });
  });
}
