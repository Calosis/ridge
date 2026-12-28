import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/data/campus/subjects.dart';
import 'package:ridge/features/amathuba/amathuba_page.dart';
import 'package:ridge/features/amathuba/courses/amathuba_course_page.dart';
import 'package:ridge/features/amathuba/courses/amathuba_courses_page.dart';
import 'package:ridge/features/amathuba/courses/course_cover.dart';
import 'package:ridge/features/amathuba/forget_amathuba.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/subjects/course_scene.dart';
import 'package:ridge/ui/ridge_skeleton.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/amathuba_fixtures.dart';
import 'gallery.dart';

/// The scenes of the courses, as covers, headers, pins and on a tablet.
///
///     flutter test test/gallery/amathuba_covers_gallery_test.dart \
///       --dart-define=RIDGE_SCREENSHOTS=true
void main() {
  setUpAll(loadGalleryFonts);

  /// Every scene there is, by the code of a made-up course.
  const letters = {
    Subject.computing: 'CSC',
    Subject.informationSystems: 'INF',
    Subject.mathematics: 'MAM',
    Subject.statistics: 'STA',
    Subject.physics: 'PHY',
    Subject.astronomy: 'AST',
    Subject.chemistry: 'CEM',
    Subject.biology: 'BIO',
    Subject.cells: 'MCB',
    Subject.geography: 'EGS',
    Subject.geology: 'GEO',
    Subject.oceans: 'SEA',
    Subject.archaeology: 'AGE',
    Subject.health: 'HUB',
    Subject.psychology: 'PSY',
    Subject.accounting: 'ACC',
    Subject.economics: 'ECO',
    Subject.finance: 'FTX',
    Subject.management: 'BUS',
    Subject.law: 'PVL',
    Subject.mechanicalEngineering: 'MEC',
    Subject.civilEngineering: 'CIV',
    Subject.electricalEngineering: 'EEE',
    Subject.chemicalEngineering: 'CHE',
    Subject.construction: 'CON',
    Subject.architecture: 'APG',
    Subject.languages: 'ELL',
    Subject.history: 'HST',
    Subject.politics: 'POL',
    Subject.society: 'SOC',
    Subject.philosophy: 'PHI',
    Subject.education: 'EDN',
    Subject.libraries: 'LIS',
    Subject.art: 'FIN',
    Subject.music: 'MUZ',
    Subject.stage: 'TDP',
    Subject.media: 'FAM',
  };
  String codeOf(Subject subject, int variant) {
    for (var n = 1006; ; n++) {
      final code = '${letters[subject]}${n}F';
      if (subject.variantOf(code) == variant) return code;
    }
  }

  final all = [
    for (final subject in Subject.values)
      for (var variant = 0; variant < subject.variants; variant++)
        codeOf(subject, variant),
    'REL1012S',
    'Orientation',
  ];

  Future<void> sheet(
    WidgetTester tester,
    Brightness brightness,
    String name,
    List<String> codes, {
    required int across,
    required Size size,
    double words = 0,
    double front = 0,
    double pixels = 2,
  }) async {
    final rows = (codes.length / across).ceil();
    final whole = Size(
      across * (size.width + 12) + 12,
      rows * (size.height + 12) + 12,
    );
    await pumpGallery(
      tester,
      Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final code in codes)
                Builder(
                  builder: (context) => SizedBox.fromSize(
                    size: size,
                    child: ClipPath(
                      clipper: ShapeBorderClipper(
                        shape: ridgeShape(RidgeRadius.card),
                      ),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: CourseScene(
                              code,
                              words: words,
                              front: front,
                            ),
                          ),
                          if (words > 0)
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                code,
                                style: context.type.heading.copyWith(
                                  color: context.rc.coursePaint(code).onSolid,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      brightness: brightness,
      size: whole,
      insets: EdgeInsets.zero,
    );
    tester.view
      ..devicePixelRatio = pixels
      ..physicalSize = whole * pixels;
    await tester.pumpAndSettle();
    await shoot(tester, name);
  }

  galleryTest('scenes on covers', (tester, brightness, look) async {
    for (var from = 0; from < all.length; from += 18) {
      await sheet(
        tester,
        brightness,
        'scenes-covers-${from ~/ 18}-$look',
        all.skip(from).take(18).toList(),
        across: 6,
        size: const Size(174, 214),
        words: 104,
      );
    }
  });

  galleryTest('scenes in headers', (tester, brightness, look) async {
    for (var from = 0; from < all.length; from += 14) {
      await sheet(
        tester,
        brightness,
        'scenes-headers-${from ~/ 14}-$look',
        all.skip(from).take(14).toList(),
        across: 2,
        size: const Size(412, 204),
        words: 54,
      );
    }
  });

  galleryTest('four places', (tester, brightness, look) async {
    const four = ['CSC2001F', 'CEM1000W', 'PVL1003W', 'CIV2031S'];
    await sheet(
      tester,
      brightness,
      'scenes-four-covers-$look',
      const [...four, 'CSC2002S', 'CEM2005W'],
      across: 6,
      size: const Size(170, 214),
      words: 104,
      pixels: 3,
    );
    await sheet(
      tester,
      brightness,
      'scenes-four-headers-$look',
      four,
      across: 2,
      size: const Size(412, 280),
      words: 150,
      pixels: 2,
    );
  });

  galleryTest('scenes as strips', (tester, brightness, look) async {
    for (var from = 0; from < all.length; from += 27) {
      await sheet(
        tester,
        brightness,
        'scenes-strips-${from ~/ 27}-$look',
        all.skip(from).take(27).toList(),
        across: 3,
        size: const Size(412, 110),
      );
    }
  });

  galleryTest('scenes on a tablet and a pin', (tester, brightness, look) async {
    await sheet(
      tester,
      brightness,
      'scenes-wide-$look',
      [
        for (var i = 0; i < all.length; i += 4) all[i], //
      ],
      across: 1,
      size: const Size(900, 220),
      words: 60,
      pixels: 1.4,
    );
    await sheet(
      tester,
      brightness,
      'scenes-pins-$look',
      [
        for (var i = 1; i < all.length; i += 3) all[i], //
      ],
      across: 6,
      size: const Size(200, 125),
      words: 44,
    );
  });

  // The tab of four typical students, as far down as their courses.
  for (final MapEntry(key: name, value: student) in _students.entries) {
    galleryTest('student $name', (tester, brightness, look) async {
      SharedPreferences.setMockInitialValues({
        'amathuba.account.v1': '42',
        'amathuba.updatesSeen.v2.42': jsonEncode({
          'since': _at(const Duration(hours: -24)),
          'opened': <String>[],
        }),
      });
      final api = (await tester.runAsync(() => _client(student)))!;
      Future<void> settle() async {
        for (var i = 0; i < 14; i++) {
          await tester.pump(const Duration(milliseconds: 60));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 4)),
          );
        }
        await tester.pumpAndSettle();
      }

      await pumpGallery(
        tester,
        Scaffold(body: AmathubaPage(embedded: true, client: api)),
        brightness: brightness,
        size: const Size(412, 1560),
        settle: false,
      );
      await settle();
      await shoot(tester, 'student-$name-$look');
      await tester.pumpWidget(const SizedBox());

      final courses = (await tester.runAsync(api.courses))!;
      await pumpGallery(
        tester,
        AmathubaCoursePage(course: courses.first, client: api),
        brightness: brightness,
        settle: false,
      );
      await settle();
      await shoot(tester, 'student-$name-course-$look');
      await tester.pumpWidget(const SizedBox());

      await pumpGallery(
        tester,
        AmathubaCoursesPage(client: api),
        brightness: brightness,
        settle: false,
      );
      await settle();
      await shoot(tester, 'student-$name-courses-$look');
    });
  }

  // Whether it is one movement, there and back.
  galleryTest('a cover opens and closes', (tester, brightness, look) async {
    SharedPreferences.setMockInitialValues({'amathuba.account.v1': '42'});
    final api = (await tester.runAsync(() => _client(_students['science']!)))!;
    Future<void> settle() async {
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 4)),
        );
      }
      await tester.pumpAndSettle();
    }

    await pumpGallery(
      tester,
      Scaffold(body: AmathubaPage(embedded: true, client: api)),
      brightness: brightness,
      settle: false,
    );
    await settle();
    await tester.drag(find.text('Due next'), const Offset(0, -330));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CourseCover).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    for (final (i, frame) in [16, 16, 16, 48, 96].indexed) {
      await tester.pump(Duration(milliseconds: frame));
      await shoot(tester, 'way-$i-there-$look');
    }
    await settle();
    await tester.tap(find.byTooltip('Back').hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    for (final (i, frame) in [96, 48, 48, 48, 48].indexed) {
      await tester.pump(Duration(milliseconds: frame));
      await shoot(tester, 'way-$i-back-$look');
    }
    await tester.pumpAndSettle();
  });

  // Content that comes later moves in, it doesn't jump in.
  galleryTest('what loads later', (tester, brightness, look) async {
    SharedPreferences.setMockInitialValues({'amathuba.account.v1': '42'});
    // Neither the runs before this one nor this one leave their courses behind.
    await tester.runAsync(forgetAmathuba);
    addTearDown(() => tester.runAsync(forgetAmathuba));
    final courses = Completer<void>(), work = Completer<void>();
    final api = (await tester.runAsync(
      () => _client(
        _students['science']!,
        until: (operation) => switch (operation) {
          'EnrollmentPage' => courses.future,
          'ActivitiesSnapshot' || 'Activities' => work.future,
          _ => null,
        },
      ),
    ))!;
    await pumpGallery(
      tester,
      Scaffold(body: AmathubaPage(embedded: true, client: api)),
      brightness: brightness,
      size: const Size(412, 1100),
      settle: false,
    );
    await _wait(tester);
    await shoot(tester, 'later-0-$look');
    await _watch(tester, courses, 'courses', look);
    await _watch(tester, work, 'work', look);
    await tester.pumpAndSettle();
    await shoot(tester, 'later-end-$look');
  });
  galleryTest('what loads later on a course', (tester, brightness, look) async {
    SharedPreferences.setMockInitialValues({'amathuba.account.v1': '42'});
    // Neither the runs before this one nor this one leave their courses behind.
    await tester.runAsync(forgetAmathuba);
    addTearDown(() => tester.runAsync(forgetAmathuba));
    final courses = Completer<void>();
    final news = Completer<void>(), work = Completer<void>();
    final checks = Completer<void>();
    final api = (await tester.runAsync(
      () => _client(
        _students['science']!,
        until: (operation) => switch (operation) {
          'EnrollmentPage' => courses.future,
          _ => null,
        },
      ),
    ))!;
    await pumpGallery(
      tester,
      AmathubaCoursesPage(client: api),
      brightness: brightness,
      settle: false,
    );
    await _wait(tester);
    await shoot(tester, 'later-page-0-$look');
    await _watch(tester, courses, 'page', look);
    await tester.pumpAndSettle();
    await shoot(tester, 'later-page-end-$look');
    await tester.pumpWidget(const SizedBox());

    final other = (await tester.runAsync(
      () => _client(
        _students['science']!,
        until: (operation) => switch (operation) {
          'UpdateAlertsPage' => news.future,
          'folders' => work.future,
          'checks' => checks.future,
          _ => null,
        },
      ),
    ))!;
    final all = (await tester.runAsync(other.courses))!;
    await pumpGallery(
      tester,
      AmathubaCoursePage(course: all.first, client: other),
      brightness: brightness,
      settle: false,
    );
    await _wait(tester);
    await shoot(tester, 'later-course-0-$look');
    await _watch(tester, work, 'course-work', look);
    await _watch(
      tester,
      checks,
      'course-checks',
      look,
      shows: 'Checking submission',
    );
    await _watch(tester, news, 'course-news', look, shows: 'All updates');
    await tester.pumpAndSettle();
    await shoot(tester, 'later-course-end-$look');
  });
}

