import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/data/study/mark_plan.dart';
import 'package:ridge/data/amathuba/amathuba_overview.dart';
import 'package:ridge/data/personal/personal_models.dart' show campusInstant;
import 'package:ridge/features/amathuba/amathuba_marks_page.dart';
import 'package:ridge/features/amathuba/courses/amathuba_course_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/amathuba_fixtures.dart';
import '../support/course_marks_fixture.dart';
import 'gallery.dart';

/// Answers with [marks], or not at all.
Future<AmathubaClient> _client(
  List<MadeUpMark>? marks, {
  Completer<void>? wait,
}) => learningClient((request) async {
  if (request.url.path != '/graphql') return learningResponse([]);
  final asked = jsonDecode(request.body) as Map;
  if (asked['operationName'] == 'UserGrades') {
    await wait?.future;
    if (marks == null) return http.Response('', 503);
    return learningResponse({
      'data': {
        'userGrades': [
          for (final (id, name, value, feedback) in marks)
            {
              'id': id,
              'name': name,
              'value': value,
              if (feedback.isNotEmpty) 'feedback': {'text': feedback},
            },
        ],
      },
    });
  }
  return learningResponse({
    'data': {
      'updateAlertsPage': {'alerts': [], 'next': null},
    },
  });
});

/// Requests finish outside the test's own clock.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 60));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 4)),
    );
  }
  await tester.pumpAndSettle();
}

final _news = [
  announced('m5', 'Class test 1', 1),
  announced('m3', 'Assignment 3', 6),
  announced('m2', 'Assignment 2', 21),
];

/// The Marks tab of a course, with room for all of it.
Future<void> _course(
  WidgetTester tester,
  Brightness brightness,
  List<MadeUpMark>? marks, {
  MarkPlan? plan,
  List<AmathubaUpdate> updates = const [],
  Set<String> fresh = const {},
  Size size = phone,
  double text = 1,
  AmathubaCourse? course,
  DateTime? now,
}) async {
  final (client, fixture) = (await tester.runAsync(
    () async => (
      await _client(marks),
      await marksFixture(plan: plan, updates: updates, fresh: fresh, now: now),
    ),
  ))!;
  await pumpGallery(
    tester,
    AmathubaCoursePage(
      course: course ?? marksCourse,
      client: client,
      store: fixture.store,
      initialTab: 3,
    ),
    brightness: brightness,
    size: size,
    textScale: text,
    builder: fixture.builder,
    settle: false,
  );
  await _settle(tester);
}

Future<void> _marks(
  WidgetTester tester,
  Brightness brightness, {
  MarkPlan? plan,
  List<MadeUpCourse> courses = fiveCourses,
  Set<int> failing = const {},
  Map<int, Future<void>> waiting = const {},
  bool newest = true,
  Size size = phone,
  double text = 1,
  bool settle = true,
}) async {
  final (overview, fixture) = (await tester.runAsync(() async {
    final client = await allMarksClient(
      courses: courses,
      failing: failing,
      waiting: waiting,
      newest: newest,
    );
    final overview = AmathubaOverviewController(
      client,
      now: () => campusInstant(marksNow),
    );
    await overview.refresh();
    return (overview, await marksFixture(plan: plan));
  }))!;
  addTearDown(overview.dispose);
  await pumpGallery(
    tester,
    AmathubaMarksPage(overview: overview, store: fixture.store),
    brightness: brightness,
    size: size,
    textScale: text,
    builder: fixture.builder,
    settle: false,
  );
  if (settle) return _settle(tester);
  // What loads has a sheen that never ends.
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 80));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 4)),
    );
  }
}

