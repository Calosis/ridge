import 'dart:async';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/course_tools_api.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/features/amathuba/amathuba_groups_pane.dart';
import 'package:ridge/features/amathuba/assignments/amathuba_assignment_page.dart';
import 'package:ridge/features/amathuba/discussions/amathuba_discussion_posts_page.dart';
import 'package:ridge/features/amathuba/courses/amathuba_course_page.dart';

import '../support/amathuba_fixtures.dart';
import '../support/lecturer_texts.dart';
import 'gallery.dart';

const _seed = 'CSC2002S';

/// Invented people and work, dated around now so that countdowns read well.
final _today = DateTime.now().toUtc().add(const Duration(hours: 2));

/// [hour] is campus time.
String _day(int days, [int hour = 21, int minute = 59]) => DateTime.utc(
  _today.year,
  _today.month,
  _today.day + days,
  hour - 2,
  minute,
).toIso8601String();

String _ago({int days = 0, int hours = 0, int minutes = 0}) => DateTime.now()
    .toUtc()
    .subtract(Duration(days: days, hours: hours, minutes: minutes))
    .toIso8601String();

Map<String, dynamic> _folder(
  int id,
  String name, {
  String? due,
  String? start,
  String? close,
  String html = '',
  List<Map<String, dynamic>> files = const [],
  num? outOf,
  bool group = false,
}) => {
  'Id': id,
  'Name': name,
  'DueDate': due,
  'DropboxType': group ? 1 : 2,
  'Availability': {'StartDate': start, 'EndDate': close},
  'CustomInstructions': {'Html': html},
  'Assessment': {'ScoreDenominator': outOf},
  'Attachments': files,
};

Map<String, dynamic> _file(int id, String name, int size) => {
  'FileId': id,
  'FileName': name,
  'Size': size,
};

Map<String, dynamic> _record({
  int status = 1,
  num? score,
  String feedback = '',
  List<Map<String, dynamic>> submissions = const [],
  List<Map<String, dynamic>> files = const [],
}) => {
  'Entity': {'EntityId': 42, 'EntityType': 'User'},
  'Status': status,
  'Feedback': {
    'Score': score,
    'Feedback': {'Html': feedback},
    'Files': files,
  },
  'Submissions': submissions,
};

final _folders = [
  _folder(
    1,
    'Assignment 2: Parallel terrain search',
    start: _day(-12, 8, 0),
    due: _day(1, 23, 59),
    close: _day(4, 23, 59),
    html: longBrief,
    outOf: 40,
    files: [
      _file(11, 'Assignment 2 brief.pdf', 412 * 1024),
      _file(12, 'terrain-samples.zip', 7864320),
      _file(13, 'Timing template.xlsx', 38 * 1024),
    ],
  ),
  _folder(2, 'Tutorial 7: Fork and join', due: _day(3, 17, 0), outOf: 10),
  _folder(
    3,
    'Reflection: working in pairs',
    due: _day(-1, 12, 0),
    close: _day(2, 23, 59),
  ),
  _folder(
    4,
    'Group project: scheduling a busy kitchen',
    due: _day(19, 23, 59),
    start: _day(9, 8, 0),
    group: true,
    outOf: 60,
  ),
  _folder(5, 'Practice hand-in (optional)'),
  _folder(
    6,
    'Assignment 1: Cellular automata',
    start: _day(-52, 8, 0),
    due: _day(-31, 23, 59),
    close: _day(-28, 23, 59),
    outOf: 40,
    html: '<p>Parallelise the simulation from the lecture and report the speed-up on your own machine and on the department server.</p>',
    files: [_file(61, 'Assignment 1 brief.pdf', 288 * 1024)],
  ),
  _folder(7, 'Tutorial 6: Memory models', due: _day(-9, 17, 0), outOf: 10),
  _folder(8, 'Tutorial 5: Locks', due: _day(-16, 17, 0), outOf: 10),
  _folder(9, 'Tutorial 4: Amdahl’s law', due: _day(-23, 17, 0), outOf: 10),
  _folder(
    10,
    'Tutorial 3: Threads',
    due: _day(-30, 17, 0),
    close: _day(-30, 17, 0),
    outOf: 10,
  ),
];

