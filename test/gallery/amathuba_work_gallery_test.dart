import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/course_tools_api.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/campus/subjects.dart';
import 'package:ridge/features/amathuba/amathuba_work_page.dart';
import 'package:ridge/features/amathuba/assignments/amathuba_assignment_page.dart';
import 'package:ridge/features/amathuba/assignments/amathuba_assignments_pane.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/scene_light.dart';
import 'package:ridge/ui/landscape/work/work_desk.dart';

import '../support/amathuba_fixtures.dart';
import '../support/lecturer_texts.dart';
import 'gallery.dart';

/// Always the same evening of a made-up term: Tuesday 20 October 2026, 18:40.
final _now = DateTime.utc(2026, 10, 20, 18, 40);

/// [days] from [_now], at [hour] campus time.
String _day(int days, [int hour = 23, int minute = 59]) =>
    DateTime.utc(2026, 10, 20 + days, hour - 2, minute).toIso8601String();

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

final _folders = [
  _folder(
    1,
    'Assignment 2: Parallel terrain search',
    start: _day(-12, 8, 0),
    due: _day(1),
    close: _day(4),
    html: longBrief,
    outOf: 40,
    files: [
      _file(11, 'Assignment 2 brief.pdf', 412 * 1024),
      _file(12, 'terrain-samples.zip', 7864320),
    ],
  ),
  _folder(2, 'Tutorial 7: Fork and join', due: _day(3, 17, 0), outOf: 10),
  _folder(
    3,
    'Reflection: working in pairs',
    due: _day(-1, 12, 0),
    close: _day(2),
  ),
  _folder(
    4,
    'Group project: scheduling a busy kitchen',
    due: _day(19),
    start: _day(9, 8, 0),
    group: true,
    outOf: 60,
  ),
  _folder(5, 'Practice hand-in (optional)'),
  _folder(
    6,
    'Assignment 1: Cellular automata',
    start: _day(-52, 8, 0),
    due: _day(-31),
    close: _day(-28),
    outOf: 40,
    html: '<p>Parallelise the simulation from the lecture.</p>',
    files: [_file(61, 'Assignment 1 brief.pdf', 288 * 1024)],
  ),
  _folder(7, 'Tutorial 6: Memory models', due: _day(-9, 17, 0), outOf: 10),
  _folder(8, 'Tutorial 5: Locks', due: _day(-16, 17, 0), outOf: 10),
  _folder(
    10,
    'Tutorial 3: Threads',
    due: _day(-30, 17, 0),
    close: _day(-30, 17, 0),
    outOf: 10,
  ),
];

Map<String, dynamic> _record({
  num? score,
  String feedback = '',
  String? completed,
  List<Map<String, dynamic>> submissions = const [],
  List<Map<String, dynamic>> files = const [],
}) => {
  'Entity': {'EntityId': 42, 'EntityType': 'User'},
  'Status': score == null ? 1 : 3,
  'CompletionDate': completed,
  'Feedback': {
    'Score': score,
    'Feedback': {'Html': feedback},
    'Files': files,
  },
  'Submissions': submissions,
};

Map<String, dynamic> _handedIn(int id, String date, List<String> files) => {
  'Id': id,
  'SubmissionDate': date,
  'SubmittedBy': {'DisplayName': 'Thandi Example'},
  'Files': [
    for (final (i, name) in files.indexed)
      _file(id * 10 + i, name, 1258291 + i * 40000),
  ],
};

final _marked = _record(
  score: 34,
  feedback: longFeedback,
  submissions: [
    {
      ..._handedIn(70, _day(-32, 21, 14), ['XMPTHA001_automata.zip']),
      'Comment': {'Text': 'The report is in the docs folder.'},
    },
  ],
  files: [_file(75, 'Marked rubric.pdf', 96 * 1024)],
);

Map<int, List<Map<String, dynamic>>> _records() => {
  6: [_marked],
  7: [
    _record(
      submissions: [
        _handedIn(80, _day(-10, 21, 14), ['tut6.pdf']),
      ],
    ),
  ],
  8: [
    _record(
      score: 4,
      submissions: [
        _handedIn(82, _day(-17, 21, 14), ['tut5.pdf']),
      ],
    ),
  ],
};

