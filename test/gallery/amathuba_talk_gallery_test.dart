import 'dart:async';
import 'dart:convert';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/course_tools_api.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/features/amathuba/amathuba_account.dart';
import 'package:ridge/features/amathuba/amathuba_groups_pane.dart';
import 'package:ridge/features/amathuba/courses/amathuba_course_page.dart';
import 'package:ridge/features/amathuba/discussions/amathuba_discussion_posts_page.dart';
import 'package:ridge/features/amathuba/discussions/topics_seen.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/groups/group_table.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/amathuba_fixtures.dart';
import '../support/lecturer_texts.dart';
import 'gallery.dart';

/// Discussions and groups of a course, with made-up people.
const _seed = 'CSC2002S';
const _me = ('Thandi Example', 42);
const _naledi = ('Naledi Sample', 501);
const _ruan = ('Ruan Placeholder', 502);
const _amina = ('Amina Specimen', 503);
const _kea = ('Keabetswe Example', 504);
const _tom = ('Tom van Sample', 505);
const _lindiwe = ('Dr Lindiwe Fictional', 506);
const _yusuf = ('Yusuf Placeholder', 507);
const _mia = ('Mia Specimen', 508);
const _speedUp = 'Speed-up gets worse after 8 threads';

String _ago({int days = 0, int hours = 0, int minutes = 0}) => DateTime.now()
    .toUtc()
    .subtract(Duration(days: days, hours: hours, minutes: minutes))
    .toIso8601String();

String _in(int days) =>
    DateTime.now().toUtc().add(Duration(days: days)).toIso8601String();

Map<String, dynamic> _place(
  String key,
  int id,
  String name, {
  String about = '',
  bool locked = false,
  bool group = false,
  String? end,
}) => {
  key: id,
  'Name': name,
  'Description': {'Html': about},
  'IsLocked': locked,
  'EndDate': end,
  'GroupTypeId': group ? 1 : null,
};

final _forums = [
  _place('ForumId', 1, 'Course questions', about: houseRules),
  _place('ForumId', 2, 'Assignments'),
  _place('ForumId', 3, 'Tutorials'),
];

const _tutorials = [
  'Asking good questions',
  'Threads and processes',
  'Races',
  'Locks',
  'Deadlock',
  'Memory models',
  'Fork and join',
  'Thread pools',
  'Immutability',
  'Concurrent collections',
  'Measuring speed-up',
  'Amdahl’s law',
  'Testing concurrent code',
  'Exam practice',
];

final _topics = {
  1: [
    _place(
      'TopicId',
      10,
      'Lectures',
      about: '<p>Anything about the slides, the examples or the readings.</p>',
    ),
    _place('TopicId', 11, 'Introduce yourself'),
  ],
  2: [
    _place(
      'TopicId',
      20,
      'Assignment 2: Parallel terrain search',
      about: '<p>Questions about the brief, the samples and the report.</p>',
      end: _in(4),
    ),
    _place('TopicId', 21, 'Assignment 1: Cellular automata', locked: true),
    _place('TopicId', 22, 'Group project planning', group: true),
  ],
  3: [
    for (final (i, name) in _tutorials.indexed)
      _place('TopicId', 30 + i, 'Tutorial ${i + 1}: $name'),
  ],
};

Map<String, dynamic> _post(
  int id,
  (String, int) author,
  String date,
  String subject,
  String html, {
  int? thread,
  int? parent,
  bool deleted = false,
  int? replies,
}) => {
  'PostId': id,
  'ThreadId': thread ?? id,
  'ParentPostId': parent,
  'Subject': subject,
  'Message': {'Html': html},
  'PostingUserDisplayName': author.$1,
  'PostingUserId': author.$2,
  'DatePosted': date,
  'IsDeleted': deleted,
  if (replies != null) 'ReplyPostIds': [for (var i = 0; i < replies; i++) i],
};

