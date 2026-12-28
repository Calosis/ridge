import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/data/amathuba/amathuba_learning.dart';
import 'package:ridge/features/amathuba/amathuba_page.dart';
import 'package:ridge/features/amathuba/amathuba_updates_page.dart';
import 'package:ridge/features/amathuba/news/news_lead.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/amathuba_fixtures.dart';
import 'gallery.dart';

/// What is new on the Amathuba tab, and the three doors under it.
///
///     flutter test test/gallery/amathuba_news_gallery_test.dart \
///       --dart-define=RIDGE_SCREENSHOTS=true
void main() {
  setUpAll(loadGalleryFonts);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 4)),
      );
    }
    await tester.pumpAndSettle();
  }

  Future<void> remember(Duration seen) async =>
      SharedPreferences.setMockInitialValues({
        'amathuba.account.v1': '42',
        'amathuba.updatesSeen.v2.42': jsonEncode({
          'since': _at(-seen),
          'opened': <String>[],
        }),
      });

  /// [seen] is how long ago this student last looked at the updates.
  Future<void> tab(
    WidgetTester tester,
    Brightness brightness,
    _Post post, {
    Duration seen = const Duration(days: 3),
    Size size = const Size(412, 1900),
    EdgeInsets insets = const EdgeInsets.only(top: 36, bottom: 24),
    double textScale = 1,
  }) async {
    await remember(seen);
    final api = (await tester.runAsync(() => _client(post)))!;
    await pumpGallery(
      tester,
      Scaffold(body: AmathubaPage(embedded: true, client: api)),
      brightness: brightness,
      size: size,
      insets: insets,
      textScale: textScale,
      settle: false,
    );
    await settle(tester);
  }

  galleryTest('the whole tab', (tester, brightness, look) async {
    for (final wide in [412.0, 360.0]) {
      for (final MapEntry(key: name, value: post) in {
        'letter': _letter,
        'mark': _mark,
      }.entries) {
        await tab(tester, brightness, post, size: Size(wide, 1900));
        await shoot(tester, 'news-tab-$name-${wide.round()}-$look');
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  galleryTest('news in every case', (tester, brightness, look) async {
    for (final MapEntry(key: name, value: (post, seen)) in {
      'one': (_one, const Duration(days: 3)),
      'two-real': (_real, const Duration(days: 3)),
      'nothing-new': (_letter, const Duration(hours: 1)),
      'many': (_many, const Duration(days: 60)),
      'mark-behind': (_markBehind, const Duration(days: 3)),
      'only-marks': (_onlyMarks, const Duration(days: 3)),
      'one-course': (_oneCourse, const Duration(days: 3)),
      'long': (_long, const Duration(days: 3)),
      'none': (const _Post([]), const Duration(days: 3)),
    }.entries) {
      await tab(
        tester,
        brightness,
        post,
        seen: seen,
        size: const Size(360, 1900),
      );
      await shoot(tester, 'news-case-$name-$look');
      await tester.pumpWidget(const SizedBox());
    }
  });

  galleryTest('a mark in large text', (tester, brightness, look) async {
    for (final scale in [1.5, 2.0, 3.0]) {
      await tab(
        tester,
        brightness,
        _mark,
        size: const Size(360, 5200),
        textScale: scale,
      );
      await shoot(tester, 'news-mark-text-${(scale * 100).round()}-$look');
      await tester.pumpWidget(const SizedBox());
    }
  });

  galleryTest('doors for a mark', (tester, brightness, look) async {
    for (final (wide, scale) in [(320.0, 1.0), (412.0, 1.0), (360.0, 2.0)]) {
      await tab(
        tester,
        brightness,
        _markBehind,
        size: Size(wide, scale > 1 ? 3400 : 1900),
        textScale: scale,
      );
      final finger = await tester.startGesture(
        tester.getCenter(find.text('Marks')),
      );
      await tester.pumpAndSettle();
      await shoot(
        tester,
        'news-door-${wide.round()}-${(scale * 100).round()}-$look',
      );
      await finger.cancel();
      await tester.pumpWidget(const SizedBox());
    }
  });

  galleryTest('a letter that has just come', (tester, brightness, look) async {
    // The gallery waits longer than this takes, so it begins again after that.
    final again = ValueNotifier(0);
    addTearDown(again.dispose);
    await pumpGallery(
      tester,
      Scaffold(
        body: Align(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ValueListenableBuilder(
              valueListenable: again,
              builder: (context, time, _) => NewsLead(
                key: ValueKey(time),
                update: AmathubaUpdate.fromJson({
                  'id': 'news',
                  'message': 'No lecture on Thursday',
                  'date': _at(const Duration(hours: -1)),
                  'organization': {
                    'id': graphId(2),
                    'name': 'STA2005S 2026 | Linear Models',
                  },
                  'announcementId': 'news',
                }),
                now: _now,
                isNew: true,
                arrives: true,
                onOpen: () {},
              ),
            ),
          ),
        ),
      ),
      brightness: brightness,
      size: const Size(360, 320),
      insets: EdgeInsets.zero,
      settle: false,
    );
    again.value++;
    for (final step in [0, 220, 80, 400]) {
      await tester.pump(Duration(milliseconds: step));
      await shoot(tester, 'news-letter-comes-$step-$look');
    }
  });

  galleryTest('news on its way', (tester, brightness, look) async {
    await remember(const Duration(days: 3));
    final api = (await tester.runAsync(
      () => _client(const _Post([], waits: true)),
    ))!;
    await pumpGallery(
      tester,
      Scaffold(body: AmathubaPage(embedded: true, client: api)),
      brightness: brightness,
      size: const Size(360, 1900),
      settle: false,
    );
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 4)),
      );
    }
    await shoot(tester, 'news-case-loading-$look');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 5));
  });

  galleryTest('news that did not come', (tester, brightness, look) async {
    await tab(
      tester,
      brightness,
      const _Post([], fails: true),
      size: const Size(360, 1900),
    );
    await shoot(tester, 'news-case-failed-$look');
  });

  galleryTest('the tab with large text', (tester, brightness, look) async {
    for (final (wide, scale) in [
      (360.0, 1.3),
      (360.0, 1.5),
      (360.0, 2.0),
      (320.0, 1.0),
      (320.0, 2.0),
    ]) {
      await tab(
        tester,
        brightness,
        _long,
        size: Size(wide, scale > 1.4 ? 4200 : 2300),
        textScale: scale,
      );
      await shoot(
        tester,
        'news-text-${wide.round()}-${(scale * 100).round()}-$look',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  galleryTest('the tab on wide screens', (tester, brightness, look) async {
    for (final (name, size) in [
      ('side', const Size(892, 412)),
      ('foldable', const Size(673, 1900)),
      ('tablet', const Size(800, 1500)),
      ('tablet-side', const Size(1280, 1500)),
    ]) {
      await tab(tester, brightness, _letter, size: size);
      if (name == 'side') {
        await tester.scrollUntilVisible(
          find.text('Discussions'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
      }
      await shoot(tester, 'news-wide-$name-$look');
      await tester.pumpWidget(const SizedBox());
    }
  });

  galleryTest('all updates', (tester, brightness, look) async {
    for (final (name, post, seen, size, scale) in [
      ('new', _mark, 3, const Size(412, 1100), 1.0),
      ('many', _many, 4, const Size(360, 1900), 1.0),
      ('read', _letter, 0, const Size(412, 1100), 1.0),
      ('large', _long, 3, const Size(360, 2300), 2.0),
      ('tablet', _many, 4, const Size(1280, 800), 1.0),
    ]) {
      await remember(Duration(days: seen));
      final api = (await tester.runAsync(() => _client(post)))!;
      await pumpGallery(
        tester,
        AmathubaUpdatesPage(client: api),
        brightness: brightness,
        size: size,
        textScale: scale,
        settle: false,
      );
      await settle(tester);
      await shoot(tester, 'news-all-$name-$look');
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    }
  });

  for (final MapEntry(key: device, value: spec) in galleryDevices.entries) {
    galleryTest('news on $device', (tester, brightness, look) async {
      await tab(
        tester,
        brightness,
        _long,
        size: spec.size,
        insets: spec.insets,
        textScale: spec.text,
      );
      for (final (part, sign) in [
        ('news', 'All updates'),
        ('doors', 'Discussions'),
      ]) {
        await tester.scrollUntilVisible(
          find.text(sign),
          120,
          scrollable: find
              .descendant(
                of: find.byType(AmathubaPage),
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget is Scrollable &&
                      widget.axisDirection == AxisDirection.down,
                ),
              )
              .first,
        );
        await tester.pumpAndSettle();
        await shoot(tester, 'news-device-$device-$part-$look');
      }
    });
  }
}

final _now = DateTime.now().toUtc();
String _at(Duration offset) => _now.add(offset).toIso8601String();

enum _Sort { letter, mark, page }

typedef _Alert = (_Sort, int course, String message, Duration age);

class _Post {
  const _Post(
    this.alerts, {
    this.marks = const {},
    this.talk = const {},
    this.group = 'Tutorial group 8',
    this.fails = false,
    this.waits = false,
  });

  final List<_Alert> alerts;

  /// The mark behind an alert, by its place in [alerts].
  final Map<int, (String name, String value, String feedback)> marks;

  /// New posts in the discussions of a course.
  final Map<int, int> talk;
  final String group;

  /// The updates don't load.
  final bool fails;

  /// Or they are still on their way.
  final bool waits;
}

const _courses = [
  ('CSC2042S', 'AI: Machine Learning'),
  ('CSC2002S', 'Parallel Programming'),
  ('STA2005S', 'Linear Models'),
  ('PHI2043S', 'Business Ethics'),
  ('MAM2011F', 'Linear Algebra'),
  ('PVL1004F', 'South African Private Law: System and Context'),
  // A site of the faculty, and not a course with a code.
  ('', 'Science Undergraduate'),
];

/// Titles in the way lecturers and departments write them. All made up.
const _letter = _Post(
  [
    (
      _Sort.letter,
      0,
      'Where to collect the marked practical reports before the vacation '
          'created',
      Duration(days: -1, hours: -3),
    ),
    (
      _Sort.letter,
      1,
      'Looking for a tutor? START HERE created',
      Duration(days: -2, hours: -5),
    ),
    (_Sort.mark, 2, 'Class Test 2', Duration(days: -5)),
    (
      _Sort.page,
      4,
      'New content: Lecture 24, diagonalisation',
      Duration(days: -6),
    ),
    (_Sort.letter, 3, 'Essay consultations this week', Duration(days: -9)),
    (_Sort.mark, 1, 'Assignment 3', Duration(days: -15)),
  ],
  marks: {2: ('Class Test 2', '31 / 40', ''), 5: ('Assignment 3', '86%', '')},
  talk: {1: 5},
);

const _mark = _Post(
  [
    (_Sort.mark, 2, 'Class Test 2', Duration(hours: -4)),
    (
      _Sort.letter,
      0,
      'FINAL EXAM VENUES AND TIMES: read this before you travel created',
      Duration(hours: -26),
    ),
    (_Sort.letter, 0, 'Slides of the last lecture created', Duration(days: -2)),
    (_Sort.letter, 1, 'Tutors wanted for 2027 created', Duration(days: -8)),
  ],
  marks: {
    0: (
      'Class Test 2',
      '31 / 40',
      '<p>Hi Sam,</p><p>Clear answers, and Question 3 is well argued. Read '
          'chapter 7 again.</p>',
    ),
  },
);

const _one = _Post([
  (_Sort.letter, 3, 'No lecture on Thursday', Duration(hours: -2)),
]);

/// As one real phone had it: three titles without the word, one with it.
const _real = _Post(
  [
    (
      _Sort.letter,
      6,
      'Where to collect the marked practical reports before the vacation '
          'created',
      Duration(days: -1),
    ),
    (_Sort.letter, 6, 'Looking for a tutor? START HERE', Duration(days: -2)),
  ],
  marks: {},
  talk: {0: 88, 1: 40, 2: 12},
  group: 'Tuesdays 3-4pm, Lab 12 (if you have no laptop)',
);

final _many = _Post(
  [
    for (var i = 0; i < 24; i++)
      (
        i % 5 == 1
            ? _Sort.mark
            : i % 7 == 3
            ? _Sort.page
            : _Sort.letter,
        i % 6,
        i % 5 == 1
            ? 'Weekly quiz ${12 - i ~/ 5}'
            : i % 7 == 3
            ? 'New content: Week ${12 - i ~/ 3}'
            : [
                'Test venues',
                'Marks for the practical test are being checked again and will '
                    'be out on Friday',
                'URGENT: tutorial signup closes tonight',
                'Consultation hours',
              ][i % 4],
        Duration(hours: -7 * i - 1),
      ),
  ],
  marks: const {1: ('Weekly quiz 12', '100%', '')},
  talk: const {0: 140},
);

/// The newest mark isn't in the news, so its door names it.
const _markBehind = _Post(
  [
    (_Sort.letter, 0, 'Slides of the last lecture', Duration(hours: -2)),
    (_Sort.letter, 1, 'Tutors wanted for 2027', Duration(hours: -5)),
    (_Sort.letter, 3, 'Essay consultations this week', Duration(days: -1)),
    (_Sort.letter, 4, 'Test venues', Duration(days: -1)),
    (_Sort.mark, 2, 'Semester Project', Duration(days: -4)),
  ],
  marks: {4: ('Semester Project', '64', '')},
  talk: {0: 140},
  group: 'Tuesdays 3-4pm, Lab 12 (if you have no laptop)',
);

const _onlyMarks = _Post(
  [
    (_Sort.mark, 1, 'Semester Project', Duration(hours: -4)),
    (_Sort.mark, 0, 'Practical attendance', Duration(days: -1)),
    (_Sort.mark, 2, 'Assignment 3', Duration(days: -8)),
  ],
  marks: {
    0: ('Semester Project', '64', ''),
    1: ('Practical attendance', 'Complete', ''),
    2: ('Assignment 3: Simple and multiple regression', '66.7%', ''),
  },
);

const _oneCourse = _Post([
  (_Sort.letter, 0, 'Project groups created', Duration(hours: -4)),
  (_Sort.page, 0, 'New content: Project brief', Duration(hours: -9)),
  (_Sort.letter, 0, 'Your group has been created', Duration(days: -1)),
  (_Sort.letter, 0, 'Slides', Duration(days: -30)),
]);

const _long = _Post(
  [
    (
      _Sort.letter,
      5,
      'IMPORTANT: Arrangements for the last practical test and the open lab day '
          'in January 2027, including venues, starting times and what to '
          'bring created',
      Duration(hours: -3),
    ),
    (
      _Sort.letter,
      6,
      'Orientation programme, residence registration and undergraduate '
          'curriculum advice for returning students',
      Duration(days: -2),
    ),
    (_Sort.mark, 5, 'Take-home test', Duration(days: -4)),
  ],
  marks: {
    2: (
      'Take-home test: Ownership, possession and limited real rights',
      '103.5%',
      '',
    ),
  },
  talk: {0: 140},
  group: 'Tuesdays 3-4pm, Lab 12 (if you have no laptop)',
);

Future<AmathubaClient> _client(_Post post) => learningClient((request) async {
  final path = request.url.path;
  if (path.endsWith('/discussions/forums/')) {
    return learningResponse([
      {'ForumId': 2, 'Name': 'Practical questions'},
      {'ForumId': 3, 'Name': 'Test preparation'},
    ]);
  }
  if (path.endsWith('/groups/')) {
    return learningResponse({
      'Objects': [
        {...groupFixture(8), 'Name': post.group},
      ],
      'Next': null,
    });
  }
  if (path != '/graphql') return learningResponse([]);
  final body = jsonDecode(request.body) as Map;
  if (post.waits && body['operationName'] == 'UpdateAlertsPage') {
    await Completer<void>().future;
  }
  final year = _now.add(const Duration(hours: 2)).year;
  Map<String, dynamic> organization(int index) {
    final (code, title) = _courses[index];
    return {
      'id': graphId(index + 1),
      'name': code.isEmpty ? '$title $year' : '$code $year | $title',
    };
  }

  return switch (body['operationName']) {
    'EnrollmentPage' => learningResponse({
      'data': {
        'enrollmentPage': {
          'enrollments': [
            for (final (i, (code, title)) in _courses.indexed)
              if (code.isNotEmpty)
                {
                  'pinned': false,
                  'notifications': {
                    'assignmentsCount': 0,
                    'discussionsCount': post.talk[i] ?? 0,
                  },
                  'organization': {
                    'id': graphId(i + 1),
                    'name': '$code $year | $title',
                    'code': '${code}_$year',
                    'isActive': true,
                    'homeUrl': 'https://amathuba.uct.ac.za/d2l/home/${i + 1}',
                    'hasGradesEnabled': true,
                  },
                },
          ],
          'next': null,
        },
      },
    }),
    'ActivitiesSnapshot' => learningResponse({
      'data': {'previous': [], 'recent': [], 'upcoming': []},
    }),
    'Activities' => learningResponse({
      'data': {'activities': []},
    }),
    'UpdateAlertsPage' when post.fails => http.Response('', 503),
    'UpdateAlertsPage' => learningResponse({
      'data': {
        'updateAlertsPage': {
          'alerts': [
            for (final (i, (sort, course, message, age)) in post.alerts.indexed)
              {
                'id': 'news$i',
                'message': message,
                'date': _at(age),
                'organization': organization(course),
                if (sort == _Sort.letter) 'announcementId': 'news$i',
                if (sort == _Sort.mark) 'gradeId': 'news$i',
              },
          ],
          'next': null,
        },
      },
    }),
    'UserGrade' => switch (body['variables']) {
      {'gradeId': final String id} => learningResponse({
        'data': {
          'userGrade': switch (post.marks[int.parse(id.substring(4))]) {
            (final name, final value, final feedback) => {
              'id': id,
              'name': name,
              'value': value,
              if (feedback.isNotEmpty) 'feedback': {'text': feedback},
            },
            null => null,
          },
        },
      }),
      _ => http.Response('', 404),
    },
    _ => http.Response('', 404),
  };
});