const _courses = {
  1: 'CSC2002S 2026 | Computer Science 2002',
  2: 'STA2004F 2026 | Statistical Theory and Inference',
  3: 'MAM2010F 2026 | Mathematics 2010',
  4: 'PHI2043S 2026 | Business Ethics',
  5: 'EGS2015S 2026 | Society and Space',
};

Map<String, dynamic> _activity(
  int id,
  String name,
  int course,
  String? due, {
  bool completed = false,
}) => {
  'id': '$id',
  'dueDate': due,
  'completed': completed,
  'source': {
    'name': name,
    'url': 'https://amathuba.uct.ac.za/d2l/le/activities/$id',
    'organization': {'id': graphId(course), 'name': _courses[course]},
  },
};

final _work = [
  _activity(1, 'Assignment 2: Parallel terrain search', 1, _day(1)),
  _activity(2, 'Problem set 6: Estimators', 2, _day(1)),
  _activity(3, 'Reading response 4', 4, _day(0, 23, 0)),
  _activity(4, 'Tutorial 7: Fork and join', 1, _day(3, 17, 0)),
  _activity(5, 'Quiz 5: Multiple integrals', 3, _day(3, 20, 0)),
  _activity(6, 'Field report: Woodstock and Salt River', 5, _day(6, 12, 0)),
  _activity(7, 'Group project: scheduling a busy kitchen', 1, _day(19)),
  _activity(8, 'Essay: who is a stakeholder?', 4, _day(23, 17, 0)),
  _activity(9, 'Reflection: working in pairs', 1, _day(-1, 12, 0)),
  _activity(10, 'Problem set 5: Likelihood', 2, _day(-4, 17, 0)),
  _activity(11, 'Practice quiz (optional)', 3, null),
  _activity(
    12,
    'Tutorial 6: Memory models',
    1,
    _day(-9, 17, 0),
    completed: true,
  ),
  _activity(13, 'Quiz 4: Line integrals', 3, _day(-6, 20, 0), completed: true),
];

/// Answers as Amathuba would. [fail] names a part of the path to refuse.
class _Fixture {
  _Fixture({
    this.fail,
    this.status = 500,
    List<Map<String, dynamic>>? folders,
    List<Map<String, dynamic>>? work,
    Map<int, List<Map<String, dynamic>>>? records,
    this.hold,
  }) : folders = folders ?? _folders,
       work = work ?? _work,
       records = records ?? _records();

  final String? fail;
  final int status;
  final List<Map<String, dynamic>> folders, work;
  final Map<int, List<Map<String, dynamic>>> records;
  final Completer<void>? hold;

  Future<http.Response> call(http.Request request) async {
    await hold?.future;
    final path = request.url.path;
    if (fail case final part? when path.contains(part)) {
      return learningResponse({}, status: status);
    }
    if (path.endsWith('whoami')) return learningResponse({'Identifier': 42});
    if (path.endsWith('/dropbox/folders/')) return learningResponse(folders);
    if (RegExp(r'folders/(\d+)/submissions').firstMatch(path)
        case final match?) {
      return learningResponse(records[int.parse(match[1]!)] ?? []);
    }
    return learningResponse([]);
  }
}

typedef _Page = Widget Function(AmathubaClient api);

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

Future<void> _show(
  WidgetTester tester,
  Brightness brightness,
  _Page page, {
  _Fixture? fixture,
  Size size = phone,
  double textScale = 1,
  EdgeInsets insets = const EdgeInsets.only(top: 36, bottom: 24),
  bool still = false,
  bool wait = true,
}) async {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: still);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final api = (await tester.runAsync(
    () => learningClient((fixture ?? _Fixture()).call),
  ))!;
  final clock = CampusClock()
    ..didChangeAppLifecycleState(AppLifecycleState.paused)
    ..value = _now;
  addTearDown(clock.dispose);
  await tester.pumpWidget(const SizedBox());
  await pumpGallery(
    tester,
    page(api),
    brightness: brightness,
    size: size,
    textScale: textScale,
    insets: insets,
    settle: false,
    builder: (context, child) => ClockScope(clock: clock, child: child!),
  );
  if (wait) await _settle(tester);
}

