import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ridge/data/campus_info/academic_dates.dart';
import 'package:ridge/data/campus_info/campus_events.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/campus_info/campus_today.dart';
import 'package:ridge/data/campus_info/campus_words.dart';
import 'package:ridge/data/campus_info/library_hours.dart';
import 'package:ridge/data/campus_info/published_text.dart';
import 'package:ridge/data/campus_info/uct_files.dart';
import 'package:ridge/data/campus_info/usual_hours.dart';
import 'package:ridge/data/live/live.dart';

import 'support/campus_info_fixtures.dart';

Matcher get unreadable => throwsA(isA<FormatException>());

void main() {
  DateTime at(int month, int day, [int hour = 0, int minute = 0]) =>
      DateTime.utc(2027, month, day, hour, minute);

  group('dates and times as UCT prints them', () {
    test('clock times in every notation', () {
      expect(clockMinutes('8:30am'), 510);
      expect(clockMinutes('5pm'), 1020);
      expect(clockMinutes('12pm'), 720);
      expect(clockMinutes('12am'), 0);
      expect(clockMinutes('08h30'), 510);
      expect(clockMinutes('17:00'), 1020);
      for (final text in ['', '9', '25:00', '13pm', '8:70', 'noon', '24:30']) {
        expect(clockMinutes(text), isNull, reason: text);
      }
    });

    test('a span that ends at or after midnight runs into the next day', () {
      expect(hourSpan('8am', '12am'), (from: 480, to: 1440));
      expect(hourSpan('6pm', '2am'), (from: 1080, to: 1560));
      expect(hourSpan('8am', 'late'), isNull);
    });

    test('ranges take their year from the cell or its column', () {
      expect(dateRange('21 to 29 August 2027'), (
        first: at(8, 21),
        last: at(8, 29),
      ));
      expect(dateRange('8\u00a0February to 19 March', year: 2027), (
        first: at(2, 8),
        last: at(3, 19),
      ));
      expect(dateRange('20 December 2026 to 3 January 2027'), (
        first: DateTime.utc(2026, 12, 20),
        last: at(1, 3),
      ));
      expect(dateRange('8 February to 19 March'), isNull, reason: 'no year');
      expect(dateRange('30 to 31 February 2027'), isNull, reason: 'no day');
      expect(dateRange('19 March to 8 February 2027'), isNull);
      expect(dateRange('to be confirmed', year: 2027), isNull);
    });
  });

  group('library hours', () {
    LibraryHours read([List<Map<String, Object?>>? places]) =>
        parseLibraryHours(reply(libraryFeed(places)));
    LibraryPlace one(
      List<String> usual, {
      Map<String, String> special = const {},
    }) =>
        read([feedPlace(1, 'Library', usual: usual, special: special)])
            .libraries
            .single;
    String words(LibraryPlace place, DateTime now) =>
        statusWords(place.at(now), now);

    test('lists each library with the spaces inside it', () {
      final hours = read();
      expect(hours.libraries.map((library) => library.name), [
        'Main Library',
        'Law Library',
        'Mthatha Building Health Sciences Library',
        'Built Environment Library',
        'Music Library',
        'Herbarium Library',
      ], reason: 'an online service is not a library to go to');
      expect(hours.spacesIn(hours.libraries.first).map((space) => space.name), [
        'Night Study Hall',
        'Research Commons',
      ]);
    });

    test('says until when a library is open, and when it opens again', () {
      final place = one([
        for (var i = 0; i < 5; i++) '8am-10pm',
        '9am-5pm',
        'closed',
      ]);
      expect(words(place, at(3, 17, 7, 59)), 'Closed. Opens at 08:00');
      expect(words(place, at(3, 17, 8)), 'Open until 22:00');
      expect(words(place, at(3, 17, 21, 59)), 'Open until 22:00');
      expect(words(place, at(3, 17, 22)), 'Closed. Opens tomorrow at 08:00');
      expect(words(place, at(3, 20, 18)), 'Closed. Opens on Monday at 08:00');
    });

    test('stays open past midnight, into a day with hours of its own', () {
      final place = one(
        [for (var i = 0; i < 6; i++) '6pm-2am', 'closed'],
        special: {'2027-03-18': '8am-12am'},
      );
      expect(words(place, at(3, 17, 23, 30)), 'Open until 02:00');
      expect(words(place, at(3, 18, 1, 59)), 'Open until 02:00');
      expect(words(place, at(3, 18, 2)), 'Closed. Opens at 08:00');
      expect(words(place, at(3, 18, 9)), 'Open until midnight');
      expect(words(place, at(3, 21, 1)), 'Open until 02:00');
      expect(words(place, at(3, 21, 2)), 'Closed. Opens tomorrow at 18:00');
    });

    test('24-hour days run on until the first day that ends', () {
      final place = one(
        List.filled(7, '24'),
        special: {'2027-03-18': '8am-12pm', '2027-03-24': '12am-6pm'},
      );
      expect(words(place, at(3, 17, 10)), 'Open until midnight');
      expect(words(place, at(3, 18, 3)), 'Closed. Opens at 08:00');
      expect(words(place, at(3, 18, 20)), 'Closed. Opens tomorrow');
      expect(
        words(place, at(3, 19, 10)),
        'Open day and night until Wednesday at 18:00',
      );
    });

    test('never guesses about a day that is not published', () {
      final place = one(
        List.filled(7, '8am-12am'),
        special: {'2027-03-18': '', '2027-03-19': 'By appointment'},
      );
      expect(words(place, at(3, 17, 9)), 'Open until at least midnight');
      expect(words(place, at(3, 17, 7)), 'Closed. Opens at 08:00');
      expect(words(place, at(3, 18, 9)), 'No hours from UCT for today');
      expect(words(place, at(3, 19, 9)), 'By appointment');
      expect(place.on(at(3, 18)), isNull);
      expect(hoursWords(place.on(at(3, 18))), 'No hours yet');

      final evening = one(
        List.filled(7, '8am-5pm'),
        special: {'2027-03-18': ''},
      );
      expect(
        words(evening, at(3, 17, 18)),
        'Closed. UCT hasn’t said when it opens',
      );
      expect(place.on(DateTime.utc(2027, 9, 1)), isNull);
    });

    test('announces a stretch of closed days, but not a weekend', () {
      final main = read().libraries.first;
      final closure = main.closure(at(3, 22))!;
      expect(closure.first, at(3, 26));
      expect(closure.last, at(3, 29));
      expect(
        closureWords(closure, at(3, 22, 9)),
        'Closed from Friday 26 to Monday 29 March. '
        'Opens again on Tuesday 30 March at 08:00.',
      );
      expect(
        closureWords(main.closure(at(3, 28))!, at(3, 28, 9)),
        'Closed until Monday 29 March. Opens again on Tuesday at 08:00.',
      );
      expect(main.closure(at(3, 17)), isNull, reason: 'more than a week ahead');

      final weekends = one([
        for (var i = 0; i < 5; i++) '8am-5pm',
        'closed',
        'closed',
      ]);
      expect(weekends.closure(at(3, 17)), isNull);

      final unknown = read().libraries.elementAt(3).closure(at(3, 25))!;
      expect(unknown.opens, isNull);
      expect(
        closureWords(unknown, at(3, 25, 9)),
        endsWith('UCT hasn’t said when it opens again.'),
      );
    });

    test('refuses what is not a list of hours for today', () {
      expect(() => parseLibraryHours(reply('<html></html>')), unreadable);
      expect(() => parseLibraryHours(reply('{"error":"iid"}')), unreadable);
      expect(() => read([]), unreadable);
      expect(
        () => read([
          feedPlace(
            1,
            'Library',
            usual: List.filled(7, '8am-5pm'),
            monday: DateTime.utc(2027, 1, 4),
          ),
        ]),
        unreadable,
        reason: 'last month’s hours',
      );
      expect(
        () => one(List.filled(7, '8am-late')),
        unreadable,
        reason: 'unreadable hours are not "closed"',
      );
      final broken = feedPlace(1, 'Library', usual: List.filled(7, '8am-5pm'))
        ..remove('weeks');
      expect(() => read([broken]), unreadable);
    });

    test('one library it cannot read says so, and the others stay', () {
      final hours = read([
        feedPlace(1, 'Main Library', usual: List.filled(7, '8am-10pm')),
        feedPlace(2, 'Law Library', usual: List.filled(7, '8am-late')),
        feedPlace(3, 'Music Library', usual: List.filled(7, '8am-5pm'))
          ..remove('weeks'),
      ]);
      final [main, law, music] = hours.libraries.toList();
      expect(words(main, at(3, 17, 9)), 'Open until 22:00');
      expect(words(law, at(3, 17, 9)), '8am - late');
      expect(law.unread, isFalse, reason: 'UCT’s own words are there');
      expect(music.unread, isTrue);
      expect(music.at(at(3, 17, 9)), isA<LibraryUnknown>());
    });

    test('finds the library that a place on the map is', () {
      final hours = read();
      expect(hours.named('Law Library')?.id, 2);
      expect(hours.named('The Health Sciences Library')?.id, 3);
      expect(hours.named('Library'), isNull, reason: 'could be any');
      expect(hours.named('Law Building'), isNull);
      expect(hours.named('City Library'), isNull);
      expect(hoursFor(hours, 'Music Library', at(3, 17, 9)), (
        text: 'Open until 16:30',
        open: true,
      ));
      expect(hoursFor(hours, 'Herbarium Library', at(3, 17, 9)), (
        text: 'By appointment',
        open: null,
      ));
      expect(hoursFor(hours, 'Sports Centre', at(3, 17, 9)), isNull);
    });

    test('says when today is not like other days', () {
      final hours = read();
      expect(libraryDayWords(hours, at(3, 17, 9)), isNull);
      expect(
        libraryDayWords(hours, at(3, 25, 9)),
        'Libraries close at 12:30 today',
      );
      expect(libraryDayWords(hours, at(3, 25, 13)), isNull, reason: 'over');
      expect(
        libraryDayWords(hours, at(3, 26, 9)),
        'UCT libraries are closed today',
      );
      expect(libraryDayWords(hours, at(3, 21, 9)), isNull, reason: 'a Sunday');
      expect(
        libraryDayWords(hours, at(3, 19, 9)),
        isNull,
        reason: 'Fridays are compared with Fridays',
      );
    });
  });

  group('academic dates', () {
    AcademicYear year() => AcademicYear(
      terms: parseTerms(reply(termsPage())),
      days: parseAcademicDays(reply(academicPage())),
    );
    List<String> named(AcademicKind kind) => [
      for (final date in year().dates)
        if (date.kind == kind)
          '${date.name}, ${rangeWords(date.first, date.last, at(6, 1))}',
    ];

    test('reads every quarter and vacation of both years', () {
      final terms = parseTerms(reply(termsPage()));
      expect(terms.length, 16);
      expect(terms.first.name, '1st quarter');
      expect(terms.first.first, DateTime.utc(2026, 2, 16));
      expect(
        terms.where((term) => term.first.year == 2016),
        isEmpty,
        reason: 'old dates in a comment are not on the page',
      );
      expect(
        terms.last,
        AcademicDate(
          kind: AcademicKind.shortTerm,
          name: 'Summer Term',
          first: at(11, 8),
          last: at(12, 6),
        ),
      );
    });

    test('knows the vacation over the new year from the quarters', () {
      final vacation = year().seasonOn(at(1, 10))!;
      expect(vacation.kind, AcademicKind.vacation);
      expect(vacation.first, DateTime.utc(2026, 12, 19));
      expect(vacation.last, at(2, 7));
    });

    test('joins days into runs, over weekends and holidays', () {
      // The second semester has them as "Exam day", not "Exams day".
      expect(named(AcademicKind.exams), [
        'Exams, 19 May to 7 June',
        'Exams, 20 October to 8 November',
      ]);
      expect(named(AcademicKind.consolidation), [
        'Study days, 12 to 18 May',
        'Study days, 13 to 19 October',
      ]);
      expect(named(AcademicKind.graduation), ['Graduation, 22 to 24 March']);
      expect(named(AcademicKind.supplementary), [
        'Supplementary and deferred exams, 28 to 30 June',
        'Supplementary and deferred exams, 22 to 26 November',
      ]);
      expect(named(AcademicKind.lecturesEnd), [
        'Last day of lectures, 11 May',
        'Last day of lectures, 12 October',
      ]);
    });

    test('names public holidays, and leaves meetings out', () {
      expect(named(AcademicKind.holiday), [
        'Human Rights Day, 21 March',
        'Public holiday, 22 March',
        'Good Friday, 26 March',
        'Family Day, 29 March',
        'Freedom Day, 27 April',
        'Workers’ Day, 1 May',
        'Youth Day, 16 June',
        'National Women’s Day, 9 August',
        'Heritage Day, 24 September',
        'Day of Reconciliation, 16 December',
      ]);
      expect(year().holidayOn(at(4, 27))?.name, 'Freedom Day');
      expect(year().holidayOn(at(4, 28)), isNull);
    });

    test('keeps UCT’s own words for results, also over two lines', () {
      final results = year().dates.where(
        (date) => date.kind == AcademicKind.results,
      );
      expect(results.map((date) => date.published), [
        'All results on system',
        'SUPP &DE Results on system',
        'Results on system',
        'DE/SUPP results on system',
        'Release of Final results',
      ]);
    });

    test('tells an ordinary day from one it knows nothing about', () {
      expect(year().covers(at(4, 28)), isTrue);
      expect(year().covers(DateTime.utc(2028, 1, 5)), isFalse);
      expect(year().covers(DateTime.utc(2026, 9, 24)), isFalse);
      expect(year().seasonOn(at(10, 25))?.kind, AcademicKind.exams);
      expect(year().seasonOn(at(5, 20))?.kind, AcademicKind.exams);
      expect(year().seasonOn(at(4, 5))?.name, '2nd quarter');
      expect(year().after(at(5, 11)).first.kind, AcademicKind.consolidation);
    });

    test('checks each date against its printed weekday', () {
      final slip = parseAcademicDays(
        reply(
          academicPage([
            monthTable(
              2027,
              4,
              programme: {27: 'Public holiday', 28: 'Exams day 1'},
              others: {27: 'Freedom Day'},
              slips: {27},
            ),
          ]),
        ),
      );
      expect(slip.dates.map((date) => date.kind), [AcademicKind.exams]);

      // The dates of another year under this year's heading.
      final wrong = monthTable(
        2027,
        4,
        slips: {for (var i = 1; i < 31; i++) i},
      );
      expect(() => parseAcademicDays(reply(academicPage([wrong]))), unreadable);
      final partly = parseAcademicDays(
        reply(academicPage([wrong, academicMonths()[2]])),
      );
      expect(partly.months, {at(5, 1)});
    });

    test('refuses pages without the tables', () {
      final empty = reply(uctHtml('<p>Coming soon.</p>'));
      expect(() => parseTerms(empty), unreadable);
      expect(() => parseAcademicDays(empty), unreadable);
      expect(
        () => parseTerms(
          reply(
            termsPage([
              ['1st quarter', 'to be confirmed', 'to be confirmed'],
            ]),
          ),
        ),
        unreadable,
      );
    });

    test('drops a range whose year contradicts its column', () {
      final terms = parseTerms(
        reply(termsPage().replaceFirst('27 March 2026', '27 March 2025')),
      );
      expect(
        terms.where((term) => term.name == '1st quarter').map((t) => t.first),
        [at(2, 8)],
      );
    });
  });

  group('events', () {
    test('reads the list and its kinds', () {
      final list = parseEventList(
        reply(eventsPage(), address: 'https://uct.ac.za/calendar-events/x'),
      );
      expect(list.events.map((event) => event.title), [
        'Botany’s open greenhouse',
        'Who owns the city at night? A public lecture on light and safety',
        'Contracts for engineers',
        'Student film week',
        'First Aid, level 1',
      ]);
      expect(
        list.kinds.first,
        const EventKind(501, 'Seminars, talks and public lectures'),
      );
      expect(list.kinds.length, 3, reason: '"Any" is not a kind');
      expect(list.hasMore, isFalse);

      final film = list.events[3];
      expect(
        film.page,
        Uri.parse('https://uct.ac.za/events/student-film-week'),
      );
      expect((film.first, film.last), (at(4, 12), at(4, 16)));
      expect(film.readable, isTrue);
      expect(film.image?.host, 'uct.ac.za');
    });

    test('an empty list is an answer, a missing list is not', () {
      expect(parseEventList(reply(eventsPage([]))).events, isEmpty);
      expect(() => parseEventList(reply(uctHtml('<p>Hi</p>'))), unreadable);
      const undated = (
        title: 'Soon',
        address: '/events/soon',
        from: 'Soon',
        to: 'Later',
        summary: '',
      );
      expect(
        () => parseEventList(reply(eventsPage([undated]))),
        unreadable,
        reason: 'the dates are printed in a new way',
      );
      expect(
        parseEventList(reply(eventsPage([undated, fakeEvents.first]))).events,
        hasLength(1),
      );
    });

    test('keeps pages of others and unsafe links out', () {
      FakeEvent event(String address) => (
        title: 'Event',
        address: address,
        from: '17 March 2027',
        to: '16 March 2027',
        summary: '',
      );
      final list = parseEventList(
        reply(
          eventsPage([
            event('https://uct.ac.za.example.org/events/1'),
            event('javascript:alert(1)'),
          ]),
        ),
      );
      expect(list.events.single.readable, isFalse);
      expect(
        list.events.single.last,
        at(3, 17),
        reason: 'ends before it starts',
      );
    });

    test('says when the calendar has more pages', () {
      expect(
        parseEventList(
          reply(
            eventsPage(
              fakeEvents,
              '<ul class="pager"><a href="?page=1">2</a></ul>',
            ),
          ),
        ).hasMore,
        isTrue,
      );
    });

    test('reads an event’s own page and nothing around it', () {
      final event = parseEventPage(reply(eventPage()));
      expect(event.place, 'Lecture Theatre 2, Kerneels Building, Upper Campus');
      expect(event.sessions, [
        EventSession(
          first: at(3, 23),
          last: at(3, 23),
          hours: (from: 17 * 60 + 30, to: 19 * 60),
          time: '17:30 - 19:00',
        ),
      ]);
      expect(event.sessions.single.start, at(3, 23, 17, 30));
      expect(event.links.single.text, 'Reserve a seat');
      expect(event.text.map((part) => part.heading), ['', 'After the lecture']);
      expect(
        event.text.map((part) => part.text).join(),
        isNot(contains('Another')),
      );
      expect(event.practical.single.text, contains('Doors open at 17:00'));
    });

    test('takes a bold line of its own as a heading, and no other', () {
      final event = parseEventPage(
        reply(
          eventPage(
            body:
                '<p>Come along.</p>'
                '<p><strong>How to apply</strong><br>Write to us.</p>'
                '<p><strong>Free</strong> for students.</p>',
          ),
        ),
      );
      expect(event.text.map((part) => part.heading), ['', 'How to apply']);
      expect(event.text.last.text, contains('Write to us.'));
      expect(event.text.last.text, contains('Free for students.'));
      expect(event.text.last.text, isNot(contains('How to apply')));
    });

    test('reads days and times, and leaves out impossible ones', () {
      final event = parseEventPage(
        reply(
          eventPage(
            sessions: [
              ('Mon, 12 Apr 27 - Fri, 16 Apr 27', 'All day'),
              ('Sat, 17 Apr 27', '19:00 - 00:30'),
              ('Mon, 18 Apr 27', '09:00 - 10:00'),
            ],
          ),
        ),
      );
      expect(event.sessions, hasLength(2), reason: '18 April is a Sunday');
      expect(event.sessions.first.hours, isNull);
      expect(event.sessions.first.time, 'All day');
      expect(event.sessions.last.end, at(4, 18, 0, 30));

      final bare = parseEventPage(reply(eventPage(sessions: [], venue: '')));
      expect(bare.sessions, isEmpty);
      expect(bare.place, '');
      expect(() => parseEventPage(reply(eventsPage())), unreadable);
    });

    test('reads the libraries’ calendar in South African time', () {
      final events = parseLibraryEvents(reply(libraryCalendar())).events;
      final first = events.first;
      expect(first.title, 'Finding sources, fast');
      expect((first.start, first.end), (at(3, 17, 13), at(3, 17, 14)));
      expect(first.place, 'Training Room, Main Library');
      expect(
        first.summary,
        'Bring a question from your own course.\n\nNo booking needed.',
      );
      expect(first.category, 'Library basics');
      expect(first.isOver(at(3, 17, 13, 59)), isFalse);
      expect(first.isOver(at(3, 17, 14)), isTrue);
    });

    test('leaves out library events whose time it cannot be sure of', () {
      List<CampusEvent> read(String from) => parseLibraryEvents(
        reply(
          libraryCalendar(
            [
              calendarEntry(title: 'Sure', from: '20270401T220000Z'),
              calendarEntry(title: 'Unsure', from: from),
            ].join('\r\n'),
          ),
        ),
      ).events;
      expect(read('20270401T100000').map((event) => event.title), ['Sure']);
      expect(read('20270401').map((event) => event.title), ['Sure']);
      expect(read('20270401').single.first, at(4, 2), reason: 'midnight SAST');

      expect(parseLibraryEvents(reply(libraryCalendar(''))).events, isEmpty);
      expect(() => parseLibraryEvents(reply('<html></html>')), unreadable);
      expect(
        () => parseLibraryEvents(
          reply(libraryCalendar().replaceFirst('END:VCALENDAR', '')),
        ),
        unreadable,
        reason: 'cut short',
      );
    });
  });

  group('usual hours', () {
    test('are said in one way, and as printed when they say more', () {
      String said(String days, String time) {
        final hours = UsualHours(days: days, time: time);
        return '${hours.daysWords}: ${hours.timeWords}';
      }

      expect(
        said('Mon–Fri', '08h30–16h30'),
        'Monday to Friday: 08:30 to 16:30',
      );
      expect(
        said('Mondays to Fridays', '06:00 to 20:00'),
        'Monday to Friday: 06:00 to 20:00',
      );
      expect(
        said('Mon–Tue', '10h00 - 00h00'),
        'Monday and Tuesday: 10:00 to midnight',
      );
      expect(said('Monday - Sunday', 'Closed'), 'Every day: Closed');
      expect(
        said('Mon, Wed and Fri', 'By appointment'),
        'Monday, Wednesday and Friday: By appointment',
      );
      expect(
        said('Weekends and public holidays', '09:00 to 13:00'),
        'Weekends and public holidays: 09:00 to 13:00',
      );
      expect(
        said('Mon–Fri during term', '08h30–12h00, 13h00–16h30'),
        'Mon–Fri during term: 08h30–12h00, 13h00–16h30',
      );
      expect(said('Friday', '08h30–25h00'), 'Friday: 08h30–25h00');
    });

    test('understands which weekdays are meant', () {
      expect(weekdaysIn('Mon–Fri'), {1, 2, 3, 4, 5});
      expect(weekdaysIn('Mondays to Thursdays'), {1, 2, 3, 4});
      expect(weekdaysIn('Weekends and public holidays'), {6, 7});
      expect(weekdaysIn('Tuesday and Thursday'), {2, 4});
      expect(weekdaysIn('Saturday'), {6});
      expect(weekdaysIn('Public holidays'), isEmpty);
    });

    test('reads the wellness service points', () {
      final page = parseServicePoints(reply(wellnessPage()));
      expect(page.points.map((point) => point.name), [
        'Rosebank House (main service point)',
        'Science Building',
        'Students’ Union',
        'Sports Clinic',
      ]);
      expect(page.points[2].campus, 'Upper Campus', reason: 'a merged cell');
      expect(page.points[2].isClosed, isFalse);
      expect(page.points[2].hours.weekdays, {1, 2});
      expect(page.points[2].map, isNull, reason: 'not a safe link');
      expect(page.points.last.isClosed, isTrue);
      expect(page.booking.single.text, contains('booking'));
      expect(() => parseServicePoints(reply(wellnessPage(''))), unreadable);
    });

    test('reads the gym, or says that it cannot', () {
      expect(parseGymHours(reply(gymPage())), [
        UsualHours(days: 'Mondays to Fridays', time: '06:00 to 20:00'),
        UsualHours(
          days: 'Weekends and public holidays',
          time: '09:00 to 13:00',
        ),
      ]);
      expect(() => parseGymHours(reply(gymPage('Ask us'))), unreadable);
    });

    test('reads computer labs and their hours in term and vacation', () {
      final groups = parseLabGroups(
        reply(labsPage(), address: 'https://icts.uct.ac.za/labs'),
      );
      expect(groups.map((group) => group.name), [
        'Science labs',
        'Residence labs',
      ]);
      expect(groups.last.rooms, hasLength(2));
      expect(groups.last.rooms.last.place, 'Kopano, Baobab');
      expect(
        groups.first.page,
        Uri.parse('https://icts.uct.ac.za/science-labs'),
      );

      final labs = parseLabPage(reply(labPage()));
      expect(labs.labs.map((lab) => lab.name), ['Lab A', 'Lab B']);
      expect(labs.labs.last.place, 'Room 1.06, Computing Building');
      expect(labs.hours.single.labs, ['Lab A', 'Lab B']);
      expect(labs.hours.single.hours.map((line) => '$line'), [
        'Term time | Monday - Thursday | 08h30 - 21h30',
        'Vacations |  | Closed in the June and December vacations.',
        'Term time | Friday - Sunday | 10h00 - 00h00',
      ]);
      expect(() => parseLabPage(reply(uctHtml('<p>Gone</p>'))), unreadable);
      expect(() => parseLabGroups(reply(uctHtml('<p>Gone</p>'))), unreadable);
    });
  });

  group('files on a page of UCT', () {
    List<UctFileGroup> read(String page) =>
        parseUctFiles(LiveReply.text(page, address: 'https://uct.ac.za/files'));

    test('maps are called what stands in bold, and each comes once', () {
      final maps = read(mapsPage());
      expect(maps.single.heading, isEmpty);
      expect(
        [for (final map in maps.single.files) (map.title, map.detail)],
        [
          ('North Campus', ''),
          ('Hill & Valley Campuses', ''),
          ('Residence map', ''),
          ('All campuses', ''),
        ],
      );
      expect(
        '${maps.single.files.first.link}',
        'https://uct.ac.za/sites/maps/north.jpg',
      );
    });

    test('handbooks keep their heading, number and year', () {
      expect(
        [
          for (final group in read(handbooksPage()))
            for (final file in group.files)
              (group.heading, file.title, file.detail, file.link.path),
        ],
        [
          for (final (year, link) in [
            ('2026', '/media/11'),
            ('2027', '/media/12'),
          ])
            (
              'General handbooks',
              'General Housing Information',
              'Handbook 1, $year',
              link,
            ),
          (
            'General handbooks',
            'General Rules and Policies',
            'Handbook 3, 2026',
            '/sites/files/rules.pdf',
          ),
          (
            'Faculty handbooks',
            'Sample Studies, undergraduate',
            'Handbook 6a, 2027',
            '/students/media/21',
          ),
          (
            'Faculty handbooks',
            'Sample Studies, postgraduate',
            'Handbook 6b, 2027',
            '/students/media/22',
          ),
          (
            'Faculty handbooks',
            'Example Science',
            'Handbook 11, 2027',
            '/students/media/23',
          ),
        ],
      );
    });

    test('a page without any was not understood', () {
      for (final page in [labsPage(), '<html><body>503</body></html>']) {
        expect(() => read(page), throwsFormatException);
      }
    });
  });

  group('through the live layer', () {
    test('every source can be read, and has an address of its own', () async {
      final live = campusInfoLive();
      addTearDown(live.dispose);
      for (final source in campusInfoSources) {
        final feed = live.feed<Object>(source);
        await feed.open();
        expect(feed.value, isA<LiveCopy<Object>>(), reason: source.id);
      }
      expect({
        for (final source in campusInfoSources) source.id,
      }, hasLength(campusInfoSources.length));
    }, timeout: const Timeout(Duration(minutes: 1)));

    test('sources made for one item have a safe and stable id', () {
      final event = CampusEvent(
        title: 'Event',
        page: Uri.parse(
          'https://law.uct.ac.za/events/2027-02-04 A Longer/?q=1',
        ),
        first: at(3, 1),
        last: at(3, 1),
      );
      final source = eventSource(event);
      expect(source.id, eventSource(event).id);
      expect(source.id, matches(RegExp(r'^campus_info\.event\.[a-z0-9_-]+$')));
      expect(source.official, event.page);
      expect(
        eventSource(
          CampusEvent(
            title: 'Other',
            page: Uri.parse(
              'https://law.uct.ac.za/events/2027-02-04 A Longer/?q=2',
            ),
            first: at(3, 1),
            last: at(3, 1),
          ),
        ).id,
        isNot(source.id),
      );
    });

    test(
      'a reply without most libraries does not replace the good one',
      () async {
        var now = campusInfoNow.subtract(const Duration(hours: 2));
        var short = false;
        final live = campusInfoLive(
          now: () => now,
          instead: {
            'api_hours_grid': () => http.Response(
              libraryFeed(short ? libraryPlaces().take(1).toList() : null),
              200,
            ),
          },
        );
        addTearDown(live.dispose);
        await live.libraryHours.open();
        short = true;
        now = now.add(const Duration(hours: 4));
        await live.libraryHours.open();

        final copy = live.libraryHours.value as LiveCopy<LibraryHours>;
        expect(copy.value.libraries.length, 6);
        expect(copy.problem, LiveProblem.changed);
        expect(live.libraryLine(campusInfoNow), isNull);
      },
    );

    test('has one line for today, or none', () async {
      Future<LiveData> loaded(
        DateTime now, {
        Map<String, http.Response Function()> instead = const {},
      }) async {
        final live = campusInfoLive(
          now: () => now.subtract(const Duration(hours: 2)),
          instead: instead,
        );
        addTearDown(live.dispose);
        expect(live.campusLine(now), isNull, reason: 'nothing was read yet');
        await live.openCampusLine();
        return live;
      }

      final early = at(3, 25, 9);
      expect(
        (await loaded(early)).campusLine(early)?.text,
        'Libraries close at 12:30 today',
      );

      final live = await loaded(campusInfoNow);
      expect(
        live.campusLine(campusInfoNow)?.text,
        'Today: Botany’s open greenhouse',
      );
      expect(
        live.campusLine(campusInfoNow.add(const Duration(days: 2)))?.text,
        '1st vacation starts tomorrow',
        reason: 'the dates of a year hold for longer than two days',
      );

      // Hours and events of today do not, even when the copy has them.
      Future<String?> twoDaysLater(DateTime now) async {
        final old = await loaded(now.subtract(const Duration(days: 2)));
        expect(old.libraryLine(now), isNull);
        return old.campusLine(now)?.text;
      }

      expect(await twoDaysLater(early), 'Good Friday tomorrow');
      expect(
        await twoDaysLater(campusInfoNow),
        '1st vacation starts on Saturday',
      );

      final quiet = at(3, 18, 10);
      expect(
        (await loaded(quiet)).campusLine(quiet)?.text,
        '1st vacation starts on Saturday',
      );
      final offline = {'uct.ac.za': () => http.Response('', 503)};
      expect((await loaded(quiet, instead: offline)).campusLine(quiet), isNull);
    });

    test('dates are there when only one of the two pages is', () async {
      final live = campusInfoLive(
        instead: {'calendar/terms': () => http.Response('', 500)},
      );
      addTearDown(live.dispose);
      await live.openAcademicYear();
      expect(live.terms.value, isA<LiveMissing<Object>>());
      expect(live.academicYear!.holidayOn(at(3, 26))?.name, 'Good Friday');
      expect(
        live.academicYear!.dates.any((d) => d.kind == AcademicKind.vacation),
        isTrue,
        reason: 'then the day-by-day calendar’s own vacations count',
      );
    });
  });

  test('says dates the way people do', () {
    final now = at(3, 17, 10);
    expect(whenInSentence(at(3, 17), now), 'today');
    expect(whenInSentence(at(3, 18), now), 'tomorrow');
    expect(whenInSentence(at(3, 22), now), 'on Monday');
    expect(whenInSentence(at(3, 30), now), 'on Tuesday 30 March');
    expect(dateName(DateTime.utc(2028, 2, 1), now), '1 February 2028');
    expect(
      jsonDecode('"${spanWords((from: 480, to: 1440))}"'),
      '08:00 to midnight',
    );
  });
}
