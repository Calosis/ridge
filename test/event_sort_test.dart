import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/campus_info/campus_events.dart';
import 'package:ridge/data/campus_info/event_sort.dart';
import 'package:ridge/features/campus_info/event_pictures.dart';
import 'package:ridge/features/today/coming_kind.dart';
import 'package:ridge/features/today/today_facts.dart';
import 'package:ridge/ui/landscape/posters/poster_painter.dart';

void main() {
  /// The shapes in which UCT's calendar had 17 events in one week, with other
  /// words: the title, what the calendar says under it, and what it is.
  const calendar = <(String, String, EventSort?)>[
    (
      'Invented Ethics Forum',
      'Join us the first Tuesday of every month as we present and discuss '
          'cases from the wards.',
      EventSort.talk,
    ),
    (
      'UCT Robot Building Camp 2031: Applications open',
      'A free two-week residential camp for 30 students from all faculties.',
      EventSort.course,
    ),
    ('Introduction to Village Care', 'Dept of Invented Medicine (DIM)', null),
    ('Applied Neighbourhood Counselling', '', null),
    (
      'Advanced arbitration practice: Rule 99 and river courts',
      'This specialist thirty-hour advanced arbitration course equips '
          'practitioners with practical skills.',
      EventSort.course,
    ),
    (
      'Harbour markets: Legal aspects of boat transactions',
      'The six-hour remote short course bridges the gap between training on '
          'paper and practice.',
      EventSort.course,
    ),
    ('Basic Listening Skills', 'Dept. of Invented Health', EventSort.course),
    (
      'Surveying: A practical introduction',
      'In this ten-hour remote short course you will be introduced to the '
          'basics of surveying.',
      EventSort.course,
    ),
    ('Basic Sleep Counselling', 'Dept. of Invented Health', null),
    (
      'Money matters for garden societies',
      'This four-hour remote short course is essential for anyone who owns a '
          'garden.',
      EventSort.course,
    ),
    (
      'Using maps responsibly in practice',
      'This four-hour remote short course for professionals explores how maps '
          'work.',
      EventSort.course,
    ),
    (
      'Mastering the harbour complaints process',
      'This two-hour remote short course, presented over two days, is '
          'designed for beginners.',
      EventSort.course,
    ),
    (
      'How the Tree Act applies to gardens',
      'With this two-hour remote short course, you will learn to read the act.',
      EventSort.course,
    ),
    ('Neighbourly First Aid', 'Dept. of Invented Health', null),
    (
      'Kindness Informed Practice',
      'This program is designed to equip nurses with the knowledge they need.',
      EventSort.course,
    ),
    (
      'Excellence in Garden Design and Tree Care Course',
      'Trees in the Western Cape',
      EventSort.course,
    ),
    ('Complete Hearing Testing', 'Dept. of Invented Health', null),
  ];

  for (final (title, summary, sort) in calendar) {
    test('$title: ${sort?.name ?? 'not said'}', () {
      expect(eventSort(title, summary: summary), sort);
    });
  }

  test('The title says it', () {
    for (final (title, sort) in const [
      ('Inaugural lecture: Rivers and people', EventSort.talk),
      ('Spring concert of the invented college', EventSort.concert),
      ('Career fair 2031', EventSort.fair),
      ('Exhibition: Drawings from the coast', EventSort.exhibition),
      ('Intervarsity rugby on the green mile', EventSort.sport),
      ('First-year orientation', EventSort.term),
      ('Lectures begin', EventSort.term),
      ('Last day of lectures', EventSort.term),
      ('Graduation ceremonies', EventSort.term),
      ('Last day to change your courses', EventSort.closing),
      ('Bursary applications close', EventSort.closing),
      ('Workshop registration closes', EventSort.closing),
      ('Class test 2', EventSort.test),
      ('Exams begin', EventSort.exam),
    ]) {
      expect(eventSort(title), sort, reason: title);
    }
  });

  test('A word that means something else brings no wrong picture', () {
    for (final title in const [
      'Race and belonging in the city',
      'Working in concert with our partners',
      'Sexual orientation and the law',
      'Fair pay for all',
      'Solar panels on campus',
      'A match for the future',
      'Contest of ideas',
      'Campus clean-up',
      // Two of them at once: nobody can tell.
      'Exhibition opening and workshop',
      'The economics of rugby: public lecture',
      'Something quite different',
      '',
    ]) {
      expect(eventSort(title), isNull, reason: title);
    }
  });

  test('A summary only counts where it says what the event is', () {
    for (final summary in const [
      'After the concert last year, everybody asked for more.',
      'You will meet people from the short course and the exhibition.',
      'Our students also run a career fair. Read about their skills.',
    ]) {
      expect(eventSort('An evening out', summary: summary), isNull);
    }
    expect(
      eventSort('An evening out', summary: 'This choral concert is free.'),
      EventSort.concert,
    );
    // The title is stronger.
    expect(
      eventSort('An evening lecture', summary: 'This concert is free.'),
      EventSort.talk,
    );
    expect(
      eventSort('Reading well', category: 'Savvy Reader Workshops'),
      EventSort.course,
    );
  });

  test('In the student’s own calendar a test is a test', () {
    expect(ownSort('MAM2000W Test 2'), EventSort.test);
    expect(ownSort('Quiz'), EventSort.test);
    expect(ownSort('Essay due'), EventSort.closing);
    expect(ownSort('Hand-in: lab report'), EventSort.closing);
    expect(ownSort('Dinner with Thandi'), isNull);
    expect(eventSort('Test your hearing'), isNull);
  });

  test('Each date gets its poster', () {
    final day = DateTime.utc(2031, 4, 7);
    ComingDate holiday(String name) => ComingHoliday(day, name, last: day);
    ComingDate own(String title, {bool isExam = false}) =>
        ComingOther(day, title, detail: '', source: 0, isExam: isExam);
    for (final (date, kind) in [
      (holiday('Christmas Day'), PosterKind.festive),
      (holiday('Day of Goodwill'), PosterKind.festive),
      (holiday('New Year’s Day'), PosterKind.newYear),
      (holiday('Heritage Day'), PosterKind.braai),
      (holiday('Day of Reconciliation'), PosterKind.holiday),
      (holiday('A new public holiday'), PosterKind.holiday),
      (own('Drawing', isExam: true), PosterKind.exam),
      (own('Test 1'), PosterKind.test),
      (own('Call home'), PosterKind.plain),
      (
        ComingEvent(
          CampusEvent(
            title: 'Rivers and people',
            page: Uri.parse('https://example.org/rivers'),
            first: day,
            last: day,
            summary: 'This lecture is free.',
          ),
        ),
        PosterKind.talk,
      ),
    ]) {
      expect(comingKind(date), kind, reason: date.title);
    }
  });

  group('Several in a row', () {
    ({PosterKind kind, String title}) course(String title) =>
        (kind: PosterKind.course, title: title);

    test('do not look the same', () {
      final variants = posterVariants([
        course('Surveying'),
        course('Surveying'),
        (kind: PosterKind.plain, title: 'A walk'),
        course('Garden design'),
        (kind: PosterKind.plain, title: 'A walk'),
      ]);
      expect({variants[0], variants[1], variants[3]}, {0, 1, 2});
      expect({variants[2], variants[4]}, {0, 1});
      // With more of them than pictures it begins again.
      final many = posterVariants(List.filled(7, course('Surveying')));
      expect(many, everyElement(inInclusiveRange(0, 2)));
      for (var i = 1; i < many.length; i++) {
        expect(many[i], isNot(many[i - 1]));
      }
    });

    test('keep the picture that suits them', () {
      expect(posterVariants([course('Using AI in practice')]), [0]);
      expect(posterVariants([course('Surveying')]), isNot([0]));
      expect(
        posterVariants([course('Surveying')]),
        posterVariants([course('Surveying')]),
      );
    });
  });
}
