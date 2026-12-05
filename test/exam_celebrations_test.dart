import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/core/exam_celebrations.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

StudentEvent paper({
  String start = '2027-12-08T09:00:00+02:00',
  String? end = '2027-12-08T11:15:00+02:00',
  String room = 'Example Hall',
  String course = 'ABC1234S',
  String number = '1',
  String calendar = 'Examinations',
}) => StudentEvent.fromJson({
  'description1': '$course Exam',
  'courseCode': course,
  'description2': '$course Paper $number',
  'description3': 'Example subject\n$room',
  'start': start,
  'end': ?end,
}, calendar: calendar);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late StudentPortal portal;
  late ExamCelebrations celebrations;
  final now = DateTime.utc(2027, 12, 10, 8);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    portal = StudentPortal()
      ..authenticated = true
      ..personId = 'example-account';
    celebrations = ExamCelebrations(prefs, portal);
  });
  tearDown(() => portal.dispose());
  test(
    'the same completed exam celebrates once, including after an app restart',
    () async {
      expect(await celebrations.claim(paper(), now), isTrue);
      expect(await celebrations.claim(paper(), now), isFalse);
      SharedPreferences.resetStatic();
      final restored = await SharedPreferences.getInstance();
      expect(
        await ExamCelebrations(restored, portal).claim(paper(), now),
        isFalse,
      );
    },
  );
  test(
    'simultaneous openings cannot claim the same celebration twice',
    () async {
      final results = await Future.wait([
        celebrations.claim(paper(), now),
        celebrations.claim(paper(), now),
      ]);
      expect(results.where((value) => value), hasLength(1));
    },
  );
  test('each paper and sitting gets its own receipt, account scoped', () async {
    expect(await celebrations.claim(paper(), now), isTrue);
    expect(await celebrations.claim(paper(number: '2'), now), isTrue);
    portal.personId = 'another-example-account';
    expect(await celebrations.claim(paper(), now), isTrue);
    portal.personId = 'example-account';
    expect(await celebrations.claim(paper(), now), isFalse);
  });
  test(
    'venue or duration corrections do not replay a completed exam',
    () async {
      expect(await celebrations.claim(paper(), now), isTrue);
      expect(
        await celebrations.claim(
          paper(room: 'Updated Hall', end: '2027-12-08T12:00:00+02:00'),
          now,
        ),
        isFalse,
      );
    },
  );
  test('future, in-progress, and unknown-end exams do not celebrate', () async {
    expect(
      await celebrations.claim(paper(), DateTime.utc(2027, 12, 8, 6)),
      isFalse,
    );
    expect(
      await celebrations.claim(paper(), DateTime.utc(2027, 12, 8, 8)),
      isFalse,
    );
    expect(await celebrations.claim(paper(end: null), now), isFalse);
    expect(prefs.getKeys(), isEmpty);
  });
  test('signed-out or unidentified accounts cannot create receipts', () async {
    portal.authenticated = false;
    expect(await celebrations.claim(paper(), now), isFalse);
    portal.authenticated = true;
    portal.personId = null;
    expect(await celebrations.claim(paper(), now), isFalse);
    expect(prefs.getKeys(), isEmpty);
  });
  test(
    'receipts persist only opaque digests, without timetable details',
    () async {
      await celebrations.claim(paper(), now);
      final key = prefs.getKeys().single;
      expect(
        RegExp(r'^examCelebration\.v1\.[a-f0-9]{64}$').hasMatch(key),
        isTrue,
      );
      expect(prefs.get(key), isTrue);
    },
  );
}