final _threads = {
  10: [
    _post(
      101,
      _naledi,
      _ago(hours: 26),
      'Is the happens-before example on the test?',
      '<p>The one with two volatile flags from Tuesday.</p>',
      replies: 0,
    ),
    _post(
      102,
      _ruan,
      _ago(days: 9),
      'Recording for week 9',
      '<p>The link stops after ten minutes for me.</p>',
      replies: 1,
    ),
  ],
  11: [
    _post(111, _amina, _ago(days: 60), 'Hello from Khayelitsha', '<p>Hi.</p>'),
  ],
  20: [
    _post(
      201,
      _kea,
      _ago(hours: 3),
      _speedUp,
      '<p>My program is about 5 times faster with 8 threads, but with 16 it slows down again. I only have 8 cores. Is that what we should expect, or is my cut-off wrong?</p><p>I measured each point five times and used the median.</p>',
      replies: 4,
    ),
    _post(
      202,
      _tom,
      _ago(hours: 20),
      'May we use the Stream API?',
      '<p>The brief says “fork and join” but parallel streams use the same pool.</p>',
      replies: 0,
    ),
    _post(
      203,
      _lindiwe,
      _ago(days: 2),
      'Correction to sample 3',
      '<p>The expected minimum for the third sample file is <strong>-61.4</strong>, not -64.1. The zip has been replaced.</p>',
      replies: 2,
    ),
    _post(
      204,
      _me,
      _ago(days: 4),
      'Report: how long is a figure?',
      '<p>Do graphs count towards the six pages?</p>',
      replies: 1,
    ),
    _post(
      205,
      _mia,
      _ago(days: 8),
      'Makefile on Windows',
      '<p>Has anyone got make running without WSL?</p>',
      replies: 3,
    ),
    _post(
      206,
      _naledi,
      _ago(days: 9),
      'Random seeds',
      '<p>Should every run use the same seed so that the timings are comparable?</p>',
      replies: 5,
    ),
  ],
  21: [
    _post(
      211,
      _ruan,
      _ago(days: 34),
      'Server is down',
      '<p>I cannot reach the department server from home.</p>',
      replies: 6,
    ),
  ],
  22: <Map<String, dynamic>>[],
  36: [
    _post(
      360,
      _yusuf,
      _ago(days: 1, hours: 4),
      'Is invokeAll enough for question 3?',
      '<p>It looks too easy.</p>',
      replies: 0,
    ),
  ],
  for (final (i, author) in [_tom, _mia, _amina, _kea, _ruan, _naledi].indexed)
    30 + i: [
      _post(
        300 + i,
        author,
        _ago(days: 96 - 7 * i),
        'Question 2',
        '<p>Where do I start?</p>',
      ),
    ],
};

Map<String, dynamic> _reply(
  int id,
  (String, int) author,
  int minutes,
  String html, {
  int parent = 201,
  bool deleted = false,
}) => _post(
  id,
  author,
  _ago(minutes: minutes),
  'Re: $_speedUp',
  html,
  thread: 201,
  parent: parent,
  deleted: deleted,
);

final _conversation = [
  _threads[20]!.first,
  _reply(
    220,
    _tom,
    165,
    '<p>Same here. It gets worse when I leave the browser open.</p>',
  ),
  _reply(221, _lindiwe, 150, longPost),
  _reply(
    222,
    _kea,
    120,
    '<p>Thank you, the curve has a clear dip around 600.</p>',
    parent: 221,
  ),
  _reply(
    223,
    _me,
    90,
    '<p>Mine dips at 450. Is it fine that we all get different numbers?</p>',
    parent: 222,
  ),
  _reply(
    224,
    _lindiwe,
    72,
    '<p>Yes. Different machines, different caches.</p>',
    parent: 223,
  ),
  _reply(225, _yusuf, 60, '', deleted: true),
  _reply(
    226,
    _mia,
    24,
    '<p>Is it all right to show both curves in one graph?</p>',
  ),
];

Map<String, dynamic> _group(
  int id,
  int category,
  String name,
  int members, {
  bool full = false,
  String about = '',
}) => {
  'GroupId': id,
  'GroupCategoryId': category,
  'GroupCategoryName': 'Groups',
  'Name': name,
  'Description': {'Text': about},
  'MemberCount': members,
  'IsFull': full,
};

