// ignore_for_file: avoid_print
// Read-only audit using this app's own Amathuba session. No posts or membership
// changes are made. Run with --no-uninstall to preserve the device's sign-in.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/features/amathuba/amathuba_learning_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/api/amathuba/course_tools_api.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Amathuba course and REST access audit', (tester) async {
    final client = AmathubaClient.instance;
    await client.restore();
    expect(
      client.connected,
      isTrue,
      reason: 'Connect Amathuba in this app first.',
    );
    final courses = await client.courses();
    // Counts and capabilities only: no course titles, account records or tokens.
    print(
      'Amathuba courses: ${courses.length}; LMS IDs: ${courses.where((c) => c.orgUnitId != null).length}',
    );
    final course = courses.firstWhere((c) => c.orgUnitId != null && c.active);
    final id = course.orgUnitId!;
    final assignments = await client.assignments(id);
    print('Assignments parsed: ${assignments.length}');
    var receipts = 0, downloaded = false;
    for (final assignment in assignments) {
      List<AmathubaAssignmentRecord> records;
      try {
        records = await client.assignmentRecords(id, assignment.id);
      } on AmathubaException catch (e) {
        print(
          'Receipt access: ${e.statusCode}; group assignment: ${assignment.group}',
        );
        continue;
      }
      receipts += records.fold<int>(0, (n, r) => n + r.submissions.length);
      for (final record in records) {
        for (final submission in record.submissions) {
          if (!downloaded &&
              submission.files.isNotEmpty &&
              (submission.files.first.size ?? 0) < 1024 * 1024) {
            final path = await client.assignmentFilePath(
              id,
              assignment.id,
              submission.files.first,
              submissionId: submission.id,
            );
            final file = await client.downloadLearningFile(path);
            expect(file.bytes, isNotEmpty);
            downloaded = true;
          }
        }
      }
    }
    print(
      'Submission receipts parsed: $receipts; attachment download: $downloaded',
    );
    final forums = await client.discussionForums(id);
    var topicCount = 0, postCount = 0;
    for (final forum in forums.take(3)) {
      final topics = await client.discussionTopics(id, forum.id);
      topicCount += topics.length;
      for (final topic in topics.take(1)) {
        final posts = await client.discussionPosts(id, forum.id, topic.id);
        postCount += posts.items.length;
        if (posts.items.isNotEmpty) {
          final thread = await client.discussionPosts(
            id,
            forum.id,
            topic.id,
            threadId: posts.items.first.threadId,
          );
          expect(thread.items, isNotEmpty);
        }
      }
    }
    print(
      'Discussions parsed: ${forums.length} forums, $topicCount topics, $postCount posts',
    );
    final groups = await client.courseGroups(id);
    print(
      'Groups parsed: ${groups.mine.length} mine, ${groups.available.length} available, ${groups.categories.length} categories',
    );
    expect(groups.availableError, isNull);
    // Render the real course tabs without making any write requests.
    final captureKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: RepaintBoundary(
          key: captureKey,
          child: AmathubaCoursePage(course: course),
        ),
      ),
    );
    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 60 && finder.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(finder, findsWidgets);
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    }

    Future<void> capture(String name) async {
      final boundary =
          captureKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/data/user/0/za.uct.fa_uct_mobile/cache/amathuba-$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    }

    await waitFor(find.textContaining('Due:'));
    await capture('assignments');
    await tester.tap(find.text('Discussions').first);
    await waitFor(find.text(forums.first.name));
    await capture('discussions');
    await tester.tap(find.text('Groups').first);
    await waitFor(find.text('Your groups'));
    await capture('groups');
    print(
      'Live assignment, discussion and group tabs rendered without errors.',
    );
  });
}
