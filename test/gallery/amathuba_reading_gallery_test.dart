import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/features/amathuba/amathuba_updates_page.dart';
import 'package:ridge/features/amathuba/courses/course_news.dart';
import 'package:ridge/features/amathuba/learning_blank.dart';
import 'package:ridge/features/amathuba/updates_seen.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/amathuba_fixtures.dart';
import '../support/lecturer_texts.dart';
import 'gallery.dart';

/// A Tuesday in term, ten past four in Cape Town.
final _now = DateTime.utc(2026, 10, 20, 14, 10);

String _at(Duration age) => _now.subtract(age).toIso8601String();

const _courses = {
  1: 'CSC2002S 2026 | Computer Science 2002',
  2: 'STA2004F 2026 | Statistical Theory and Inference',
  3: 'MAM2010F 2026 | Advanced Calculus',
  4: 'PHI2043S 2026 | Business Ethics',
  5: 'EGS2015S 2026 | Society and Space',
  6: 'Science Orientation 2026',
};

Map<String, dynamic> _alert(
  String id,
  int course,
  String message,
  Duration age, {
  String kind = '',
}) => {
  'id': id,
  'message': message,
  'date': _at(age),
  'organization': {'id': graphId(course), 'name': _courses[course]},
  if (kind == 'announcement') 'announcementId': id,
  if (kind == 'grade') 'gradeId': id,
};

final _alerts = [
  _alert(
    'test',
    1,
    'Practical test moves to the Scilab on Friday at 14:00',
    const Duration(hours: 2, minutes: 1),
    kind: 'announcement',
  ),
  _alert(
    'mark',
    2,
    'Class test 2',
    const Duration(hours: 4, minutes: 38),
    kind: 'grade',
  ),
  _alert(
    'trip',
    5,
    'Field trip to the Cape Flats: where the bus leaves, what to wear, what '
        'to bring and whom to call if you are late',
    const Duration(hours: 7, minutes: 25),
    kind: 'announcement',
  ),
  _alert(
    'content',
    3,
    'New content: Lagrange multipliers',
    const Duration(hours: 27),
  ),
  _alert(
    'essay',
    4,
    'Essay consultations this week',
    const Duration(hours: 31),
    kind: 'announcement',
  ),
  _alert(
    'welcome',
    6,
    'Tutors wanted for next year',
    const Duration(days: 3, hours: 1),
    kind: 'announcement',
  ),
  _alert(
    'mark-2',
    1,
    'Assignment 3: Generics',
    const Duration(days: 3, hours: 3),
    kind: 'grade',
  ),
  _alert(
    'notes',
    2,
    'Notes for week 10 are up',
    const Duration(days: 8, hours: 6),
    kind: 'announcement',
  ),
];

/// A letter as a lecturer types it in Amathuba's own editor.
const _letter = '''
<p>Dear class,</p>
<p>Several of you have asked how long the essay has to be and what I read for, so here it is once for everybody. I have <strong>four slots a day</strong> until Friday, and you may come with a plan, a draft or only a question.</p>
<h2>What makes a good essay</h2>
<p>An argument of your own. Most drafts tell me what Friedman says and then what Freeman says. I would like to know what <em>you</em> say, and why somebody who disagrees should listen. As Freeman puts it:</p>
<blockquote><p>Managers bear a fiduciary relationship to stakeholders, and not only to those who own the shares.</p></blockquote>
<p>Pick one sentence like this and take it apart.</p>
<h3>Three things to check before you come</h3>
<ol><li>Your first paragraph says what you will argue.</li><li>Every quote has a page number.</li><li>You have read the <a href="https://example.test/ethics/writing-guide">writing guide</a>.</li></ol>
<table><tr><th>Day</th><th>From</th><th>To</th></tr><tr><td>Wednesday</td><td>10:00</td><td>12:00</td></tr><tr><td>Thursday</td><td>14:00</td><td>16:00</td></tr><tr><td>Friday</td><td>09:00</td><td>11:00</td></tr></table>
<p>My office is on the third floor of the Neville Alexander Building. Knock, the bell does not work.</p>
<p>Kind regards,<br>Dr N. Specimen</p>
''';

final _texts = {
  'test': wordAnnouncement.replaceFirst(
    '/content/enforced/12345-CSC2002S_2026/map.png',
    labMap,
  ),
  'trip': '',
  'essay': _letter,
};

const _marks = {
  'mark': ('Class test 2', '31 / 40'),
  'mark-2': ('Assignment 3: Generics', '86%'),
};