Future<void> _scroll(WidgetTester tester, double by) async {
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  await tester.dragFrom(size.center(Offset.zero), Offset(0, -by));
  await tester.pump(const Duration(milliseconds: 600));
  await _settle(tester);
}

/// [body] on every phone and tablet.
void _devices(
  String name,
  _Page page, {
  Future<void> Function(WidgetTester tester, Size size)? visit,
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
        still: spec.text > 1,
      );
      await visit?.call(tester, spec.size);
      await shoot(tester, 'devices/$name-$device-$look');
      await _scroll(tester, spec.size.height * .7);
      await shoot(tester, 'devices/$name-$device-more-$look');
    });
  }
}

_Page _assignment(int id, {List<Map<String, dynamic>>? folders}) =>
    (api) => AmathubaAssignmentPage(
      orgUnitId: orgUnit(1),
      assignment: AmathubaAssignment.fromJson(
        (folders ?? _folders).firstWhere((folder) => folder['Id'] == id),
      ),
      client: api,
      courseSeed: 'CSC2002S',
    );

/// The list as it stands in a course, under a header in its pigment.
Widget _pane(AmathubaClient api) => Builder(
  builder: (context) => Scaffold(
    backgroundColor: context.rc.canvas,
    body: SafeArea(
      child: AmathubaAssignmentsPane(
        orgUnitId: orgUnit(1),
        client: api,
        courseSeed: 'CSC2002S',
      ),
    ),
  ),
);

_Page _all([AmathubaWorkFilter filter = AmathubaWorkFilter.toDo]) =>
    (api) => AmathubaWorkPage(
      client: api,
      pendingItems: null,
      initialItems: [for (final item in _work) AmathubaActivity.fromJson(item)],
      initialFilter: filter,
    );

Future<List<AmathubaActivity>> _failing() => Future.delayed(
  const Duration(milliseconds: 20),
  () => throw const AmathubaException('No answer'),
);

