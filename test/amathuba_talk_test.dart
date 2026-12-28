import 'dart:async';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/course_tools_api.dart';
import 'package:ridge/features/amathuba/amathuba_account.dart';
import 'package:ridge/features/amathuba/amathuba_groups_pane.dart';
import 'package:ridge/features/amathuba/assignments/activity_parts.dart';
import 'package:ridge/features/amathuba/discussions/amathuba_discussion_posts_page.dart';
import 'package:ridge/features/amathuba/discussions/amathuba_discussions_pane.dart';
import 'package:ridge/features/amathuba/discussions/discussion_composer.dart';
import 'package:ridge/features/amathuba/discussions/discussion_conversation.dart';
import 'package:ridge/features/amathuba/discussions/discussion_reply.dart';
import 'package:ridge/features/amathuba/discussions/discussion_thread.dart';
import 'package:ridge/features/amathuba/discussions/newest_voice.dart';
import 'package:ridge/features/amathuba/discussions/topics_seen.dart';
import 'package:ridge/features/amathuba/forget_amathuba.dart';
import 'package:ridge/features/amathuba/groups/group_cards.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/groups/group_table.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_refresh.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/amathuba_fixtures.dart';
import 'support/spoken.dart';

/// What a post says about who wrote it. Student 42 is the one signed in.
Map<String, dynamic> _by(
  int id,
  String author,
  int authorId, {
  int? parent,
  DateTime? at,
  List<int>? replies,
}) => {
  ...postFixture(id, parent: parent),
  'Subject': 'Thread $id',
  'PostingUserDisplayName': author,
  'PostingUserId': authorId,
  'DatePosted': (at ?? DateTime.utc(2026, 11, 15, 8)).toIso8601String(),
  'ReplyPostIds': ?replies,
};

AmathubaDiscussionPost _post(
  int id,
  String author,
  int who, {
  int? parent,
  DateTime? at,
}) => AmathubaDiscussionPost.fromJson(
  _by(id, author, who, parent: parent, at: at),
);

AmathubaDiscussion _topic(int id) =>
    AmathubaDiscussion.fromJson({'TopicId': id, 'Name': 'T$id'}, isTopic: true);

AmathubaGroup _group({int? members, bool full = false}) =>
    AmathubaGroup.fromJson({
      ...groupFixture(9, full: full),
      'MemberCount': members,
    });

AmathubaGroupCategory _category(Object? places) =>
    AmathubaGroupCategory.fromJson({
      ...categoryFixture(),
      'MaxUsersPerGroup': places,
    });

Future<void> _signIn(int student) async {
  await AmathubaAccount.instance.identify(
    await learningClient(
      (request) async => request.url.path.endsWith('/users/whoami')
          ? learningResponse({'Identifier': '$student'})
          : http.Response('', 404),
    ),
    again: true,
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 40));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
}

/// Lets answers in without any time passing on the page.
Future<void> _answers(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(Duration.zero);
  }
}

/// Something goes to its new place in small steps and in one direction.
Future<void> _expectGlide(WidgetTester tester, double Function() at) async {
  final way = [at()];
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    way.add(at());
  }
  await _settle(tester);
  expect(at(), closeTo(way.last, .5));
  final whole = way.last - way.first;
  expect(whole.abs(), greaterThan(20), reason: 'it moves at all');
  for (var i = 1; i < way.length; i++) {
    expect(
      (way[i] - way[i - 1]) / whole,
      inInclusiveRange(-.001, .25),
      reason: 'step $i of $way',
    );
  }
}

Future<void> _show(WidgetTester tester, Widget page) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(412, 1400);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ridgeTheme(Brightness.light),
      home: Scaffold(body: page),
    ),
  );
  await _settle(tester);
}