const _files = [
  {'FileId': 1, 'FileName': 'Seating plan.pdf', 'Size': 182400},
  {'FileId': 2, 'FileName': 'Extra time form.docx', 'Size': 48100},
  {'FileId': 3, 'FileName': 'Sample data.xlsx', 'Size': 921300},
  {'FileId': 4, 'FileName': 'Week 10 threads.pptx', 'Size': 5242880},
  {'FileId': 5, 'FileName': 'Starter code.zip', 'Size': 38400},
  {'FileId': 6, 'FileName': 'Whiteboard on Tuesday.jpg', 'Size': 2411724},
  {'FileId': 7, 'FileName': 'Search.java', 'Size': 6144},
  {'FileId': 8, 'FileName': 'Lecture 19 recording.mp4', 'Size': 88080384},
  {'FileId': 9, 'FileName': 'README', 'Size': 700},
];

enum _Case { full, quiet, failing, waiting }

Future<AmathubaClient> _client([_Case state = _Case.full]) => learningClient((
  request,
) async {
  if (state == _Case.failing) return http.Response('', 503);
  if (state == _Case.waiting) {
    await Future<void>.delayed(const Duration(hours: 1));
  }
  final path = request.url.path;
  if (path == '/graphql') {
    final body = jsonDecode(request.body) as Map;
    final variables = body['variables'] as Map? ?? const {};
    final quiet = state == _Case.quiet;
    return learningResponse({
      'data': switch (body['operationName']) {
        'EnrollmentPage' => {
          'enrollmentPage': {
            'next': null,
            'enrollments': [
              for (final MapEntry(:key, :value) in _courses.entries)
                {
                  'organization': {
                    'id': graphId(key),
                    'name': value,
                    'homeUrl': courseHome(key),
                  },
                },
            ],
          },
        },
        'UpdateAlertsPage' => {
          'updateAlertsPage': {
            'alerts': quiet ? const <Object>[] : _alerts,
            'next': quiet ? null : 'older',
          },
        },
        'Announcement' => {
          'announcement': {
            'title': _alerts.firstWhere(
              (alert) => variables.containsValue(alert['id']),
            )['message'],
            'bodyHtml': _texts[variables.values.firstWhere(_texts.containsKey)],
          },
        },
        'UserGrade' => {
          'userGrade': {
            'id': variables['gradeId'],
            'name': _marks[variables['gradeId']]!.$1,
            'value': _marks[variables['gradeId']]!.$2,
          },
        },
        _ => <String, dynamic>{},
      },
    });
  }
  if (path.contains('/news/')) {
    final id = int.tryParse(path.split('/').last);
    final news = [
      for (final (index, alert) in _alerts.indexed)
        if (alert['announcementId'] != null)
          {
            'Id': index + 1,
            'Title': alert['message'],
            'Attachments': index == 0 ? _files : const <Object>[],
          },
    ];
    return learningResponse(
      id == null ? news : news.firstWhere((item) => item['Id'] == id),
    );
  }
  return learningResponse([]);
});

/// Requests finish outside the test's own clock.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 60));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 4)),
    );
  }
  await tester.pumpAndSettle();
}

/// The page at [_now], whatever day it really is.
Widget _then(Widget page) => _Then(page);

class _Then extends StatefulWidget {
  const _Then(this.page);

  final Widget page;

  @override
  State<_Then> createState() => _ThenState();
}

class _ThenState extends State<_Then> {
  final clock = CampusClock()..value = DateTime.utc(2026, 10, 20, 16, 10);

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ClockScope(clock: clock, child: widget.page);
}

