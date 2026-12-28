import 'dart:convert';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/data/amathuba/amathuba_learning.dart';
import 'package:ridge/data/amathuba/amathuba_overview.dart';
import 'package:ridge/features/amathuba/news/course_doors.dart';
import 'package:ridge/features/amathuba/news/door_words.dart';
import 'package:ridge/features/amathuba/news/news_lead.dart';
import 'package:ridge/features/amathuba/news/news_line.dart';
import 'package:ridge/features/amathuba/news/news_plan.dart';
import 'package:ridge/features/amathuba/news/overview_news.dart';
import 'package:ridge/features/amathuba/update_row.dart';
import 'package:ridge/features/amathuba/updates_seen.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/places/corridor_doors.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gallery/gallery.dart' show loadGalleryFonts;
import 'support/amathuba_fixtures.dart';

final _now = DateTime.utc(2026, 10, 20, 14, 10);

Map<String, dynamic> _alert(
  String id,
  String title, {
  Duration age = const Duration(hours: 1),
  String course = 'CSC2002S 2026 | Parallel Programming',
  NewsKind kind = NewsKind.letter,
}) => {
  'id': id,
  'message': title,
  'date': _now.subtract(age).toIso8601String(),
  'organization': {'id': graphId(1), 'name': course},
  if (kind == NewsKind.letter) 'announcementId': 'a-$id',
  if (kind == NewsKind.mark) 'gradeId': 'g-$id',
};

AmathubaUpdate _update(String title, {NewsKind kind = NewsKind.letter}) =>
    AmathubaUpdate.fromJson(_alert(title, title, kind: kind));

AmathubaGrade _grade(String name, String value) =>
    AmathubaGrade.fromJson({'id': 'g', 'name': name, 'value': value});

/// A number that doesn't say what it is of, such as "64", "77.5%" or
/// "Latest: 64".
final _lone = RegExp(r'^(?:latest:?\s*)?[\d.,/%\s+-]+$', caseSensitive: false);