void main() {
  setUpAll(loadGalleryFonts);

  galleryTest('every state of the desk', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      brightness: brightness,
      size: const Size(840, 1300),
      Builder(
        builder: (context) => Scaffold(
          body: Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              for (final (i, (sheet, code, hour)) in const [
                (WorkSheet.open, 'CSC2002S', 23),
                (WorkSheet.given, 'STA2004F', 17),
                (WorkSheet.marked, 'MAM2010F', 12),
                (WorkSheet.shut, 'PHI2043S', 9),
                (WorkSheet.still, 'EGS2015S', 18),
                (WorkSheet.clear, 'CEM1000W', 15),
              ].indexed)
                for (final size in const [Size(412, 200), Size(372, 180)])
                  SizedBox.fromSize(
                    size: size,
                    child: CustomPaint(
                      key: ValueKey((i, size)),
                      painter: WorkDeskPainter(
                        wall: context.rc.coursePaint(code).solid,
                        outdoors: SceneLight.at(
                          DateTime.utc(2026, 10, 20, hour, 40),
                          brightness,
                        ),
                        dark: context.isNight,
                        sheet: sheet,
                        scale: size.width / 412,
                        frame: (subject: Subject.of(code)!, variant: 0),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
    await shoot(tester, 'desk-$look');
  });

  for (final (id, name) in const [
    (1, 'due'),
    (3, 'late'),
    (4, 'later'),
    (5, 'undated'),
    (6, 'marked'),
    (7, 'submitted'),
    (8, 'marked-low'),
    (10, 'past'),
  ]) {
    galleryTest('assignment $name', (tester, brightness, look) async {
      await _show(tester, brightness, _assignment(id));
      await shoot(tester, 'one-$name-$look');
      if (id != 1 && id != 6) return;
      await _scroll(tester, 520);
      await shoot(tester, 'one-$name-more-$look');
    });
  }

  galleryTest('assignment in other states', (tester, brightness, look) async {
    final hold = Completer<void>();
    await _show(
      tester,
      brightness,
      _assignment(1),
      fixture: _Fixture(hold: hold),
      wait: false,
    );
    await shoot(tester, 'one-loading-$look');
    hold.complete();
    await _settle(tester);
    await _show(
      tester,
      brightness,
      _assignment(1),
      fixture: _Fixture(fail: '/1/submissions'),
    );
    await shoot(tester, 'one-failed-$look');
    await _show(
      tester,
      brightness,
      _assignment(1),
      fixture: _Fixture(fail: '/1/submissions', status: 403),
    );
    await shoot(tester, 'one-refused-$look');
  });

  galleryTest('the moment Amathuba has it', (tester, brightness, look) async {
    final records = _records();
    await _show(
      tester,
      brightness,
      _assignment(1),
      fixture: _Fixture(records: records),
    );
    await shoot(tester, 'moment-0-$look');
    // As when the student comes back from Amathuba's own page.
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => const Scaffold(),
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
        ),
      ),
    );
    await _settle(tester);
    records[1] = [
      _record(
        submissions: [
          _handedIn(90, _day(0, 18, 39), ['XMPTHA001_A2.zip', 'Report.pdf']),
        ],
      ),
    ];
    navigator.pop();
    // Amathuba answers in its own time, and only then the sheet moves.
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      if (find.text('Handed in').evaluate().isNotEmpty) break;
    }
    expect(find.text('Handed in'), findsOneWidget);
    for (final step in const [1, 2, 3]) {
      await tester.pump(const Duration(milliseconds: 330));
      await shoot(tester, 'moment-$step-$look');
    }
    await _settle(tester);
    await shoot(tester, 'moment-4-$look');
  });

  _devices('one', _assignment(1));
  _devices('one-marked', _assignment(6));

  galleryTest('work in a course', (tester, brightness, look) async {
    await _show(tester, brightness, _pane);
    await shoot(tester, 'course-$look');
    await _scroll(tester, 620);
    await shoot(tester, 'course-more-$look');
  });
  galleryTest('work in a course in other states', (
    tester,
    brightness,
    look,
  ) async {
    final hold = Completer<void>();
    await _show(
      tester,
      brightness,
      _pane,
      fixture: _Fixture(hold: hold),
      wait: false,
    );
    await shoot(tester, 'course-loading-$look');
    hold.complete();
    await _settle(tester);
    for (final (state, fixture) in [
      ('empty', _Fixture(folders: [])),
      ('failed', _Fixture(fail: '/dropbox/folders/')),
      ('partial', _Fixture(fail: '/2/submissions')),
      (
        'ahead',
        _Fixture(folders: [_folders[1], _folders[3], _folders[4], _folders[6]]),
      ),
      ('done', _Fixture(folders: _folders.sublist(5))),
    ]) {
      await _show(tester, brightness, _pane, fixture: fixture);
      await shoot(tester, 'course-$state-$look');
    }
  });
  _devices('course', _pane);

  galleryTest('all work', (tester, brightness, look) async {
    await _show(tester, brightness, _all());
    await shoot(tester, 'work-$look');
    await _scroll(tester, 560);
    await shoot(tester, 'work-more-$look');
    for (final filter in AmathubaWorkFilter.values.skip(1)) {
      await _show(tester, brightness, _all(filter));
      await shoot(tester, 'work-${filter.name}-$look');
    }
  });
  galleryTest('all work in other states', (tester, brightness, look) async {
    for (final (name, page) in <(String, _Page)>[
      ('empty', (api) => AmathubaWorkPage(client: api, initialItems: const [])),
      (
        'loading',
        (api) => AmathubaWorkPage(
          client: api,
          pendingItems: Completer<List<AmathubaActivity>>().future,
        ),
      ),
      (
        'failed',
        (api) => AmathubaWorkPage(client: api, pendingItems: _failing()),
      ),
      (
        'partial',
        (api) => AmathubaWorkPage(
          client: api,
          initialItems: [
            for (final item in _work.take(4)) AmathubaActivity.fromJson(item),
          ],
          pendingItems: _failing(),
        ),
      ),
      (
        'late',
        (api) => AmathubaWorkPage(
          client: api,
          initialItems: [
            for (final item in [
              ..._work.take(4),
              for (var i = 1; i < 9; i++)
                _activity(90 + i, 'Weekly quiz $i', i % 5 + 1, _day(-i, 17, 0)),
            ])
              AmathubaActivity.fromJson(item),
          ],
        ),
      ),
    ]) {
      await _show(tester, brightness, page);
      await shoot(tester, 'work-$name-$look');
    }
  });
  _devices('work', _all());
}