Map<String, dynamic> _handedIn(int id, int days, String file, int size) => {
  'Id': id,
  'SubmissionDate': _day(days, 21, 14),
  'SubmittedBy': {'DisplayName': 'Thandi Example'},
  'Files': [_file(id + 1, file, size)],
};

final _records = <int, List<Map<String, dynamic>>>{
  6: [
    _record(
      status: 3,
      score: 34,
      feedback: longFeedback,
      submissions: [
        {
          ..._handedIn(70, -32, 'XMPTHA001_automata.zip', 1258291),
          'Comment': {'Text': 'The report is in the docs folder.'},
        },
      ],
      files: [_file(75, 'Marked rubric.pdf', 96 * 1024)],
    ),
  ],
  7: [
    _record(submissions: [_handedIn(80, -10, 'tut6.pdf', 220 * 1024)]),
  ],
  8: [
    _record(
      score: 9,
      status: 3,
      submissions: [_handedIn(82, -17, 'tut5.pdf', 220 * 1024)],
    ),
  ],
  9: [
    _record(
      score: 7.5,
      status: 3,
      submissions: [_handedIn(84, -23, 'tut4.pdf', 220 * 1024)],
    ),
  ],
};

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
  _place('ForumId', 3, 'Social'),
];

final _topics = {
  1: [
    _place(
      'TopicId',
      10,
      'Lectures',
      about: '<p>Anything about the slides, the examples or the readings.</p>',
    ),
    _place('TopicId', 11, 'Tutorials and practicals'),
  ],
  2: [
    _place(
      'TopicId',
      20,
      'Assignment 2: Parallel terrain search',
      about: '<p>Questions about the brief, the samples and the report.</p>',
      end: _day(4, 23, 59),
    ),
    _place('TopicId', 21, 'Assignment 1: Cellular automata', locked: true),
    _place('TopicId', 22, 'Group project planning', group: true),
  ],
  3: [_place('TopicId', 30, 'Introduce yourself')],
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
};

const _naledi = ('Naledi Sample', 501);
const _ruan = ('Ruan Placeholder', 502);
const _amina = ('Amina Specimen', 503);
const _kea = ('Keabetswe Example', 504);
const _tom = ('Tom van Sample', 505);
const _lindiwe = ('Dr Lindiwe Fictional', 506);
const _yusuf = ('Yusuf Placeholder', 507);
const _mia = ('Mia Specimen', 508);
const _speedUp = 'Speed-up gets worse after 8 threads';