void main() {
  setUpAll(loadGalleryFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (name, marks, plan, tall) in [
    ('plain', plainMarks, null, 1240.0),
    ('seen', plainMarks, null, 700.0),
    ('weighed', plainMarks, weighed, 1500.0),
    ('finished', plainMarks, finished, 892.0),
    ('steep', plainMarks, steep, 892.0),
    ('ahead', const <MadeUpMark>[], ahead, 1000.0),
    ('fine', manyMarks, fine, 892.0),
    ('many', manyMarks, null, 892.0),
    ('one', oneMark, null, 892.0),
    ('words', wordMarks, null, 892.0),
    ('odd', oddMarks, null, 1240.0),
    ('long', longMarks, null, 1400.0),
    ('none', const <MadeUpMark>[], null, 892.0),
    ('failed', null, null, 892.0),
  ]) {
    galleryTest('course $name', (tester, brightness, look) async {
      await _course(
        tester,
        brightness,
        marks,
        plan: plan,
        updates: _news,
        fresh: name == 'seen' ? {} : {'m5'},
        size: Size(412, tall),
      );
      await shoot(tester, 'marks-$name-$look');
    });
  }

  galleryTest('course closed', (tester, brightness, look) async {
    await _course(
      tester,
      brightness,
      const [],
      course: AmathubaCourse.fromJson({
        'organization': {
          'id': graphId(5),
          'name': 'STA2005S 2026 | Linear Models',
          'code': 'STA2005S_2026',
          'homeUrl': 'https://amathuba.uct.ac.za/d2l/home/5',
          'hasGradesEnabled': false,
          'isActive': true,
        },
      }),
    );
    await shoot(tester, 'marks-closed-$look');
  });

  galleryTest('course chosen', (tester, brightness, look) async {
    await _course(
      tester,
      brightness,
      plainMarks,
      plan: weighed,
      size: const Size(412, 700),
    );
    tester
        .widget<Semantics>(
          find.byWidgetPredicate(
            (w) =>
                w is Semantics &&
                (w.properties.label ?? '').startsWith('Assignments, 84.7%'),
          ),
        )
        .properties
        .onTap!();
    await tester.pumpAndSettle();
    await shoot(tester, 'marks-chosen-$look');
  });

  galleryTest('course loading', (tester, brightness, look) async {
    final wait = Completer<void>();
    final (client, fixture) = (await tester.runAsync(
      () async => (await _client(plainMarks, wait: wait), await marksFixture()),
    ))!;
    await pumpGallery(
      tester,
      AmathubaCoursePage(
        course: marksCourse,
        client: client,
        store: fixture.store,
        initialTab: 3,
      ),
      brightness: brightness,
      builder: fixture.builder,
      settle: false,
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 4)),
      );
    }
    await shoot(tester, 'marks-loading-$look');
    wait.complete();
    await _settle(tester);
  });

  for (final (name, id) in [
    ('letter', 'm3'),
    ('points', 'm5'),
    ('word', 'm4'),
  ]) {
    galleryTest('mark $name', (tester, brightness, look) async {
      await _course(
        tester,
        brightness,
        plainMarks,
        plan: weighed,
        updates: _news,
        fresh: {'m5'},
        size: const Size(412, 1900),
      );
      await tester.tap(find.byKey(ValueKey(id)));
      tester.view.physicalSize = phone * 2;
      await tester.pumpAndSettle();
      await shoot(tester, 'mark-$name-$look');
    });
  }

  for (final (name, plan, newest, failing) in [
    ('all', null, true, <int>{}),
    ('all-weighed', weighed, true, <int>{}),
    ('all-failed', null, true, {1, 2, 3, 4, 5}),
    ('all-early', null, false, <int>{}),
  ]) {
    galleryTest('marks $name', (tester, brightness, look) async {
      await _marks(
        tester,
        brightness,
        plan: plan,
        newest: newest,
        failing: failing,
        size: const Size(412, 1160),
      );
      await shoot(tester, 'marks-$name-$look');
    });
  }

  for (final (name, courses, failing, plan) in [
    ('one', eightCourses.take(1).toList(), <int>{}, null),
    ('two', eightCourses.take(2).toList(), <int>{}, null),
    ('eight', eightCourses, <int>{}, null),
    ('nine', nineCourses, <int>{}, weighed),
    ('failed', eightCourses, {2, 3}, null),
  ]) {
    for (final size in [const Size(412, 1400), const Size(360, 1400)]) {
      galleryTest('by course $name ${size.width}', (
        tester,
        brightness,
        look,
      ) async {
        await _marks(
          tester,
          brightness,
          courses: courses,
          failing: failing,
          plan: plan,
          newest: false,
          size: size,
        );
        await shoot(tester, 'by-$name-${size.width.round()}-$look');
        expect(tester.takeException(), isNull);
      });
    }
  }

  galleryTest('by course large and wide', (tester, brightness, look) async {
    for (final (name, size, text) in [
      ('text', const Size(360, 1700), 1.5),
      ('huge', const Size(360, 2200), 2.0),
      ('small', const Size(320, 1700), 1.0),
      ('tablet', tablet, 1.0),
    ]) {
      await _marks(
        tester,
        brightness,
        courses: nineCourses,
        plan: weighed,
        newest: false,
        size: size,
        text: text,
      );
      await shoot(tester, 'by-$name-$look');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  // Marks come one after another. Then those without a number go to the end.
  galleryTest('by course arriving', (tester, brightness, look) async {
    final first = Completer<void>(), rest = Completer<void>();
    await _marks(
      tester,
      brightness,
      courses: eightCourses,
      newest: false,
      waiting: {
        for (final (id, _, _, _) in eightCourses)
          id: id == 1 ? first.future : rest.future,
      },
      size: const Size(412, 1160),
      settle: false,
    );
    await shoot(tester, 'by-arrive-0-$look');
    for (final (i, wait) in [first, rest].indexed) {
      wait.complete();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
      for (final time in [100, 200, 600]) {
        await tester.pump(Duration(milliseconds: time == 600 ? 400 : 100));
        await shoot(tester, 'by-arrive-${i + 1}-$time-$look');
      }
    }
    expect(tester.takeException(), isNull);
  });

  // Everything again on the smallest phone, with large text, and on a tablet.
  for (final (device, size, text) in [
    ('small', const Size(320, 1100), 1.0),
    ('text', const Size(360, 1500), 1.5),
    ('huge', const Size(360, 1700), 2.0),
    ('tablet', tablet, 1.0),
  ]) {
    galleryTest('$device long names', (tester, brightness, look) async {
      await _course(tester, brightness, longMarks, size: size, text: text);
      await shoot(tester, 'marks-$device-long-$look');
      expect(tester.takeException(), isNull);
    });
    for (final (name, plan) in [('weighed', weighed), ('plain', null)]) {
      galleryTest('$device $name', (tester, brightness, look) async {
        await _course(
          tester,
          brightness,
          plainMarks,
          plan: plan,
          updates: _news,
          fresh: {'m5'},
          size: size,
          text: text,
        );
        await shoot(tester, 'marks-$device-$name-$look');
        expect(tester.takeException(), isNull);
        final row = find.byKey(const ValueKey('m3'));
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tap(row, warnIfMissed: false);
        await tester.pumpAndSettle();
        await shoot(tester, 'mark-$device-$name-$look');
      });
    }
    galleryTest('$device marks page', (tester, brightness, look) async {
      await _marks(tester, brightness, plan: weighed, size: size, text: text);
      await shoot(tester, 'marks-$device-all-$look');
    });
  }
}