final _mine = [
  _group(
    51,
    5,
    'Team Protea',
    4,
    about: 'You hand in one report for the whole team, so agree now on who does what.\n\nEach team meets its tutor every second week, on Tuesday or Wednesday afternoon. Bring a list of what was finished, what was not, and what you need help with. All four members must be there, and a member who misses two meetings without a reason is taken off the team and works alone.\n\nThe peer review at the end counts for a fifth of the mark. Keep notes during the semester, because nobody remembers in October what happened in August. If something goes wrong between you, speak to your tutor early. In the last week it is too late to move anybody.',
  ),
  _group(
    41,
    4,
    'Tutorial group 3',
    14,
    about: 'Thursdays at 14:00 in the Computer Science building, room 303.',
  ),
];
final _open = [
  _group(
    42,
    4,
    'Tutorial group 1',
    15,
    full: true,
    about: 'Tuesdays at 10:00.',
  ),
  _group(43, 4, 'Tutorial group 2', 11, about: 'Wednesdays at 12:00.'),
  _group(44, 4, 'Tutorial group 4', 14, about: 'Fridays at 09:00.'),
  for (var i = 1; i < 10; i++)
    _group(
      60 + i,
      6,
      'Practical slot $i',
      i == 2 ? 24 : 24 - 2 * i,
      full: i == 2,
    ),
  _group(81, 7, 'Study circle A', 3),
  _group(82, 7, 'Study circle B', 0),
];
final _categories = [
  {
    'GroupCategoryId': 4,
    'Name': 'Tutorial groups',
    'EnrollmentStyle': 3,
    'MaxUsersPerGroup': 15,
    'SelfEnrollmentExpiryDate': _in(6),
  },
  {'GroupCategoryId': 5, 'Name': 'Project teams', 'EnrollmentStyle': 0},
  // Amathuba doesn't say how many fit into these.
  {'GroupCategoryId': 6, 'Name': 'Practical slots', 'EnrollmentStyle': 4},
  {
    'GroupCategoryId': 7,
    'Name': 'Study circles',
    'EnrollmentStyle': 5,
    'MaxUsersPerGroup': 6,
  },
];

/// Answers as Amathuba would. [fail] names a part of the path to refuse.
class _Fixture {
  _Fixture({
    this.fail,
    this.empty = false,
    this.refuse = false,
    this.hold,
    this.holds = '',
    this.later = false,
  });

  final String? fail;
  final bool empty;
  bool refuse;

  /// Keeps back every answer whose path contains [holds] until it completes.
  Completer<void>? hold;
  final String holds;

  /// The last replies have not been written yet.
  bool later;
  final joined = <int>{};

  Future<http.Response> call(http.Request request) async {
    final path = request.url.path;
    if (path.contains(holds)) await hold?.future;
    int? id(String pattern) {
      final match = RegExp(pattern).firstMatch(path);
      return match == null ? null : int.parse(match[1]!);
    }

    if (fail case final part? when path.contains(part)) {
      return learningResponse({}, status: 500);
    }
    if (path.contains('/profile/user/')) return http.Response('', 404);
    if (path.endsWith('whoami')) return learningResponse({'Identifier': 42});
    if (path.endsWith('/forums/')) {
      return learningResponse(empty ? [] : _forums);
    }
    if (id(r'forums/(\d+)/topics/$') case final forum?) {
      return learningResponse(_topics[forum] ?? []);
    }
    if (id(r'topics/(\d+)/posts/$') case final topic?) {
      if (request.method == 'POST') {
        if (refuse) return learningResponse({}, status: 403);
        final body = jsonDecode(request.body) as Map;
        final parent = body['ParentPostId'] as int?;
        return learningResponse(
          _post(
            900,
            _me,
            _ago(),
            '${body['Subject']}',
            '<p>${(body['Message'] as Map)['Content']}</p>',
            thread: parent == null ? 900 : 201,
            parent: parent,
          ),
        );
      }
      return learningResponse(
        request.url.queryParameters['threadId'] != null
            ? _conversation.take(later ? 5 : _conversation.length).toList()
            : empty
            ? []
            : _threads[topic] ?? [],
      );
    }
    if (path.contains('/enrollments/')) {
      joined.add(id(r'groups/(\d+)/enrollments')!);
      return http.Response('', 200);
    }
    if (path.endsWith('/groups/')) {
      return learningResponse({
        'Objects': [
          if (!empty) ..._mine,
          for (final group in _open)
            if (joined.contains(group['GroupId']))
              {...group, 'MemberCount': (group['MemberCount'] as int) + 1},
        ],
        'Next': null,
      });
    }
    if (path.endsWith('selfEnrollmentAvailable')) {
      return learningResponse({
        'Objects': [
          for (final group in _open)
            if (!empty && !joined.contains(group['GroupId'])) group,
        ],
        'Next': null,
      });
    }
    if (path.endsWith('/groupcategories/')) {
      return learningResponse(empty ? [] : _categories);
    }
    return learningResponse(
      request.url.path == '/graphql'
          ? {
              'data': {
                'updateAlertsPage': {'next': null, 'alerts': []},
              },
            }
          : [],
    );
  }
}