void main() {
  test('A title loses the "created" that Amathuba puts behind it', () {
    for (final (title, shown) in [
      (
        'Where to collect the marked practical reports before the vacation '
            'created',
        'Where to collect the marked practical reports before the vacation',
      ),
      ('Slides  for\nweek 3 created', 'Slides for week 3'),
      // As it was written, because it reads as a sentence.
      ('Your group has been created', 'Your group has been created'),
      ('New forums are now created', 'New forums are now created'),
      ('The quiz we created', 'The quiz we created'),
      // Somebody's own word, or the only one.
      ('Accounts Created', 'Accounts Created'),
      ('created', 'created'),
      ('3 created', '3 created'),
      ('Test venues', 'Test venues'),
    ]) {
      expect(newsTitle(_update(title)), shown);
    }
    expect(
      newsTitle(_update('Lecture 4 created', kind: NewsKind.page)),
      'Lecture 4',
    );
  });

  test('Feedback begins with its first sentence', () {
    for (final (text, first) in [
      ('Hi Sam,\nClear answers. Read chapter 7.', 'Clear answers.'),
      (
        'Good work, e.g. in Question 3. More?',
        'Good work, e.g. in Question 3.',
      ),
      (
        'You lost 2.5 marks for units! See me.',
        'You lost 2.5 marks for units!',
      ),
      ('Well argued', 'Well argued'),
      ('  ', null),
      ('...', null),
    ]) {
      expect(firstSentence(text), first);
    }
  });

  test('Days are in words', () {
    final now = DateTime(2026, 10, 20, 0, 30);
    for (final (date, day) in [
      (DateTime.utc(2026, 10, 19, 22, 10), 'Today'),
      (DateTime.utc(2026, 10, 19, 21, 50), 'Yesterday'),
      (DateTime.utc(2026, 10, 14, 10), 'Wednesday'),
      (DateTime.utc(2026, 10, 13, 10), '13 Oct'),
    ]) {
      expect(newsDay(date, now), day);
    }
  });

  group('The plan', () {
    final file = _update('New content', kind: NewsKind.page);
    final letters = [for (var i = 0; i < 6; i++) _update('Letter $i')];

    test('leads with the newest thing somebody wrote or marked', () {
      final plan = NewsPlan.of([file, ...letters], (_) => true);
      expect(plan.lead, letters.first);
      expect(plan.alsoNew, [file, letters[1], letters[2]]);
      expect(plan.earlier, isEmpty);
      expect(plan.moreNew, 3);
      expect(plan.oneCourse, isTrue);
    });

    test('fills up with what is older', () {
      final plan = NewsPlan.of(letters, (item) => item == letters.first);
      expect(plan.leadIsNew, isTrue);
      expect(plan.alsoNew, isEmpty);
      expect(plan.earlier, letters.sublist(1, 4));
      expect(plan.moreNew, 0);
    });

    test('has the newest one even when nothing is new', () {
      final plan = NewsPlan.of([file], (_) => false);
      expect(plan.lead, file);
      expect(plan.leadIsNew, isFalse);
      expect(plan.oneCourse, isFalse);
      expect(NewsPlan.of(const [], (_) => true).lead, isNull);
    });
  });

  group('Under a door', () {
    const course = 'STA2005S 2026 | Linear Models';

    test('a mark always has with it what it is for', () {
      expect(DoorWords.mark(_grade('Class Test 2', '64%'), course), [
        '64% for Class Test 2',
        '64% in Linear Models',
        '64% in STA2005S',
        'All marks and feedback',
        'All marks',
      ]);
      // 64 what? Nobody knows, so the number waits until there is room to say so.
      expect(DoorWords.mark(_grade('Semester Project', '64'), course), [
        'Latest: Semester Project',
        'Latest in Linear Models',
        'Latest in STA2005S',
        'All marks and feedback',
        'All marks',
      ]);
      // Ridge doesn't invent a name.
      expect(
        AmathubaGrade.fromJson({'id': 'g', 'value': '64'}).name,
        'Assessment',
      );
      expect(
        DoorWords.mark(_grade('Assessment', '64'), course).first,
        'Latest in Linear Models',
      );
      expect(DoorWords.mark(_grade('Assessment', '64%'), ''), [
        'All marks and feedback',
        'All marks',
      ]);
      for (final value in ['', 'Not released']) {
        expect(
          DoorWords.mark(_grade('Class Test 2', value), course).first,
          'All marks and feedback',
        );
      }
      // A word is no mark "for" something.
      expect(DoorWords.mark(_grade('Attendance', 'Complete'), course), [
        'Attendance: Complete',
        'All marks and feedback',
        'All marks',
      ]);
      expect(
        DoorWords.mark(_grade('Essay', 'B+'), course).first,
        'B+ for Essay',
      );
    });

    test('a group is never only a time', () {
      for (final (name, words) in [
        (
          'Tuesdays 3-4pm, Lab 12 (if you have no laptop)',
          'Your group: Tuesdays 3-4pm',
        ),
        ('Mon 14:00', 'Your group: Mon 14:00'),
        ('5th period', 'Your group: 5th period'),
        ('Tutorial group 8', 'Tutorial group 8'),
        ('Tut 3 (Mondays)', 'Tut 3'),
        ('Team Baobab; section 2', 'Team Baobab'),
        ('12', 'Group 12'),
        ('B2', 'Group B2'),
        ('(late) Team', '(late) Team'),
        (' ', 'Your groups'),
      ]) {
        expect(groupWords(name), words);
      }
      expect(DoorWords.groupsOf(['Mon 14:00'], code: 'CSC2002S'), [
        'Your group: Mon 14:00',
        'Your group in CSC2002S',
        'Your groups',
      ]);
      expect(
        DoorWords.groupsOf(['A', 'B'], code: 'CSC2002S').first,
        '2 groups in CSC2002S',
      );
      expect(DoorWords.groupsOf(const [], open: 3).first, '3 open to join');
    });

    test('it breaks between two words, or not at all', () {
      double width(String text) => text.length.toDouble();
      expect(inTwoLines('64 for Test', 11, width), '64 for Test');
      expect(
        inTwoLines('64 for Class Test 2', 13, width),
        '64 for\nClass Test 2',
      );
      expect(inTwoLines('64 for Extraordinary', 12, width), isNull);
    });
  });

  group('The doors', () {
    setUpAll(loadGalleryFonts);

    Future<void> show(
      WidgetTester tester,
      List<CourseDoor> doors, {
      required double wide,
      double scale = 1,
    }) async {
      tester.view
        ..physicalSize = Size(wide, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: CourseDoors(doors: doors),
              ),
            ),
          ),
        ),
      );
    }

    List<CourseDoor> doors(
      List<String> marks,
      List<String> talk,
      List<String> groups, {
      ValueChanged<String>? onOpen,
    }) => [
      for (final (room, name, words) in [
        (DoorRoom.marks, 'Marks', marks),
        (DoorRoom.talk, 'Discussions', talk),
        (DoorRoom.groups, 'Groups', groups),
      ])
        (
          room: room,
          name: name,
          words: words,
          heard: DoorWords.heard(words),
          onOpen: () => onOpen?.call(name),
        ),
    ];

    /// What stands there, after checking that all of it can be read.
    List<String> read(WidgetTester tester) => [
      for (final paragraph in tester.renderObjectList<RenderParagraph>(
        find.descendant(
          of: find.byType(CourseDoors),
          matching: find.byType(RichText),
        ),
      ))
        () {
          final text = paragraph.text.toPlainText();
          expect(paragraph.didExceedMaxLines, isFalse, reason: text);
          expect(
            paragraph.getMinIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(paragraph.size.width + .5),
            reason: 'A word is broken in "$text"',
          );
          return text.replaceAll('\n', ' ');
        }(),
    ];

    testWidgets('never show a lone number, whatever has room', (tester) async {
      const courses = [
        'STA2005S 2026 | Linear Models',
        'PVL1004F 2026 | South African Private Law: System and Context',
        'CHE4049F 2026 | Electropharmacochemistry',
        'Interdisciplinary Undergraduate Orientation',
        '',
      ];
      const names = [
        'Class Test 2',
        'Semester Project',
        'Take-home examination on ownership and possession',
        'Otorhinolaryngologically',
        'Assessment',
      ];
      const groups = [
        'Tuesdays 3-4pm, Lab 12 (if you have no laptop)',
        'Interdisciplinary laboratory group for Wednesdays',
        '14:00',
        '7',
      ];
      final met = <int>{};
      for (final wide in [320.0, 360.0, 412.0]) {
        for (final scale in [1.0, 1.3, 1.6, 2.0, 3.0]) {
          for (final (i, course) in courses.indexed) {
            for (final (j, name) in names.indexed) {
              final marks = DoorWords.mark(
                _grade(name, j.isEven ? '64' : '77.5%'),
                course,
              );
              final group = DoorWords.groupsOf([
                groups[(i + j) % groups.length],
              ], code: 'CSC2002S');
              const talk = [
                ['140 new in 3 courses', '140 new'],
                ['1040 new in CSC2002S', '1040 new'],
              ];
              await show(
                tester,
                doors(marks, talk[j % 2], group),
                wide: wide,
                scale: scale,
              );
              expect(tester.takeException(), isNull);
              final why = '$name, $course at $wide x $scale';
              final said = read(tester);
              expect(said, hasLength(6), reason: why);
              for (final (words, all) in [
                (said[1], marks),
                (said[3], talk[j % 2]),
                (said[5], group),
              ]) {
                expect(all, contains(words), reason: why);
                expect(words, isNot(matches(_lone)), reason: why);
                expect(words, isNot(contains('…')), reason: why);
              }
              expect(
                said[1],
                matches(
                  RegExp(
                    r'^77\.5% (?:for|in) \w|^Latest(?::| in) \w|^All marks',
                  ),
                ),
                reason: why,
              );
              expect(said[3], contains('new'), reason: why);
              expect(
                said[5],
                matches(RegExp(r'group', caseSensitive: false)),
                reason: why,
              );
              // Which of its answers it came to, counted from the last.
              met.add(marks.length - marks.indexOf(said[1]));
            }
          }
        }
      }
      // The mark's name, its course and its code have all had their turn.
      expect(met, containsAll([5, 4, 3]));
    });

    testWidgets('the code of the course is always short enough', (
      tester,
    ) async {
      const course = 'CHE4049F 2026 | Electropharmacochemistry';
      final marks = DoorWords.mark(
        _grade('Otorhinolaryngologically', '100%'),
        course,
      );
      for (final wide in [320.0, 360.0, 412.0]) {
        for (final scale in [1.0, 1.3, 1.6, 2.0]) {
          await show(
            tester,
            doors(marks, const ['140 new'], const ['Your groups']),
            wide: wide,
            scale: scale,
          );
          expect(read(tester)[1], startsWith('100% '));
        }
      }
    });

    testWidgets('are one thing to touch each, and one to hear', (tester) async {
      final opened = <String>[];
      final handle = tester.ensureSemantics();
      for (final scale in [1.0, 2.0, 3.0]) {
        await show(
          tester,
          doors(
            const ['All marks and feedback', 'All marks'],
            const ['140 new in 3 courses', '140 new'],
            const ['Tutorial group 8', 'Your groups'],
            onOpen: opened.add,
          ),
          wide: 412,
          scale: scale,
        );
        for (final label in [
          'Marks, all marks and feedback',
          'Discussions, 140 new in 3 courses',
          'Groups, Tutorial group 8',
        ]) {
          expect(find.bySemanticsLabel(label), findsOneWidget);
        }
        expect(find.bySemanticsLabel('Marks'), findsNothing);
        opened.clear();
        for (final door in tester.widgetList(find.byType(CorridorDoor))) {
          await tester.tap(find.byWidget(door));
        }
        await tester.tap(find.text('Groups'));
        expect(opened, ['Marks', 'Discussions', 'Groups', 'Groups']);
        await tester.pumpAndSettle();
      }
      handle.dispose();
    });

    testWidgets('open under a finger, and not while the page scrolls', (
      tester,
    ) async {
      await show(
        tester,
        doors(const ['All marks'], const ['140 new'], const ['Your groups']),
        wide: 412,
      );
      bool touched() =>
          tester.widget<CorridorDoor>(find.byType(CorridorDoor).first).touched;
      final finger = await tester.startGesture(
        tester.getCenter(find.text('Marks')),
      );
      await tester.pump();
      expect(touched(), isTrue);
      await finger.moveBy(const Offset(0, -40));
      await tester.pump();
      expect(touched(), isFalse);
      await finger.up();
      await tester.pumpAndSettle();
    });
  });

  group('In every row', () {
    setUpAll(loadGalleryFonts);

    final late = DateTime.utc(2026, 10, 19, 21, 37);
    AmathubaUpdate update(NewsKind kind) => AmathubaUpdate.fromJson({
      ..._alert(
        '1',
        'Supplementary examination arrangements',
        course: 'STA2005S 2026 | Interdisciplinary Models',
        kind: kind,
      ),
      'date': late.toIso8601String(),
    });

    testWidgets('no number, time or word is broken or rounded', (tester) async {
      final now = DateTime(2026, 10, 20, 16, 10);
      for (final wide in [320.0, 360.0, 412.0]) {
        for (final scale in [1.0, 1.3, 1.6, 2.0, 3.0]) {
          for (final value in ['18.375 / 35', '52.5%', '103.5%', '64', null]) {
            tester.view
              ..physicalSize = Size(wide, 6000)
              ..devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            final grade = value == null
                ? null
                : _grade('Supplementary examination', value);
            final item = update(
              value == null ? NewsKind.letter : NewsKind.mark,
            );
            await tester.pumpWidget(
              MaterialApp(
                theme: ridgeTheme(Brightness.light),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: Scaffold(
                  body: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      UpdateRow(
                        update: item,
                        now: now,
                        grade: grade,
                        isNew: true,
                        showCourse: grade != null,
                        onTap: () {},
                      ),
                      NewsLine(
                        update: item,
                        now: now,
                        grade: grade,
                        isNew: true,
                        onOpen: () {},
                      ),
                      NewsLead(
                        update: item,
                        now: now,
                        grade: grade,
                        isNew: true,
                        onOpen: () {},
                      ),
                    ],
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final why = '$value at $wide x $scale';
            expect(tester.takeException(), isNull, reason: why);
            for (final paragraph in tester.renderObjectList<RenderParagraph>(
              find.byType(RichText),
            )) {
              final text = paragraph.text.toPlainText();
              expect(
                paragraph.getMinIntrinsicWidth(double.infinity),
                lessThanOrEqualTo(paragraph.size.width + .5),
                reason: 'Broken in "$text", $why',
              );
            }
            // "23:37" and "/ 37" stand on one line, however large they are.
            expect(find.textContaining('23:37'), findsOneWidget, reason: why);
            expect(find.text('53'), findsNothing, reason: why);
            expect(find.text('53%'), findsNothing, reason: why);
            if (value == '52.5%' || value == '18.375 / 35') {
              expect(
                find.descendant(
                  of: find.byType(MarkBadge),
                  matching: find.text('52.5%'),
                ),
                findsOneWidget,
                reason: why,
              );
            }
          }
        }
      }
    });

    test('the words don’t repeat the ring', () {
      for (final (value, detail) in [
        ('64%', null),
        ('52.5 %', null),
        ('52.46%', '52.46%'),
        ('31 / 40', '31 / 40'),
        ('64', 'Mark: 64'),
      ]) {
        expect(markDetail(_grade('Test', value)), detail);
      }
    });
  });

  group('On the tab', () {
    var alerts = <Map<String, dynamic>>[];

    Future<AmathubaOverviewController> show(
      WidgetTester tester, {
      bool still = false,
    }) async {
      SharedPreferences.setMockInitialValues({
        'amathuba.account.v1': '7',
        'amathuba.updatesSeen.v2.7': jsonEncode({
          'since': _now.subtract(const Duration(days: 2)).toIso8601String(),
          'opened': <String>[],
        }),
      });
      tester.view
        ..physicalSize = const Size(412, 1400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: still);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final controller = (await tester.runAsync(() async {
        await UpdatesSeen.instance.load();
        final api = await learningClient((request) async {
          if (request.url.path != '/graphql') return http.Response('', 404);
          final body = jsonDecode(request.body) as Map;
          return body['operationName'] == 'UpdateAlertsPage'
              ? learningResponse({
                  'data': {
                    'updateAlertsPage': {'alerts': alerts, 'next': null},
                  },
                })
              : http.Response('', 404);
        });
        final controller = AmathubaOverviewController(api, now: () => _now);
        await controller.refresh();
        return controller;
      }))!;
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => OverviewNews(
                controller: controller,
                gradeOf: (_) => null,
                onOpen: UpdatesSeen.instance.open,
                onAll: () {},
              ),
            ),
          ),
        ),
      );
      return controller;
    }

    String lead(WidgetTester tester) =>
        tester.widget<NewsLead>(find.byType(NewsLead)).update.message;

    /// How far the title stands above the name on the envelope.
    double out(WidgetTester tester, String title) =>
        tester.getTopLeft(find.text('Parallel Programming')).dy -
        tester.getTopLeft(find.text(title)).dy;

    testWidgets('nothing moves up under the finger that opened the first', (
      tester,
    ) async {
      alerts = [_alert('1', 'Test venues'), _alert('2', 'Slides')];
      await show(tester);
      await tester.pumpAndSettle();
      expect(find.text('What’s new'), findsOneWidget);
      expect(find.text('Also new'), findsOneWidget);

      await tester.tap(find.text('Test venues'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(lead(tester), 'Test venues');
      expect(find.text('Also new'), findsOneWidget);

      // By now its page covers all of this.
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(lead(tester), 'Slides');
      expect(find.text('Also new'), findsNothing);
      expect(find.text('Earlier'), findsOneWidget);
      expect(
        tester.widget<NewsLine>(find.byType(NewsLine)).update.message,
        'Test venues',
      );

      await tester.tap(find.text('Slides'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Latest news'), findsOneWidget);
      expect(find.text('New'), findsNothing);
    });

    for (final still in [false, true]) {
      testWidgets(
        still
            ? 'without motion a new letter is simply there'
            : 'only a letter that has just come slides out of its envelope',
        (tester) async {
          alerts = [_alert('1', 'Test venues')];
          final controller = await show(tester, still: still);
          final first = out(tester, 'Test venues');
          await tester.pumpAndSettle();
          expect(out(tester, 'Test venues'), first);

          alerts = [
            _alert('2', 'Slides', age: const Duration(minutes: 5)),
            ...alerts,
          ];
          await tester.runAsync(controller.refresh);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 40));
          expect(lead(tester), 'Slides');
          final begin = out(tester, 'Slides');
          await tester.pumpAndSettle();
          expect(out(tester, 'Slides') - begin, still ? 0 : greaterThan(30));

          // The next one was here all the time.
          await tester.tap(find.text('Slides'));
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(milliseconds: 40));
          expect(lead(tester), 'Test venues');
          final next = out(tester, 'Test venues');
          await tester.pumpAndSettle();
          expect(out(tester, 'Test venues'), next);
        },
      );
    }

    testWidgets('a course without a code has only its name', (tester) async {
      alerts = [
        _alert(
          '1',
          'Looking for a tutor?',
          course: 'Science Undergraduate 2026',
        ),
      ];
      await show(tester);
      await tester.pumpAndSettle();
      expect(find.text('Science Undergraduate 2026'), findsOneWidget);
      expect(find.text(''), findsNothing);
    });
  });
}