final _now = DateTime.now().toUtc();
String _at(Duration offset) => _now.add(offset).toIso8601String();

typedef _Student = ({
  /// Code, title, and how much is new in it.
  List<(String, String, int)> courses,

  /// Its course, what it is, and how long there is for it.
  List<(int, String, Duration)> work,
  List<(int, String, Duration)> news,
});

/// Made up, with courses as each of them has in a first year.
const _students = <String, _Student>{
  'science': (
    courses: [
      ('CSC1015F', 'Computer Science 1015', 8),
      ('MAM1000W', 'Mathematics 1000', 0),
      ('PHY1004W', 'Matter and Interactions', 3),
      ('CEM1000W', 'Chemistry 1000', 0),
      ('STA1006S', 'Mathematical Statistics I', 1),
    ],
    work: [
      (0, 'Assignment 4: Testing', Duration(hours: 31)),
      (1, 'Weekly tutorial 9', Duration(days: 2, hours: 6)),
      (2, 'Lab report: Pendulum', Duration(days: 4, hours: 3)),
    ],
    news: [
      (0, 'The practical test moves to Friday at 14:00', Duration(hours: -2)),
      (3, 'Bring a lab coat from next week', Duration(hours: -26)),
    ],
  ),
  'law': (
    courses: [
      ('PVL1003W', 'Foundations of South African Law', 0),
      ('PVL1004F', 'South African Private Law: System and Context', 2),
      ('PVL1008H', 'Law of Persons and Marriage', 0),
      ('ELL1013F', 'Text in the Humanities', 5),
      ('POL1004F', 'Introduction to Politics', 0),
    ],
    work: [
      (1, 'Case note on ownership', Duration(hours: 9)),
      (3, 'Close reading of a poem', Duration(days: 3, hours: 2)),
    ],
    news: [
      (0, 'Readings for the second quarter', Duration(hours: -4)),
      (4, 'No lecture on Thursday', Duration(days: -2)),
    ],
  ),
  'commerce': (
    courses: [
      ('ACC1006F', 'Financial Accounting', 4),
      ('ECO1010F', 'Microeconomics I', 0),
      ('STA1000S', 'Introductory Statistics', 0),
      ('INF1002F', 'Information Systems I', 1),
      ('BUS1036F', 'Evidence-based Management', 0),
    ],
    work: [],
    news: [
      (1, 'Tutorial groups are open', Duration(hours: -7)),
      (0, 'Worked answers for Test 1', Duration(days: -1, hours: -4)),
    ],
  ),
  'engineering': (
    courses: [
      ('CIV1005W', 'Introduction to Civil Engineering', 0),
      ('MEC1003F', 'Engineering Drawing', 6),
      ('MAM1020F', 'Mathematics 1A for Engineers', 0),
      ('PHY1012S', 'Physics A for Engineers', 0),
      ('EEE1006F', 'Electrical Engineering I', 2),
    ],
    work: [
      (0, 'Bridge of paper: design and sketches', Duration(days: 3, hours: 5)),
      (2, 'Webwork 6', Duration(days: 5)),
    ],
    news: [
      (1, 'Drawing boards are in the studio', Duration(hours: -1)),
      (3, 'Class test: venues', Duration(days: -2)),
    ],
  ),
};

