import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/start/registration_page.dart';
import 'package:ridge/data/start/start_dates.dart';
import 'package:ridge/data/start/start_pages.dart';

import 'support/practical_fixtures.dart' show uctTemplate;
import 'support/start_fixtures.dart';

DateTime _day(int month, int day, [int year = 2027]) =>
    DateTime.utc(year, month, day);

LiveReply _reply(String page, [String host = 'uct.ac.za']) => LiveReply.text(
  page,
  address: 'https://$host/students/example',
  checkedAt: startNow.subtract(const Duration(hours: 2)),
);

RegistrationPage _read(String page, RegistrationPart part, [int year = 2027]) =>
    readRegistration(_reply(page)).forPart(part, year);

const _first = RegistrationPart.firstYears;
const _returning = RegistrationPart.returning;
const _post = RegistrationPart.postgraduates;

void main() {
  group('Dates in a text', () {
    List<StartSpan> read(String text) => datesIn(text, year: 2027);

    test('as UCT prints them', () {
      expect(read('4\u00a0February 2027'), [StartSpan(_day(2, 4), _day(2, 4))]);
      expect(read('11-30 January 2027').single.first, _day(1, 11));
      expect(
        read('From 20 January to 05 February 2027').single,
        StartSpan(_day(1, 20), _day(2, 5)),
      );
      expect(
        read('18 January 2027 – 05 February 2027').single.last,
        _day(2, 5),
      );
      expect(read('From around 13 January 2027').single.from, isTrue);
      expect(read('Wed 20 Jan – Fri 29 Jan').single.last, _day(1, 29));
      expect(read('Tues 02 Feb').single.first, _day(2, 2));
    });

    test('over the new year', () {
      expect(
        read('14 December – 8 January 2027').single,
        StartSpan(_day(12, 14, 2026), _day(1, 8)),
      );
    });

    test('a weekday that does not fit is from another year', () {
      expect(read('Mon 02 Feb'), isEmpty);
      expect(read('Friday 29 January 2027'), hasLength(1));
      expect(read('Thursday 29 January 2027'), isEmpty);
    });

    test('without a year or a weekday it is only a guess', () {
      expect(read('Week of 8 Feb').single.sure, isFalse);
      expect(read('Wed 27 Jan').single.sure, isTrue);
    });

    test('leaves out what is not a day', () {
      expect(read('(except 27 Jan)'), isEmpty);
      expect(read('31 February 2027'), isEmpty);
      expect(read('Room 12 March Building'), hasLength(1));
      expect(read('Call 021 650 2027'), isEmpty);
    });

    test('years, but not those in an address', () {
      expect(yearsIn('Orientation Programme, 2027'), {2027});
      expect(yearsIn('/files/guide-2026.pdf'), isEmpty);
    });
  });

  group('A faculty’s registration', () {
    test('with a table for each part of the students', () {
      final first = _read(sciencePage(), _first);
      expect(first.span, StartSpan(_day(2, 4), _day(2, 4)));
      expect(first.depends, isFalse);
      expect(first.rows.single.who, ['All new BSc students']);
      expect(first.rows.single.how, contains('PeopleSoft'));
      // It stands among the notes for returning students, and is for all.
      expect(first.deadline, _day(2, 5));

      final returning = _read(sciencePage(), _returning);
      expect(returning.span, StartSpan(_day(1, 20), _day(2, 5)));
      expect(returning.depends, isTrue);
      expect(returning.rules.last.text, contains('late registration penalty'));

      expect(_read(sciencePage(), _post).span!.from, isTrue);
    });

    test('rows that are about something else have no part in the days', () {
      final returning = _read(commercePage(), _returning);
      expect(returning.rows, hasLength(4));
      expect(returning.span, StartSpan(_day(1, 11), _day(2, 5)));
      expect(returning.deadline, _day(2, 12));
      expect(_read(commercePage(), _first).span!.first, _day(1, 29));
    });

    test('the same line for many programmes is one', () {
      final first = _read(engineeringPage(), _first);
      expect(first.rows, hasLength(1));
      expect(first.rows.single.who, hasLength(3));
      expect(first.rules.single.text, 'No late registration will be allowed.');

      final returning = _read(engineeringPage(), _returning);
      expect(returning.rows.single.dates, hasLength(2));
      expect(returning.span, StartSpan(_day(1, 18), _day(1, 27)));
      expect(
        returning.rows.single.printedIn(2027),
        '18 January (SEAT), 27 January (PeopleSoft)',
      );
      expect(returning.rows.single.printedIn(2028), contains('January 2027'));
    });

    test('a guide goes to those its name is for', () {
      List<String> guides(RegistrationPart part) => [
        for (final guide in _read(commercePage(), part).guides)
          guide.link.label,
      ];
      expect(guides(_first), [contains('1st Year'), contains('Undergraduate')]);
      expect(guides(_returning), [contains('Undergraduate')]);
      expect(guides(RegistrationPart.postgraduates), [contains('GSB')]);
    });

    test('a last day inside a note, and a day from which on it is open', () {
      final first = _read(healthPage(), _first);
      expect(first.deadline, _day(2, 12));
      expect(first.opens, isTrue);
      expect(first.rows.single.note, isNot(contains('deadline')));
      expect(first.rules.single.text, contains('deadline'));
    });

    test('a column for the cohort, and days without a year', () {
      final first = _read(humanitiesPage(), _first);
      expect(first.span, StartSpan(_day(1, 27), _day(2, 5)));
      expect(
        first.rows.where((row) => row.isUnclear).single.who.first,
        'BA (SP)',
        reason: 'Its weekday is that of another year',
      );
      expect(first.rows.any((row) => row.who.contains('Returning')), isFalse);
      expect(
        _read(humanitiesPage(), _returning).span,
        StartSpan(_day(1, 20), _day(2, 2)),
      );
      expect(_read(humanitiesPage(), _post).rows, isEmpty);
    });

    test('a row for others than its heading, and orientation', () {
      final first = _read(lawPage(), _first);
      expect(first.span, StartSpan(_day(2, 3), _day(2, 3)));
      expect(first.orientation.single.dates.single.first, _day(2, 2));
      expect(_read(lawPage(), _returning).rows, hasLength(2));
      expect(_read(lawPage(), _post).orientation, hasLength(1));
    });

    test('a page of last year has nothing for this one', () {
      for (final page in [
        sciencePage(2026),
        commercePage(2026),
        engineeringPage(2026),
        healthPage(2026),
        lawPage(2026),
      ]) {
        for (final part in RegistrationPart.values) {
          final read = _read(page, part);
          expect(read.span, isNull);
          expect(read.rows, isEmpty);
          expect(read.deadline, isNull);
          expect(read.orientation, isEmpty);
          expect(read.rules.where((rule) => rule.by != null), isEmpty);
        }
      }
      // Without years, every weekday is a wrong one two years on.
      expect(
        readRegistration(
          LiveReply.text(
            humanitiesPage(),
            address: 'https://uct.ac.za/students/example',
            checkedAt: DateTime.utc(2027, 12, 20),
          ),
        ).forPart(_first, 2028).span,
        isNull,
      );
    });

    test('a page that was built anew is not read', () {
      expect(
        () => readRegistration(
          _reply(uctTemplate('<p>Registration has moved to our new site.</p>')),
        ),
        throwsFormatException,
      );
      expect(
        () => readRegistration(
          _reply(
            uctTemplate(
              '<h3>First-year students</h3>'
              '${startTable(['When', 'Who'], [
                ['4 February 2027', 'Everybody'],
              ])}',
            ),
          ),
        ),
        throwsFormatException,
      );
    });
  });

  group('The other pages', () {
    test('dates for all faculties', () {
      final dates = readRegistrationDates(_reply(registrationPage()));
      expect(dates.year, 2027);
      expect(dates.orientation, StartSpan(_day(1, 25), _day(2, 5)));
      expect(dates.reception!.last, _day(2, 1));
      expect(dates.online!.first, _day(1, 18));
      expect(dates.classes!.first, _day(2, 8));

      expect(readRegistrationDates(_reply(registrationPage(2026))).year, 2026);
      expect(
        readRegistrationDates(
          _reply(
            registrationPage().replaceFirst(
              '25 January – 05 February 2027',
              '26 January – 06 February 2026',
            ),
          ),
        ).orientation,
        isNull,
        reason: 'A line that was forgotten',
      );
      expect(
        () => readRegistrationDates(_reply(uctTemplate('<h2>Welcome</h2>'))),
        throwsFormatException,
      );
    });

    test('orientation programmes, with their year', () {
      final programmes = readOrientation(_reply(orientationPage()));
      expect(programmes, hasLength(5));
      expect(programmes[1].name, 'Orientation Programme 1, 2027');
      expect(programmes[1].year, 2027);
      expect(programmes[3].isPostgraduate, isTrue);
      expect(
        () => readOrientation(_reply(uctTemplate('<p>Nothing here.</p>'))),
        throwsFormatException,
      );
    });

    test('pre-registration, with or without a day', () {
      final page = readPreRegistration(_reply(preRegistrationPage()));
      expect((page.year, page.opens), (2027, _day(1, 4)));
      final silent = readPreRegistration(
        _reply(
          preRegistrationPage().replaceFirst('will open on', 'is prepared for'),
        ),
      );
      expect(silent.opens, isNull);
      expect(silent.article.sentences, isNotEmpty);
    });

    test('what to set up, with the links', () {
      final list = readItChecklist(_reply(itPage, 'icts.uct.ac.za'));
      expect(list.before, hasLength(3));
      expect(list.onCampus, hasLength(1));
      expect(list.link('temporary password')!.host, 'password.uct.ac.za');
      expect(list.link('nothing like it'), isNull);
      expect(
        () => readItChecklist(_reply(uctTemplate('<h5>Welcome</h5>'))),
        throwsFormatException,
      );
    });
  });
}