final _threads = {
  10: [
    _post(
      101,
      _naledi,
      _ago(hours: 26),
      'Is the happens-before example on the test?',
      '<p>The one with two volatile flags from Tuesday.</p>',
    ),
    _post(
      102,
      _ruan,
      _ago(days: 9),
      'Recording for week 9',
      '<p>The link stops after ten minutes for me.</p>',
    ),
  ],
  11: [
    _post(
      111,
      _amina,
      _ago(days: 12),
      'Swap tutorial slot?',
      '<p>I have a clash on Thursdays.</p>',
    ),
  ],
  20: [
    _post(
      201,
      _kea,
      _ago(hours: 3),
      _speedUp,
      '<p>My program is about 5 times faster with 8 threads, but with 16 it slows down again. I only have 8 cores. Is that what we should expect, or is my cut-off wrong?</p><p>I measured each point five times and used the median.</p>',
    ),
    _post(
      202,
      _tom,
      _ago(hours: 20),
      'May we use the Stream API?',
      '<p>The brief says “fork and join” but parallel streams use the same pool.</p>',
    ),
    _post(
      203,
      _lindiwe,
      _ago(days: 2),
      'Correction to sample 3',
      '<p>The expected minimum for the third sample file is <strong>-61.4</strong>, not -64.1. The zip has been replaced.</p>',
    ),
    _post(
      204,
      _yusuf,
      _ago(days: 4),
      'Report: how long is a figure?',
      '<p>Do graphs count towards the six pages?</p>',
    ),
    _post(
      205,
      _mia,
      _ago(days: 8),
      'Makefile on Windows',
      '<p>Has anyone got make running without WSL?</p>',
    ),
    _post(
      206,
      _naledi,
      _ago(days: 9),
      'Random seeds',
      '<p>Should every run use the same seed so that the timings are comparable?</p>',
    ),
  ],
  21: [
    _post(
      211,
      _ruan,
      _ago(days: 34),
      'Server is down',
      '<p>I cannot reach the department server from home.</p>',
    ),
  ],
  22: <Map<String, dynamic>>[],
  30: [
    _post(
      301,
      _naledi,
      _ago(days: 60),
      'Hello from Khayelitsha',
      '<p>Second year, computer science and maths.</p>',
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
    _amina,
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
    41,
    4,
    'Tutorial group 3',
    14,
    about: 'Thursdays at 14:00 in the Computer Science building, room 303.',
  ),
  _group(
    51,
    5,
    'Team Protea',
    4,
    about: 'You hand in one report for the whole team, so agree now on who does what.\n\nEach team meets its tutor every second week, on Tuesday or Wednesday afternoon. Bring a list of what was finished, what was not, and what you need help with. All four members must be there, and a member who misses two meetings without a reason is taken off the team and works alone.\n\nThe peer review at the end counts for a fifth of the mark. Keep notes during the semester, because nobody remembers in October what happened in August. If something goes wrong between you, speak to your tutor early. In the last week it is too late to move anybody.',
  ),
];
final _open = [
  _group(
    42,
    4,
    'Tutorial group 1',
    18,
    full: true,
    about: 'Tuesdays at 10:00.',
  ),
  _group(43, 4, 'Tutorial group 2', 11, about: 'Wednesdays at 12:00.'),
  _group(44, 4, 'Tutorial group 4', 9, about: 'Fridays at 09:00.'),
  for (var i = 1; i < 10; i++)
    _group(
      60 + i,
      6,
      'Practical slot $i',
      i == 2 ? 24 : 24 - 2 * i,
      full: i == 2,
    ),
];
final _categories = [
  {
    'GroupCategoryId': 4,
    'Name': 'Tutorial groups',
    'EnrollmentStyle': 3,
    'SelfEnrollmentExpiryDate': _day(6, 17, 0),
  },
  {'GroupCategoryId': 5, 'Name': 'Project teams', 'EnrollmentStyle': 0},
  {'GroupCategoryId': 6, 'Name': 'Practical slots', 'EnrollmentStyle': 3},
];

/// Answers as Amathuba would. [fail] names a part of the path to refuse.
class _Fixture {
  _Fixture({
    this.fail,
    this.empty = false,
    this.refusePosts = false,
    this.hold,
  });

  final String? fail;
  final bool empty;
  bool refusePosts;
  final Completer<void>? hold;
  final joined = <int>{};

  Future<http.Response> call(http.Request request) async {
    await hold?.future;
    final path = request.url.path;
    int? id(String pattern) {
      final match = RegExp(pattern).firstMatch(path);
      return match == null ? null : int.parse(match[1]!);
    }

    if (fail case final part? when path.contains(part)) {
      return learningResponse({}, status: 500);
    }
    if (path.contains('/profile/user/')) return http.Response('', 404);
    if (path.endsWith('whoami')) return learningResponse({'Identifier': 42});
    if (path.endsWith('/dropbox/folders/')) {
      return learningResponse(empty ? [] : _folders);
    }
    if (id(r'folders/(\d+)/submissions') case final folder?) {
      return learningResponse(_records[folder] ?? []);
    }
    if (path.endsWith('/forums/')) {
      return learningResponse(empty ? [] : _forums);
    }
    if (id(r'forums/(\d+)/topics/$') case final forum?) {
      return learningResponse(_topics[forum] ?? []);
    }
    if (id(r'topics/(\d+)/posts/$') case final topic?) {
      if (request.method == 'POST') {
        return refusePosts
            ? learningResponse({}, status: 403)
            : learningResponse({
                ..._reply(
                  900,
                  ('Thandi Example', 42),
                  0,
                  '<p>One graph with two lines worked for me.</p>',
                  parent: 226,
                ),
                'RequiresApproval': true,
              });
      }
      return learningResponse(
        request.url.queryParameters['threadId'] != null
            ? _conversation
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
            if (joined.contains(group['GroupId'])) group,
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
    if (request.url.path == '/graphql') {
      return learningResponse({
        'data': {
          'updateAlertsPage': {
            'next': null,
            'alerts': [
              for (final (index, (message, hours)) in const [
                ('Marks released: Tutorial 4: Amdahl’s law', 5),
                ('Week 13 slides are up', 28),
                ('Thursday’s lecture moves to the big theatre', 51),
                ('New sample files for assignment 2', 75),
              ].indexed)
                {
                  'id': '$index',
                  'message': message,
                  'date': _ago(hours: hours),
                  'organization': {
                    'id': graphId(123),
                    'name': 'CSC2002S 2026 | Computer Science 2002',
                  },
                },
            ],
          },
        },
      });
    }
    return learningResponse([]);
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
}) async {
  final api = (await tester.runAsync(
    () => learningClient(
      (fixture ?? _Fixture()).call,
      profileImageCache: _NoPhotos(),
    ),
  ))!;
  await tester.pumpWidget(const SizedBox());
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
    });
  }
}