/// Keeps photos out of the way without touching the disk.
class _NoPhotos extends Fake implements BaseCacheManager {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw Exception('no cache');
}

final _course = AmathubaCourse.fromJson({
  'organization': {
    'id': graphId(123),
    'homeUrl': courseHome(123),
    'name': 'CSC2002S 2026 | Computer Science 2002',
    'code': 'CSC2002S',
    'hasGradesEnabled': true,
    'isActive': true,
  },
});

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 24; i++) {
    await tester.pump(const Duration(milliseconds: 40));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 4)),
    );
  }
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

typedef _Page = Widget Function(AmathubaClient api);

Future<void> _show(
  WidgetTester tester,
  Brightness brightness,
  _Page page, {
  _Fixture? fixture,
  Size size = phone,
  double textScale = 1,
  EdgeInsets insets = const EdgeInsets.only(top: 36, bottom: 24),
  bool wait = true,

  /// When the student was here last, in hours ago. Null on a first visit.
  int? lastHere = 30,
}) async {
  // A page of the test before may still be there and remember something.
  await tester.pumpWidget(const SizedBox());
  final since = lastHere == null ? null : _ago(hours: lastHere);
  SharedPreferences.setMockInitialValues({
    'amathuba.account.v1': '42',
    if (since != null)
      'amathuba.topicsSeen.v2.42': jsonEncode({
        'courses': {'123': since},
      }),
  });
  final api = (await tester.runAsync(() async {
    await TopicsSeen.instance.forget();
    SharedPreferences.setMockInitialValues({
      'amathuba.account.v1': '42',
      if (since != null)
        'amathuba.topicsSeen.v2.42': jsonEncode({
          'courses': {'123': since},
        }),
    });
    await AmathubaAccount.instance.load();
    await TopicsSeen.instance.load();
    return learningClient(
      (fixture ?? _Fixture()).call,
      profileImageCache: _NoPhotos(),
    );
  }))!;
  await pumpGallery(
    tester,
    page(api),
    brightness: brightness,
    size: size,
    textScale: textScale,
    insets: insets,
    settle: false,
  );
  if (wait) await _settle(tester);
}

/// Scrolls the page itself, not a chip bar or a field inside it.
Future<void> _scroll(WidgetTester tester, double by) async {
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  await tester.dragFrom(size.center(Offset.zero), Offset(0, -by));
  await tester.pump(const Duration(milliseconds: 600));
  await _settle(tester);
}

/// Every phone and tablet, like [galleryDeviceTest], for pages that load.
void _devices(
  String name,
  _Page page, {
  Future<void> Function(WidgetTester tester, String device)? visit,
}) {
  for (final MapEntry(key: device, value: spec) in galleryDevices.entries) {
    galleryTest('$name on $device', (tester, brightness, look) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: spec.text > 1);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _show(
        tester,
        brightness,
        page,
        size: spec.size,
        insets: spec.insets,
        textScale: spec.text,
      );
      await visit?.call(tester, device);
      await shoot(tester, 'devices/$name-$device-$look');
      await _scroll(tester, spec.size.height * .6);
      await shoot(tester, 'devices/$name-$device-more-$look');
    });
  }
}