/// [until] holds back the answer to an operation.
Future<AmathubaClient> _client(
  _Student student, {
  Future<void>? Function(String operation)? until,
}) => learningClient((request) async {
  if (request.url.path != '/graphql') {
    final checks = request.url.path.contains('/submissions/');
    if (checks) await until?.call('checks');
    if (until == null || !request.url.path.endsWith('/dropbox/folders/')) {
      return learningResponse([]);
    }
    await until('folders');
    return learningResponse([
      for (final (i, (_, title, left)) in student.work.indexed)
        {'Id': i + 1, 'Name': title, 'DueDate': _at(left)},
      for (final days in [6, 13])
        {
          'Id': 100 + days,
          'Name': 'Practical ${days ~/ 6}',
          'DueDate': _at(Duration(days: -days)),
        },
    ]);
  }
  await until?.call('${(jsonDecode(request.body) as Map)['operationName']}');
  final year = _now.add(const Duration(hours: 2)).year;
  Map<String, dynamic> organization(int index) {
    final (code, title, _) = student.courses[index];
    return {'id': graphId(index + 1), 'name': '$code $year | $title'};
  }

  final work = [
    for (final (i, (course, title, left)) in student.work.indexed)
      {
        'id': 'work$i',
        'completed': false,
        'dueDate': _at(left),
        'source': {
          'name': title,
          'url': 'https://amathuba.uct.ac.za/d2l/activity/$i',
          'organization': organization(course),
        },
      },
  ];
  return learningResponse({
    'data': switch ((jsonDecode(request.body) as Map)['operationName']) {
      'EnrollmentPage' => {
        'enrollmentPage': {
          'enrollments': [
            for (final (i, (code, title, news)) in student.courses.indexed)
              {
                'pinned': false,
                'notifications': {
                  'assignmentsCount': 0,
                  'discussionsCount': news,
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
      'ActivitiesSnapshot' => {'previous': [], 'recent': [], 'upcoming': work},
      'Activities' => {'activities': work},
      'UpdateAlertsPage' => {
        'updateAlertsPage': {
          'alerts': [
            for (final (i, (course, title, age)) in student.news.indexed)
              {
                'id': 'news$i',
                'message': title,
                'date': _at(age),
                'organization': organization(course),
                'announcementId': 'news$i',
              },
          ],
          'next': null,
        },
      },
      _ => <String, dynamic>{},
    },
  });
});

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 60));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 4)),
    );
  }
}

/// Pictures of 100 and 200 ms after the first frame with this [answer]: the
/// one in which placeholders go, or a text [shows].
Future<void> _watch(
  WidgetTester tester,
  Completer<void> answer,
  String name,
  String look, {
  String? shows,
}) async {
  final what = shows == null ? find.byType(SkeletonBlock) : find.text(shows);
  final before = what.evaluate().length;
  answer.complete();
  for (var i = 0; i < 60 && what.evaluate().length == before; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 4)),
    );
    await tester.pump(const Duration(milliseconds: 1));
  }
  expect(what.evaluate().length, isNot(before), reason: name);
  for (final at in [100, 200]) {
    await tester.pump(const Duration(milliseconds: 100));
    await shoot(tester, 'later-$name-$at-$look');
  }
  await _wait(tester);
}