class _NoPhotos extends Fake implements BaseCacheManager {
  @override
  Future<FileInfo?> getFileFromCache(
    String key, {
    bool ignoreMemCache = false,
  }) async => throw StateError('No photos here');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final course = orgUnit(123), other = orgUnit(456);
  final monday = DateTime.utc(2026, 11, 16, 8);
  DateTime day(int after) => monday.add(Duration(days: after));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await forgetAmathuba();
  });
  tearDown(forgetAmathuba);

  group('what is new in a topic', () {
    final seen = TopicsSeen.instance;
    final topic = _topic(20);
    bool isNew(AmathubaDiscussionPost post, [OrgUnit? of]) =>
        seen.isNew(post, seen.since(of ?? course, topic));

    test(
      'is nothing on the first visit, and then what came after it',
      () async {
        await _signIn(42);
        await seen.load();
        expect(isNew(_post(1, 'Tom van Sample', 2, at: day(0))), isFalse);

        await seen.begin(course, day(0), day(1));
        expect(isNew(_post(1, 'Tom van Sample', 2, at: day(0))), isFalse);
        expect(isNew(_post(2, 'Tom van Sample', 2, at: day(2))), isTrue);
        expect(isNew(_post(3, 'Thandi Example', 42, at: day(2))), isFalse);
        expect(
          isNew(_post(2, 'Tom van Sample', 2, at: day(2)), other),
          isFalse,
        );

        // A later list doesn't start over, and an opened thread is not new.
        await seen.begin(course, day(5), day(5));
        expect(isNew(_post(2, 'Tom van Sample', 2, at: day(2))), isTrue);
        await seen.open(_post(2, 'Tom van Sample', 2, at: day(2)));
        expect(isNew(_post(2, 'Tom van Sample', 2, at: day(2))), isFalse);

        // Looking at the topic goes for all of its threads, and never back.
        await seen.look(course, topic, day(3));
        expect(isNew(_post(4, 'Mia Specimen', 3, at: day(3))), isFalse);
        expect(isNew(_post(5, 'Mia Specimen', 3, at: day(4))), isTrue);
        await seen.look(course, topic, day(1));
        expect(isNew(_post(4, 'Mia Specimen', 3, at: day(3))), isFalse);
      },
    );

    test('belongs to one student and goes when they sign out', () async {
      await _signIn(42);
      await seen.load();
      await seen.begin(course, day(0), day(0));
      await seen.look(course, topic, day(1));
      expect(seen.since(course, topic), day(1));

      // Another student on the same phone sees nothing of it.
      final ended = AmathubaAccount.instance.ended();
      expect(seen.since(course, topic), isNull);
      await ended;
      await seen.begin(course, day(4), day(4));
      expect(seen.since(course, topic), isNull, reason: 'nobody is known');
      await _signIn(7);
      await seen.load();
      expect(seen.since(course, topic), isNull);

      // The first one finds it again, until they sign out.
      await _signIn(42);
      await seen.load();
      expect(seen.since(course, topic), day(1));
      await forgetAmathuba();
      final kept = (await SharedPreferences.getInstance()).getKeys();
      expect(kept.where((key) => key.contains('topicsSeen')), isEmpty);
      await _signIn(42);
      await seen.load();
      expect(seen.since(course, topic), isNull);
    });
  });

  group('who replied', () {
    final root = _post(7, 'Keabetswe Example', 1);
    String? of(List<AmathubaDiscussionPost> replies) =>
        whoReplied([root, ...replies], root);

    test('names people, and the student first', () async {
      await _signIn(42);
      final tom = _post(8, 'Tom van Sample', 2, parent: 7);
      final lindiwe = _post(9, 'Dr Lindiwe Fictional', 3, parent: 7);
      final mine = _post(10, 'Thandi Example', 42, parent: 9);
      expect(of([tom]), 'From Tom');
      expect(of([tom, lindiwe]), 'From Tom and Lindiwe');
      expect(of([tom, mine]), 'From you and Tom');
      expect(of([tom, lindiwe, mine]), 'From you, Tom and Lindiwe');
      expect(
        of([tom, lindiwe, _post(11, 'Mia Specimen', 4)]),
        'From Tom, Lindiwe and Mia',
      );
      final four = [
        tom,
        lindiwe,
        _post(11, 'Mia Specimen', 4),
        _post(12, 'Ruan Placeholder', 5),
      ];
      expect(of(four), 'From 4 people');
      expect(of([...four, mine]), 'From you and 4 others');
    });

    test('says nothing when Amathuba doesn’t say who it was', () {
      expect(
        of([AmathubaDiscussionPost.fromJson(postFixture(8, parent: 7))]),
        isNull,
      );
      expect(of([]), isNull);
    });
  });

  test('a list says whether a thread was answered, and never how often', () {
    String? of(Object? direct) => answeredWord(
      AmathubaDiscussionPost.fromJson({
        ...postFixture(7),
        'ReplyPostIds': direct,
      }),
    );
    expect(of([8]), 'Answered');
    expect(of([8, 9, 10, 11]), 'Answered');
    expect(of([]), 'No answer yet');
    expect(of(null), isNull);
    expect(
      answeredWord(AmathubaDiscussionPost.fromJson(postFixture(7))),
      isNull,
    );
  });

  testWidgets('the discussions say what came since the last visit', (
    tester,
  ) async {
    final now = DateTime.now().toUtc();
    DateTime ago(int hours) => now.subtract(Duration(hours: hours));
    final threads = [_by(7, 'Tom van Sample', 2, at: ago(30), replies: [])];
    await tester.runAsync(() => _signIn(42));
    Future<void> visit() async {
      // As long as Ridge runs it keeps an answer for a moment, so this is
      // another day.
      final api = (await tester.runAsync(
        () => learningClient((request) async {
          final path = request.url.path;
          return learningResponse(
            path.endsWith('/forums/')
                ? [
                    {'ForumId': 1, 'Name': 'Questions'},
                  ]
                : path.endsWith('/topics/')
                ? [
                    {'TopicId': 20, 'Name': 'Lectures'},
                  ]
                : threads,
          );
        }, profileImageCache: _NoPhotos()),
      ))!;
      await _show(tester, const SizedBox());
      await _show(
        tester,
        AmathubaDiscussionsPane(orgUnitId: course, client: api),
      );
    }

    await visit();
    expect(find.text('1 thread this week'), findsOneWidget);
    expect(find.text('New'), findsNothing);
    expect(find.text('No answer yet'), findsWidgets);
    expect(find.text('Answered'), findsNothing);

    // Somebody else and the student themselves write.
    threads.addAll([
      _by(8, 'Mia Specimen', 3, at: ago(3), replies: [9, 10]),
      _by(11, 'Thandi Example', 42, at: ago(2), replies: [12, 13]),
    ]);
    await visit();
    expect(find.text('1 new thread'), findsOneWidget);
    expect(
      find.text('Since you last looked here · 3 threads this week'),
      findsOneWidget,
    );
    expect(find.text('Answered'), findsOneWidget);
    expect(find.textContaining(RegExp(r'\d (answer|repl)')), findsNothing);
  });

  testWidgets('nobody is called the newest before every topic was read, and '
      'nothing jumps when one is', (tester) async {
    final now = DateTime.now().toUtc();
    final slow = Completer<void>();
    final api = (await tester.runAsync(
      () => learningClient((request) async {
        final path = request.url.path;
        if (path.contains('/topics/21/')) await slow.future;
        return learningResponse(
          path.endsWith('/forums/')
              ? [
                  {'ForumId': 1, 'Name': 'Questions'},
                ]
              : path.endsWith('/topics/')
              ? [
                  {'TopicId': 20, 'Name': 'Lectures'},
                  {'TopicId': 21, 'Name': 'Tutorials'},
                ]
              : path.contains('/topics/20/')
              ? [_by(7, 'Tom van Sample', 2, at: now)]
              : [
                  _by(
                    8,
                    'Mia Specimen',
                    3,
                    at: now.subtract(const Duration(hours: 5)),
                  ),
                ],
        );
      }, profileImageCache: _NoPhotos()),
    ))!;
    await _show(
      tester,
      AmathubaDiscussionsPane(orgUnitId: course, client: api),
    );
    await tester.pump(const Duration(seconds: 1));
    double forum() => tester.getTopLeft(find.text('Questions')).dy;
    // The rows say what is known, and there is no sheet yet.
    expect(find.text('Tom: Thread 7', findRichText: true), findsOneWidget);
    expect(find.byType(NewestVoice), findsNothing);
    final before = forum();

    slow.complete();
    await _answers(tester);
    expect(find.byType(NewestVoice), findsOneWidget);
    expect(find.text('2 threads this week'), findsOneWidget);
    expect(forum(), before, reason: 'in the first frame');
    await _expectGlide(tester, forum);
  });

  testWidgets('a reply that comes later makes room for itself, and the others '
      'stay as they are', (tester) async {
    await tester.runAsync(() => _signIn(42));
    final replies = [
      _by(8, 'Mia Specimen', 3, parent: 7),
      _by(9, 'Tom van Sample', 2, parent: 7),
    ];
    final api = (await tester.runAsync(
      () => learningClient(
        (_) async => learningResponse([_by(7, 'Lerato Sample', 1), ...replies]),
        profileImageCache: _NoPhotos(),
      ),
    ))!;
    await _show(
      tester,
      AmathubaDiscussionPostsPage(
        orgUnitId: course,
        forum: AmathubaDiscussion.fromJson({
          'ForumId': 1,
          'Name': 'Questions',
        }, isTopic: false),
        topic: _topic(20),
        thread: _post(7, 'Lerato Sample', 1),
        client: api,
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    double tom() => tester.getTopLeft(find.text('Tom van Sample')).dy;
    double door() =>
        tester.getTopLeft(find.text('Open Discussions in Amathuba')).dy;
    final (tomWas, doorWas) = (tom(), door());
    final card = tester.state(
      find.ancestor(
        of: find.text('Tom van Sample'),
        matching: find.byType(FirstSight),
      ),
    );

    // One answers Mia, and one the question.
    replies.addAll([
      _by(10, 'Ruan Placeholder', 5, parent: 8),
      _by(11, 'Naledi Example', 6, parent: 7),
    ]);
    unawaited(tester.widget<RidgePage>(find.byType(RidgePage)).onRefresh!());
    await _answers(tester);
    expect(find.text('4 replies'), findsOneWidget);
    expect(tom(), closeTo(tomWas, 1), reason: 'in the first frame');
    await _expectGlide(tester, tom);
    expect(tom(), greaterThan(tomWas + 60));
    expect(door(), greaterThan(doorWas + 120));
    expect(
      tester.state(
        find.ancestor(
          of: find.text('Tom van Sample'),
          matching: find.byType(FirstSight),
        ),
      ),
      same(card),
    );
    expect(find.text('Naledi Example'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a topic keeps its marks while it is open, and a thread that was '
      'opened loses its own', (tester) async {
    final now = DateTime.now().toUtc();
    DateTime ago(int hours) => now.subtract(Duration(hours: hours));
    final api = (await tester.runAsync(() async {
      await _signIn(42);
      await TopicsSeen.instance.load();
      await TopicsSeen.instance.begin(course, ago(40), now);
      return learningClient(
        (request) async => learningResponse(
          request.url.queryParameters['threadId'] == null
              ? [
                  _by(7, 'Tom van Sample', 2, at: ago(30), replies: []),
                  _by(8, 'Mia Specimen', 3, at: ago(3), replies: [10]),
                  _by(9, 'Thandi Example', 42, at: ago(2)),
                ]
              : [
                  _by(8, 'Mia Specimen', 3, at: ago(3)),
                  _by(10, 'Tom van Sample', 2, parent: 8, at: ago(2)),
                  _by(12, 'Thandi Example', 42, parent: 10, at: ago(1)),
                  _by(13, 'Mia Specimen', 3, parent: 12, at: ago(1)),
                ],
        ),
        profileImageCache: _NoPhotos(),
      );
    }))!;
    final page = AmathubaDiscussionPostsPage(
      orgUnitId: course,
      forum: AmathubaDiscussion.fromJson({
        'ForumId': 1,
        'Name': 'Questions',
      }, isTopic: false),
      topic: _topic(20),
      client: api,
    );
    await _show(tester, page);
    expect(find.text('2 new threads'), findsOneWidget);
    expect(find.text('New'), findsNWidgets(2));
    expect(find.textContaining('You · '), findsOneWidget);
    // Amathuba lists one answer to a thread that has three replies, so the list
    // gives no number. It doesn't say anything about the third thread.
    expect(find.textContaining('Answered'), findsOneWidget);
    expect(find.textContaining('No answer yet'), findsOneWidget);
    expect(find.textContaining(RegExp(r'\d (answer|repl)')), findsNothing);

    final handle = tester.ensureSemantics();
    await tester.tap(find.text('Thread 8'));
    await _settle(tester);
    expect(find.text('3 replies'), findsOneWidget);
    expect(find.text('From you, Tom and Mia'), findsOneWidget);
    expect(find.textContaining('To Tom · '), findsOneWidget);
    // What answers the student says so, and the page leads there.
    expect(find.textContaining('Answers you · '), findsOneWidget);
    expectApart(
      tester,
      headings: ['3 replies'],
      buttons: ['Mia answered you', 'Reply to Tom van Sample'],
    );
    await tester.tap(find.text('Mia answered you'));
    await _settle(tester);
    handle.dispose();
    await tester.pageBack();
    await _settle(tester);
    expect(find.text('New'), findsOneWidget);
    expect(find.text('1 new thread'), findsOneWidget);

    // The next time everything here has been on screen.
    await _show(tester, const SizedBox());
    await _show(tester, page);
    expect(find.text('New'), findsNothing);
    expect(find.text('3 threads this week'), findsOneWidget);
  });

  group('places in a group', () {
    test('are only counted when Amathuba’s numbers agree', () {
      expect(_category(15).places, 15);
      expect(_category(null).places, isNull);
      expect(_category(0).places, isNull);
      expect(freePlaces(_group(members: 11), _category(15)), 4);
      expect(freePlaces(_group(members: 15, full: true), _category(15)), 0);
      for (final (members, full, places) in [
        (11, false, null),
        (null, false, 15),
        (15, false, 15),
        (16, false, 15),
        (11, true, 15),
      ]) {
        expect(
          freePlaces(_group(members: members, full: full), _category(places)),
          isNull,
          reason: '$members of $places, full: $full',
        );
      }
      expect(freePlaces(_group(members: 11), null), isNull);
    });

    test('are chairs without anything on them', () {
      expect(GroupTable.seats(1, null), (taken: 1, free: 0));
      expect(GroupTable.seats(2, 6), (taken: 2, free: 4));
      expect(GroupTable.seats(5, 5), (taken: 5, free: 0));
      // A chair less than there are places would be wrong too.
      expect(GroupTable.seats(5, 15), (taken: 5, free: 0));
      expect(GroupTable.seats(12, 15), (taken: 8, free: 0));
      expect(GroupTable.seats(40, null), (taken: 8, free: 0));
      expect(GroupTable.seats(null, 6), isNull);
      expect(GroupTable.seats(0, 6), isNull);
    });

    testWidgets('are said in words beside the picture', (tester) async {
      final api = (await tester.runAsync(
        () => learningClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/groups/')) {
            return learningResponse({
              'Objects': [
                {...groupFixture(8), 'MemberCount': 4},
              ],
              'Next': null,
            });
          }
          if (path.endsWith('selfEnrollmentAvailable')) {
            return learningResponse({
              'Objects': [
                {...groupFixture(9), 'MemberCount': 5},
                {...groupFixture(10, full: true), 'MemberCount': 6},
                {...groupFixture(11, category: 5), 'MemberCount': 5},
              ],
              'Next': null,
            });
          }
          return learningResponse([
            {...categoryFixture(), 'MaxUsersPerGroup': 6},
            {...categoryFixture(), 'GroupCategoryId': 5, 'Name': 'Others'},
          ]);
        }),
      ))!;
      await _show(tester, AmathubaGroupsPane(orgUnitId: course, client: api));
      expect(find.text('You and 3 others · 2 free places'), findsOneWidget);
      expect(find.text('1 free place'), findsOneWidget);
      expect(find.text('6 members'), findsOneWidget);
      expect(find.text('Full'), findsOneWidget);
      expect(find.text('5 members'), findsOneWidget);
    });
  });

  testWidgets(
    'groups come in where they belong, and a new one moves the rest',
    (tester) async {
      final wait = Completer<void>();
      final mine = [groupFixture(8)];
      final api = (await tester.runAsync(
        () => learningClient((request) async {
          await wait.future;
          final path = request.url.path;
          return learningResponse(
            path.endsWith('/groups/')
                ? {'Objects': mine, 'Next': null}
                : path.endsWith('selfEnrollmentAvailable')
                ? {
                    'Objects': [groupFixture(9)],
                    'Next': null,
                  }
                : [categoryFixture()],
          );
        }),
      ))!;
      await _show(tester, AmathubaGroupsPane(orgUnitId: course, client: api));
      expect(find.byType(MyGroup), findsNothing);
      wait.complete();
      await _answers(tester);
      double open() => tester.getTopLeft(find.byType(RidgeSection)).dy;
      final first = open();
      await _settle(tester);
      expect(open(), first, reason: 'nothing moves while the page comes in');

      mine.add(groupFixture(10));
      unawaited(
        tester.widget<RidgeRefresh>(find.byType(RidgeRefresh)).onRefresh(),
      );
      await _answers(tester);
      expect(find.byType(MyGroup), findsNWidgets(2));
      expect(open(), first, reason: 'in the first frame');
      await _expectGlide(tester, open);
      expect(open(), greaterThan(first + 200));
    },
  );

  test('groups under each other never sit in the same place', () {
    expect(GroupRoom.assign(['Tutorial groups', 'Lab groups', 'Team Protea']), [
      GroupRoom.tutorial,
      GroupRoom.lab,
      GroupRoom.project,
    ]);
    for (final names in [
      ['Tutorial 1', 'Tutorial 2'],
      ['Study circle', 'Tutorial 1', 'Tutorial 2', 'Reading group'],
      [for (var i = 0; i < 9; i++) 'Tutorial $i'],
    ]) {
      final rooms = GroupRoom.assign(names);
      expect(rooms, hasLength(names.length));
      for (var i = 1; i < rooms.length; i++) {
        expect(rooms[i], isNot(rooms[i - 1]), reason: '$names');
      }
      expect(rooms.take(4).toSet(), hasLength(rooms.take(4).length));
    }
  });

  testWidgets('what is being answered stays above the keyboard', (
    tester,
  ) async {
    final api = (await tester.runAsync(
      () => learningClient(
        (_) async => learningResponse([
          postFixture(7),
          for (var i = 8; i < 20; i++)
            {
              ...postFixture(i, parent: 7),
              'Message': {'Html': '<p>Reply number $i</p>'},
            },
        ]),
      ),
    ))!;
    await _show(
      tester,
      AmathubaDiscussionPostsPage(
        orgUnitId: course,
        forum: AmathubaDiscussion.fromJson({
          'ForumId': 1,
          'Name': 'Questions',
        }, isTopic: false),
        topic: _topic(20),
        client: api,
      ),
    );
    await tester.tap(find.text('Question').first);
    await _settle(tester);
    // One further down, where the keyboard will be.
    final post = find.textContaining('Reply number 13', findRichText: true);
    double composer() => tester.getTopLeft(find.byType(DiscussionComposer)).dy;
    await tester.tap(find.text('Reply').at(5));
    await tester.pump();
    for (final keyboard in [200.0, 500.0, 800.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await tester.pump(const Duration(milliseconds: 80));
    }
    await _settle(tester);
    expect(composer(), lessThan(600));
    final below = composer() - tester.getBottomLeft(post).dy;
    expect(below, inInclusiveRange(1, 90));

    // It doesn't hold on to it when the student reads on.
    double offset() => tester
        .widget<CustomScrollView>(find.byType(CustomScrollView).last)
        .controller!
        .offset;
    final before = offset();
    await tester.drag(find.byType(CustomScrollView).last, const Offset(0, 200));
    await _settle(tester);
    expect(offset(), lessThan(before - 100));
  });

  testWidgets('a post that arrived and a bag that is put down move once, and '
      'not with reduced motion', (tester) async {
    Future<void> show(bool still) => tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: MediaQuery(
          key: ValueKey(still),
          data: MediaQueryData(disableAnimations: still),
          child: Column(
            children: [
              JustPosted(id: '1', seen: {}, child: const Text('My reply')),
              const GroupTable(
                room: GroupRoom.garden,
                members: 3,
                places: 6,
                pigment: Color(0xFF2D6B49),
                arriving: true,
              ),
            ],
          ),
        ),
      ),
    );
    Size words() => tester.getSize(find.byType(JustPosted));
    await show(true);
    final whole = words();
    await tester.pump(const Duration(milliseconds: 16));
    expect(words(), whole);
    expect(tester.hasRunningAnimations, isFalse);

    await show(false);
    expect(words().height, lessThan(whole.height));
    await tester.pumpAndSettle();
    expect(words(), whole);
  });
}