_Page _pane(int tab) =>
    (api) => AmathubaCoursePage(course: _course, client: api, initialTab: tab);

_Page _assignment(int id) =>
    (api) => AmathubaAssignmentPage(
      orgUnitId: orgUnit(123),
      assignment: AmathubaAssignment.fromJson(
        _folders.firstWhere((folder) => folder['Id'] == id),
      ),
      client: api,
      courseSeed: _seed,
    );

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

  for (final (index, name) in const [
    'assignments',
    'discussions',
    'groups',
  ].indexed) {
    galleryTest(name, (tester, brightness, look) async {
      await _show(tester, brightness, _pane(index));
      await shoot(tester, '$name-$look');
      await _scroll(tester, 560);
      await shoot(tester, '$name-more-$look');
      await _scroll(tester, 900);
      await shoot(tester, '$name-end-$look');
    });
    galleryTest('$name in other states', (tester, brightness, look) async {
      final hold = Completer<void>();
      await _show(
        tester,
        brightness,
        _pane(index),
        fixture: _Fixture(hold: hold),
        wait: false,
      );
      await shoot(tester, '$name-loading-$look');
      hold.complete();
      await _settle(tester);

      for (final (state, fixture) in [
        ('empty', _Fixture(empty: true)),
        (
          'error',
          _Fixture(
            fail: const ['/dropbox/folders/', '/forums/', '/groups/'][index],
          ),
        ),
        (
          'partial',
          _Fixture(
            fail: const [
              '/2/submissions',
              '/forums/2/topics/',
              'selfEnrollmentAvailable',
            ][index],
          ),
        ),
      ]) {
        await _show(tester, brightness, _pane(index), fixture: fixture);
        await shoot(tester, '$name-$state-$look');
      }
    });
    galleryTest('$name in large text', (tester, brightness, look) async {
      await _show(
        tester,
        brightness,
        _pane(index),
        size: smallPhone,
        textScale: 1.5,
      );
      await shoot(tester, '$name-small-$look');
      await _scroll(tester, 420);
      await shoot(tester, '$name-small-more-$look');
      await _scroll(tester, 420);
      await shoot(tester, '$name-small-end-$look');
    });
  }
  _devices(
    'assignments',
    _pane(0),
    visit: (tester, device) async {
      final size = tester.view.physicalSize / 2;
      if (size.width < 720 || size.height < 480) return;
      await _tap(tester, find.text('Assignment 2: Parallel terrain search'));
    },
  );
  _devices('discussions', _pane(1));
  _devices('groups', _pane(2));

  for (final (id, name) in const [
    (1, 'due'),
    (3, 'late'),
    (4, 'later'),
    (6, 'marked'),
    (7, 'submitted'),
    (10, 'past'),
  ]) {
    galleryTest('assignment $name', (tester, brightness, look) async {
      await _show(tester, brightness, _assignment(id));
      await shoot(tester, 'assignment-$name-$look');
      if (id != 1 && id != 6) return;
      await _scroll(tester, 620);
      await shoot(tester, 'assignment-$name-more-$look');
    });
  }
  galleryTest('assignment without its status', (
    tester,
    brightness,
    look,
  ) async {
    await _show(
      tester,
      brightness,
      _assignment(1),
      fixture: _Fixture(fail: '/1/submissions'),
    );
    await shoot(tester, 'assignment-unknown-$look');
  });
  _devices('assignment', _assignment(1));
  _devices('assignment-marked', _assignment(6));

  galleryTest('topic', (tester, brightness, look) async {
    await _show(tester, brightness, _posts());
    await shoot(tester, 'topic-$look');
    await _tap(tester, find.text('Start a discussion'));
    final fields = find.byType(EditableText);
    final count = fields.evaluate().length;
    await tester.enterText(fields.at(count - 2), 'Which timer should we use?');
    await tester.enterText(
      fields.last,
      'nanoTime or currentTimeMillis? The slides use both.',
    );
    await _settle(tester);
    await shoot(tester, 'topic-writing-$look');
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
    await _scroll(tester, 900);
    await shoot(tester, 'thread-end-$look');
  });
  galleryTest('thread reply', (tester, brightness, look) async {
    final fixture = _Fixture(refusePosts: true);
    await _show(tester, brightness, _posts(thread: true), fixture: fixture);
    await _scroll(tester, 1500);
    await _tap(tester, find.text('Reply').last);
    await tester.enterText(
      find.byType(EditableText),
      'One graph with two lines worked for me.',
    );
    await _settle(tester);
    await shoot(tester, 'thread-writing-$look');
    await _tap(tester, find.bySemanticsLabel('Post reply'));
    await shoot(tester, 'thread-failed-$look');
    fixture.refusePosts = false;
    await _tap(tester, find.bySemanticsLabel('Post reply'));
    await shoot(tester, 'thread-sent-$look');
  });
  _devices('thread', _posts(thread: true));
  galleryTest('replying on a phone on its side', (
    tester,
    brightness,
    look,
  ) async {
    final spec = galleryDevices['phone-side']!;
    await _show(
      tester,
      brightness,
      _posts(thread: true),
      size: spec.size,
      insets: spec.insets,
    );
    await tester.showKeyboard(find.byType(EditableText));
    tester.view.viewInsets = const FakeViewPadding(bottom: 200 * 2);
    await tester.enterText(
      find.byType(EditableText),
      'One graph with two lines worked for me. I labelled each line at its '
      'end instead of using a legend, and kept the axes from zero.',
    );
    await _settle(tester);
    expect(
      tester.getRect(find.byType(EditableText)).bottom,
      lessThan(spec.size.height - 200),
    );
    await shoot(tester, 'thread-side-writing-$look');
  });

  galleryTest('joining a group', (tester, brightness, look) async {
    await _show(tester, brightness, _pane(2));
    // The student's own groups come first.
    final list = find.descendant(
      of: find.byType(AmathubaGroupsPane),
      matching: find.byType(ListView),
    );
    for (var i = 0; i < 6 && find.text('Join').evaluate().isEmpty; i++) {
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
}
