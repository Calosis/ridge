import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/portal/student_models.dart';

import '../support/exam_day_fixtures.dart';
import '../support/exam_day_pages.dart';
import 'gallery.dart';

typedef _Scene = ({
  DateTime now,
  List<StudentEvent> exams,
  StudentSession session,
  Duration age,
  List<StudentEvent> events,
  String? rules,
});

final _day = DateTime.utc(2026, 10, 20);
final _one = [
  examOn('2026-10-20'),
  examOn(
    '2026-10-28',
    code: 'MAM2000W',
    subject: 'Advanced calculus',
    venue: 'Kramer',
    seat: '88',
  ),
];

_Scene _scene(
  DateTime now, {
  List<StudentEvent>? exams,
  StudentSession session = StudentSession.active,
  Duration age = const Duration(hours: 2, minutes: 5),
  List<StudentEvent> events = const [],
  String? rules = examRulesText,
}) => (
  now: now,
  exams: exams ?? _one,
  session: session,
  age: age,
  events: events,
  rules: rules,
);

final _scenes = <String, _Scene>{
  'eve': _scene(DateTime.utc(2026, 10, 19, 19, 5)),
  // There is still a class before the evening is free.
  'eve-class': _scene(
    DateTime.utc(2026, 10, 19, 17, 10),
    events: [
      StudentEvent.fromJson({
        'desc1': 'INF2011S/WKS',
        'courseCode': 'INF2011S',
        'start': '2026-10-19T18:00:00+02:00',
        'end': '2026-10-19T19:30:00+02:00',
        'locationDescription': 'Kramer',
      }, calendar: 'Class timetable'),
    ],
  ),
  'lab': _scene(
    DateTime.utc(2026, 10, 20, 11, 5),
    exams: [
      examOn(
        '2026-10-20',
        from: '14:00',
        to: '16:15',
        venue: 'Computer Lab 2',
        seat: '14',
      ),
    ],
  ),
  'online': _scene(
    DateTime.utc(2026, 10, 19, 19, 5),
    exams: [examOn('2026-10-20', venue: 'Online', seat: 'N/A')],
    rules: null,
  ),
  'no-rules': _scene(DateTime.utc(2026, 10, 20, 6, 50), rules: null),
  'morning': _scene(DateTime.utc(2026, 10, 20, 6, 50)),
  'two': _scene(
    DateTime.utc(2026, 10, 20, 6, 50),
    exams: [
      examOn('2026-10-20'),
      examOn(
        '2026-10-20',
        code: 'STA2004F',
        subject: 'Statistical theory and inference',
        from: '14:00',
        to: '16:15',
        seat: '1047',
      ),
    ],
  ),
  'no-seat': _scene(
    DateTime.utc(2026, 10, 19, 19, 5),
    exams: [examOn('2026-10-20', seat: 'N/A')],
  ),
  'offline': _scene(
    DateTime.utc(2026, 10, 20, 7, 25),
    session: StudentSession.unconfirmed,
    age: const Duration(days: 3),
  ),
  'late': _scene(DateTime.utc(2026, 10, 20, 8, 5)),
  'writing': _scene(DateTime.utc(2026, 10, 20, 9, 40)),
  'after': _scene(DateTime.utc(2026, 10, 20, 11, 30)),
};

void main() {
  setUpAll(loadGalleryFonts);

  for (final MapEntry(key: name, value: scene) in _scenes.entries) {
    galleryTest('Exam day, $name', (tester, brightness, look) async {
      final store = await examDayStore(
        tester,
        now: scene.now,
        exams: scene.exams,
        session: scene.session,
        age: scene.age,
        rules: scene.rules,
      );
      await pumpGallery(
        tester,
        examDayHome(store, scene.now, events: scene.events),
        brightness: brightness,
      );
      await shoot(tester, 'home-$name-$look');
      await tester.pumpWidget(const SizedBox());
      await pumpGallery(
        tester,
        examDayPage(store, scene.now, day: _day),
        brightness: brightness,
      );
      await shoot(tester, 'page-$name-$look');
      await tester.pumpWidget(const SizedBox());
      await pumpGallery(
        tester,
        examDayPage(store, scene.now, day: _day),
        brightness: brightness,
        size: const Size(412, 2900),
      );
      await shoot(tester, 'whole-$name-$look');
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final MapEntry(key: device, value: spec) in galleryDevices.entries) {
    galleryTest('Exam day on $device', (tester, brightness, look) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: spec.text > 1);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final scene = _scenes['two']!;
      final store = await examDayStore(
        tester,
        now: scene.now,
        exams: scene.exams,
      );
      for (final (name, page) in [
        ('home', examDayHome(store, scene.now)),
        ('page', examDayPage(store, scene.now)),
      ]) {
        await pumpGallery(
          tester,
          page,
          brightness: brightness,
          size: spec.size,
          insets: spec.insets,
          textScale: spec.text,
        );
        await shoot(tester, 'on-$device-$name-$look');
        final scroll = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        for (var at = 200.0; at < scroll.maxScrollExtent; at += 200) {
          scroll.jumpTo(at);
          await tester.pump();
          expect(tester.takeException(), isNull);
        }
        scroll.jumpTo(scroll.maxScrollExtent);
        await tester.pumpAndSettle();
        await shoot(tester, 'on-$device-$name-end-$look');
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