void main() {
  setUpAll(loadGalleryFonts);

  /// The last visit was this long ago.
  void visited(Duration ago) => SharedPreferences.setMockInitialValues({
    'amathuba.account.v1': '42',
    'amathuba.updatesSeen.v2.42': jsonEncode({
      'since': _at(ago),
      'opened': <String>[],
    }),
    'amathuba.filesSaved.v2.42': jsonEncode({
      'announcements/1': '2026-10-20',
      'announcements/4': '2026-10-12',
    }),
  });
  setUp(() => visited(const Duration(hours: 28)));

  Future<void> show(
    WidgetTester tester,
    Widget Function(AmathubaClient client) page, {
    required Brightness brightness,
    _Case state = _Case.full,
    Size size = phone,
    EdgeInsets insets = const EdgeInsets.only(top: 36, bottom: 24),
    double textScale = 1,
  }) async {
    final client = (await tester.runAsync(() => _client(state)))!;
    // Opened pages keep the clock as well.
    await pumpGallery(
      tester,
      page(client),
      brightness: brightness,
      size: size,
      insets: insets,
      textScale: textScale,
      settle: false,
      builder: (_, child) => _then(child!),
    );
    if (state == _Case.waiting) return;
    await _settle(tester);
  }

  Future<void> scroll(WidgetTester tester, double by) async {
    await tester.dragFrom(
      tester.getCenter(find.byType(MaterialApp)) + const Offset(0, 160),
      Offset(0, -by),
      kind: PointerDeviceKind.touch,
    );
    await _settle(tester);
  }

  AmathubaUpdate update(String id) =>
      AmathubaUpdate.fromJson(_alerts.firstWhere((alert) => alert['id'] == id));

  galleryTest('updates', (tester, brightness, look) async {
    await show(
      tester,
      (client) => AmathubaUpdatesPage(client: client),
      brightness: brightness,
    );
    await shoot(tester, 'updates-$look');
    await scroll(tester, 900);
    await shoot(tester, 'updates-end-$look');
  });

  galleryTest('updates with less news', (tester, brightness, look) async {
    for (final (name, ago) in const [
      ('one', Duration(hours: 3)),
      ('none', Duration(minutes: 5)),
    ]) {
      visited(ago);
      await show(
        tester,
        (client) => AmathubaUpdatesPage(client: client),
        brightness: brightness,
      );
      await shoot(tester, 'updates-$name-$look');
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  galleryTest('updates of one course', (tester, brightness, look) async {
    await show(
      tester,
      (client) => AmathubaUpdatesPage(
        client: client,
        courseId: graphId(1),
        courseTitle: 'Computer Science 2002',
      ),
      brightness: brightness,
    );
    await shoot(tester, 'updates-course-$look');
  });

  for (final MapEntry(key: device, value: spec) in galleryDevices.entries) {
    galleryTest('reading on $device', (tester, brightness, look) async {
      // Whoever sets large text may well have turned off motion too.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: spec.text > 1);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      for (final (name, page) in <(String, Widget Function(AmathubaClient))>[
        ('updates', (client) => AmathubaUpdatesPage(client: client)),
        (
          'letter',
          (client) => AmathubaAnnouncementPage(
            id: 'essay',
            update: update('essay'),
            client: client,
          ),
        ),
      ]) {
        await show(
          tester,
          page,
          brightness: brightness,
          size: spec.size,
          insets: spec.insets,
          textScale: spec.text,
        );
        await shoot(tester, '$name-on-$device-$look');
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  galleryTest('letter beside the updates', (tester, brightness, look) async {
    await show(
      tester,
      (client) => AmathubaUpdatesPage(client: client),
      brightness: brightness,
      size: const Size(1280, 800),
    );
    await tester.tap(find.text(_alerts.first['message'] as String));
    await _settle(tester);
    await shoot(tester, 'updates-beside-$look');
  });

  galleryTest('empty places', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: RidgeColumns(
            minWidth: 360,
            maxColumns: 3,
            children: [
              for (final place in LearningPlace.values)
                LearningBlank(
                  title: 'A place without anything in it',
                  message: 'One line says why there is nothing here.',
                  place: place,
                ),
            ],
          ),
        ),
      ),
      brightness: brightness,
      size: const Size(1220, 1240),
      builder: (_, child) => _then(child!),
    );
    await shoot(tester, 'places-$look');
  });

  galleryTest('updates small', (tester, brightness, look) async {
    await show(
      tester,
      (client) => AmathubaUpdatesPage(client: client),
      brightness: brightness,
      size: smallPhone,
      textScale: 1.5,
    );
    await shoot(tester, 'updates-small-$look');
  });

  galleryTest('updates states', (tester, brightness, look) async {
    for (final state in [_Case.quiet, _Case.failing, _Case.waiting]) {
      await show(
        tester,
        (client) => AmathubaUpdatesPage(client: client),
        brightness: brightness,
        state: state,
      );
      await shoot(tester, 'updates-${state.name}-$look');
      await tester.pumpWidget(const SizedBox());
      if (state == _Case.waiting) await tester.pump(const Duration(hours: 2));
    }
  });

  galleryTest('announcement', (tester, brightness, look) async {
    for (final id in ['test', 'essay', 'trip']) {
      await show(
        tester,
        (client) => AmathubaAnnouncementPage(
          id: id,
          update: update(id),
          client: client,
        ),
        brightness: brightness,
      );
      await shoot(tester, 'letter-$id-1-$look');
      for (var i = 2; i < (id == 'test' ? 6 : 4); i++) {
        await scroll(tester, 640);
        await shoot(tester, 'letter-$id-$i-$look');
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  galleryTest('course news', (tester, brightness, look) async {
    await UpdatesSeen.instance.load();
    await show(
      tester,
      (client) => Scaffold(
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 60, 20, 20),
          children: [
            CourseNews(courseId: graphId(1), client: client, onAll: () {}),
            CourseNews(courseId: graphId(4), client: client, onAll: () {}),
          ],
        ),
      ),
      brightness: brightness,
    );
    await shoot(tester, 'course-news-$look');
  });
}