_Page _pane(int tab) =>
    (api) => AmathubaCoursePage(course: _course, client: api, initialTab: tab);

_Page _posts({int topic = 20, bool thread = false}) =>
    (api) => AmathubaDiscussionPostsPage(
      orgUnitId: orgUnit(123),
      forum: AmathubaDiscussion.fromJson(_forums[1], isTopic: false),
      topic: AmathubaDiscussion.fromJson(
        _topics[2]!.firstWhere((entry) => entry['TopicId'] == topic),
        isTopic: true,
      ),
      thread: thread
          ? AmathubaDiscussionPost.fromJson(_conversation.first)
          : null,
      client: api,
      courseSeed: _seed,
    );

Future<void> _tap(WidgetTester tester, Finder finder) async {
  // Clear of the header above and the dock or composer below.
  await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(finder);
  await _settle(tester);
}

void main() {
  setUpAll(loadGalleryFonts);

  galleryTest('discussions', (tester, brightness, look) async {
    await _show(tester, brightness, _pane(1));
    await shoot(tester, 'discussions-$look');
    await _scroll(tester, 560);
    await shoot(tester, 'discussions-more-$look');
    await _scroll(tester, 900);
    await shoot(tester, 'discussions-end-$look');
    await _show(tester, brightness, _pane(1), lastHere: null);
    await shoot(tester, 'discussions-first-$look');
    await _show(tester, brightness, _pane(1), lastHere: 0);
    await shoot(tester, 'discussions-seen-$look');
  });
  galleryTest('discussions in other states', (tester, brightness, look) async {
    final hold = Completer<void>();
    await _show(
      tester,
      brightness,
      _pane(1),
      fixture: _Fixture(hold: hold),
      wait: false,
    );
    await shoot(tester, 'discussions-loading-$look');
    hold.complete();
    await _settle(tester);
    for (final (state, fixture) in [
      ('empty', _Fixture(empty: true)),
      ('error', _Fixture(fail: '/forums/')),
      ('partial', _Fixture(fail: '/forums/2/topics/')),
      ('unread', _Fixture(fail: '/topics/20/posts/')),
    ]) {
      await _show(tester, brightness, _pane(1), fixture: fixture);
      await shoot(tester, 'discussions-$state-$look');
    }
  });
  _devices('discussions', _pane(1));

  // What a page looks like on the way from waiting to there.
  for (final (name, page, holds) in [
    ('discussions', _pane(1), ''),
    ('voices', _pane(1), '/posts/'),
    ('topic', _posts(), ''),
    ('thread', _posts(thread: true), ''),
    ('groups', _pane(2), ''),
  ]) {
    galleryTest('$name arriving', (tester, brightness, look) async {
      final hold = Completer<void>();
      await _show(
        tester,
        brightness,
        page,
        fixture: _Fixture(hold: hold, holds: holds),
      );
      await shoot(tester, 'arriving/$name-$look-waiting');
      hold.complete();
      // Every answer, before any time passes on the page.
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 4)),
        );
        await tester.pump(Duration.zero);
      }
      await shoot(tester, 'arriving/$name-$look-000');
      for (final at in ['100', '200', '300', '400']) {
        await tester.pump(const Duration(milliseconds: 100));
        await shoot(tester, 'arriving/$name-$look-$at');
      }
      await _settle(tester);
      await shoot(tester, 'arriving/$name-$look-there');
    });
  }

  galleryTest('a reply that comes later', (tester, brightness, look) async {
    final fixture = _Fixture(later: true);
    await _show(tester, brightness, _posts(thread: true), fixture: fixture);
    await _scroll(tester, 700);
    await shoot(tester, 'arriving/reply-$look-before');
    fixture.later = false;
    final refresh = tester
        .widget<RidgePage>(find.byType(RidgePage))
        .onRefresh!();
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 4)),
      );
      await tester.pump(Duration.zero);
    }
    await refresh;
    await shoot(tester, 'arriving/reply-$look-000');
    for (final at in ['100', '200', '300', '400']) {
      await tester.pump(const Duration(milliseconds: 100));
      await shoot(tester, 'arriving/reply-$look-$at');
    }
    await _settle(tester);
    await shoot(tester, 'arriving/reply-$look-there');
  });

  galleryTest('topic', (tester, brightness, look) async {
    await _show(tester, brightness, _posts());
    await shoot(tester, 'topic-$look');
    await _scroll(tester, 500);
    await shoot(tester, 'topic-more-$look');
  });
  galleryTest('writing a thread', (tester, brightness, look) async {
    final fixture = _Fixture();
    await _show(tester, brightness, _posts(), fixture: fixture);
    await _tap(tester, find.text('Start a discussion'));
    await shoot(tester, 'topic-blank-$look');
    final fields = find.byType(EditableText);
    final count = fields.evaluate().length;
    await tester.enterText(fields.at(count - 2), 'Which timer should we use?');
    await tester.enterText(
      fields.last,
      'nanoTime or currentTimeMillis? The slides use both.',
    );
    await _settle(tester);
    await shoot(tester, 'topic-writing-$look');
    fixture.hold = Completer<void>();
    await tester.tap(find.bySemanticsLabel('Post thread'));
    await _settle(tester);
    await shoot(tester, 'topic-sending-$look');
    fixture.hold!.complete();
    fixture.hold = null;
    await _settle(tester);
    await shoot(tester, 'topic-sent-$look');
  });
  galleryTest('topic in other states', (tester, brightness, look) async {
    final hold = Completer<void>();
    await _show(
      tester,
      brightness,
      _posts(),
      fixture: _Fixture(hold: hold),
      wait: false,
    );
    await shoot(tester, 'topic-loading-$look');
    hold.complete();
    await _settle(tester);
    await _show(tester, brightness, _posts(), fixture: _Fixture(empty: true));
    await shoot(tester, 'topic-empty-$look');
    await _show(tester, brightness, _posts(topic: 21));
    await shoot(tester, 'topic-locked-$look');
    await _show(
      tester,
      brightness,
      _posts(topic: 21),
      fixture: _Fixture(empty: true),
    );
    await shoot(tester, 'topic-locked-empty-$look');
    await _show(
      tester,
      brightness,
      _posts(),
      fixture: _Fixture(fail: '/posts/'),
    );
    await shoot(tester, 'topic-error-$look');
  });
  _devices(
    'topic',
    _posts(),
    visit: (tester, device) async {
      final size = tester.view.physicalSize / 2;
      if (size.width < 720 || size.height < 480) return;
      await _tap(tester, find.text(_speedUp));
    },
  );

  galleryTest('thread', (tester, brightness, look) async {
    await _show(tester, brightness, _posts(thread: true));
    await shoot(tester, 'thread-$look');
    await _scroll(tester, 480);
    await shoot(tester, 'thread-replies-$look');
    await _scroll(tester, 1400);
    await shoot(tester, 'thread-end-$look');
  });
  galleryTest('thread reply', (tester, brightness, look) async {
    final fixture = _Fixture(refuse: true);
    await _show(tester, brightness, _posts(thread: true), fixture: fixture);
    await _scroll(tester, 1500);
    await _tap(tester, find.text('Reply').last);
    await tester.enterText(
      find.byType(EditableText),
      'One graph with two lines worked for me.',
    );
    await _settle(tester);
    await shoot(tester, 'thread-writing-$look');
    await tester.tap(find.bySemanticsLabel('Post reply'));
    await _settle(tester);
    await shoot(tester, 'thread-failed-$look');
    fixture
      ..refuse = false
      ..hold = Completer<void>();
    await tester.tap(find.bySemanticsLabel('Post reply'));
    await _settle(tester);
    await shoot(tester, 'thread-sending-$look');
    fixture.hold!.complete();
    fixture.hold = null;
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 4)),
      );
      await tester.pump(const Duration(milliseconds: 90));
      await shoot(tester, 'moving/thread-$look-$i');
    }
    await _settle(tester);
    await shoot(tester, 'thread-sent-$look');
  });
  galleryTest('writing in little room', (tester, brightness, look) async {
    for (final (name, size, text, keyboard) in const [
      ('large-text', Size(390, 844), 1.5, 300.0),
      ('small', Size(320, 568), 1.0, 216.0),
      ('side', Size(844, 390), 1.0, 0.0),
    ]) {
      final insets = EdgeInsets.only(
        top: 24,
        bottom: keyboard == 0 ? 21 : keyboard,
      );
      await _show(
        tester,
        brightness,
        _posts(thread: true),
        size: size,
        textScale: text,
        insets: insets,
      );
      final reply = find.text('Reply');
      if (reply.evaluate().isNotEmpty) await tester.ensureVisible(reply.first);
      await tester.enterText(
        find.byType(EditableText),
        'One graph with two lines worked for me, and the tutor was fine with '
        'it as long as both have a label.',
      );
      await _settle(tester);
      await shoot(tester, 'writing-$name-$look');
    }
  });
  _devices('thread', _posts(thread: true));

  galleryTest('groups', (tester, brightness, look) async {
    await _show(tester, brightness, _pane(2));
    await shoot(tester, 'groups-$look');
    await _scroll(tester, 620);
    await shoot(tester, 'groups-more-$look');
    await _scroll(tester, 700);
    await shoot(tester, 'groups-end-$look');
    await _scroll(tester, 700);
    await shoot(tester, 'groups-last-$look');
  });
  galleryTest('groups in other states', (tester, brightness, look) async {
    final hold = Completer<void>();
    await _show(
      tester,
      brightness,
      _pane(2),
      fixture: _Fixture(hold: hold),
      wait: false,
    );
    await shoot(tester, 'groups-loading-$look');
    hold.complete();
    await _settle(tester);
    for (final (state, fixture) in [
      ('empty', _Fixture(empty: true)),
      ('error', _Fixture(fail: '/groups/')),
      ('partial', _Fixture(fail: 'selfEnrollmentAvailable')),
    ]) {
      await _show(tester, brightness, _pane(2), fixture: fixture);
      await shoot(tester, 'groups-$state-$look');
    }
  });
  _devices('groups', _pane(2));
  galleryTest('joining a group', (tester, brightness, look) async {
    await _show(tester, brightness, _pane(2));
    // The student's own groups come first.
    final list = find.descendant(
      of: find.byType(AmathubaGroupsPane),
      matching: find.byType(ListView),
    );
    for (var i = 0; i < 9 && find.text('Join').evaluate().isEmpty; i++) {
      await tester.drag(list.last, const Offset(0, -240));
      await tester.pump();
    }
    await tester.ensureVisible(find.text('Join').first);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Join').first);
    await shoot(tester, 'groups-join-$look');
    await _tap(tester, find.text('Join group'));
    await shoot(tester, 'groups-joined-$look');
  });
  // As many jackets as members, and bare chairs only for free places.
  galleryTest('tables of groups', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final (i, (many, places)) in const <(int?, int?)>[
                (1, 6),
                (1, null),
                (2, 2),
                (3, 6),
                (4, 4),
                (5, 8),
                (6, null),
                (7, 8),
                (8, 8),
                (12, 15),
                (40, null),
                (null, null),
              ].indexed)
                SizedBox(
                  width: 372,
                  child: RidgeCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GroupTable(
                          room: GroupRoom.values[i % 4],
                          members: many,
                          places: places,
                          pigment: context.rc
                              .paint(
                                RidgeHue.values[i % RidgeHue.values.length],
                              )
                              .solid,
                        ),
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            '$many of $places',
                            style: context.type.heading,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      brightness: brightness,
      size: const Size(1150, 830),
      insets: EdgeInsets.zero,
    );
    await shoot(tester, 'groups-tables-$look');
  });
}
