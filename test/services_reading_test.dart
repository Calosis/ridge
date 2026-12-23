import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/api/library/library_client.dart';
import 'package:ridge/features/services/library_account.dart';
import 'package:ridge/features/services/library_details.dart';
import 'package:ridge/features/services/poll_options.dart';
import 'package:ridge/features/services/service_article.dart';
import 'package:ridge/features/services/service_html.dart';
import 'package:shared_preferences/shared_preferences.dart';

LibraryRecord _record({
  String title = 'Example',
  Object? creator,
  Object? contributor,
  Object? publisher,
  Object? date,
  Object? subject,
  Map<String, dynamic>? location,
  String availability = '',
  bool link = false,
}) => LibraryRecord.fromJson({
  'pnx': {
    'control': {
      'recordid': ['example'],
    },
    'display': {
      'title': [title],
      'creator': ?creator,
      'contributor': ?contributor,
      'publisher': ?publisher,
      'creationdate': ?date,
      'subject': ?subject,
      'type': ['book'],
    },
  },
  'delivery': {
    'availability': [availability],
    'bestlocation': ?location,
    'link': [
      if (link)
        {
          'linkType': 'linktorsrc',
          'displayLabel': 'Read online',
          'linkURL': 'https://library.example.test/read',
        },
    ],
  },
});

void main() {
  test('loans say when they are due and only warn when it matters', () {
    final now = DateTime(2026, 10, 14, 15);
    LoanDue due(String date, [String? hour]) =>
        LoanDue({'duedate': date, 'duehour': ?hour}, now);

    expect(due('20261012').urgency, LoanUrgency.overdue);
    expect(due('20261012').label, 'Overdue by 2 days');
    expect(due('20261014', '1400').label, 'Overdue since 14:00');
    expect(due('20261014', '1800').urgency, LoanUrgency.soon);
    expect(due('20261014', '1800').label, 'Due today, 18:00');
    expect(due('20261015').label, 'Due tomorrow');
    expect(due('20261017').label, 'Due Saturday');
    expect(due('20261017').urgency, LoanUrgency.later);
    expect(due('20261026').label, 'Due in 12 days');
  });

  test('a date that cannot be read with certainty is shown as written', () {
    final due = LoanDue({'duedate': '04/05/2026'}, DateTime(2026, 5, 20));
    expect(due.at, isNull);
    expect(due.urgency, LoanUrgency.unknown);
    expect(due.label, 'Due 04/05/2026');
    expect(LoanDue({}, DateTime(2026)).label, 'No due date given');
    expect(libraryDate('20261331'), isNull);
    expect(libraryDay('2026-11-18'), '18 November 2026');
  });

  test('availability never claims more than the catalogue says', () {
    LibraryAccess access(LibraryRecord record) =>
        LibraryAvailability.of(record).access;
    const shelf = {'mainLocation': 'Main Library'};

    expect(
      access(_record(location: {...shelf, 'availabilityStatus': 'available'})),
      LibraryAccess.shelf,
    );
    expect(
      access(
        _record(location: {...shelf, 'availabilityStatus': 'unavailable'}),
      ),
      LibraryAccess.unavailable,
    );
    expect(
      access(
        _record(location: {...shelf, 'availabilityStatus': 'check_holdings'}),
      ),
      LibraryAccess.unknown,
    );
    expect(access(_record(link: true)), LibraryAccess.online);
    expect(access(_record(availability: 'no_fulltext')), LibraryAccess.unknown);
    expect(access(_record()), LibraryAccess.unknown);
  });

  test('catalogue punctuation and repeated names are tidied for reading', () {
    final record = _record(
      title: 'Table Mountain : a natural history / Anton Example',
      creator: [r'Example, Anton.$$QExample, Anton.'],
    );
    expect(record.displayTitle, 'Table Mountain: a natural history');
    expect(record.mainTitle, 'Table Mountain');
    expect(record.subtitle, 'A natural history');
    expect(record.author, 'Example, Anton');
    expect(libraryTitle(null), 'Library item');
  });

  group('people', () {
    const creators = [
      r'Example, Anton B.$$QExample, Anton B.',
      r'Sample, Khanya.$$QSample, Khanya',
      r'Specimen, Lerato, Jr.,$$QSpecimen, Lerato',
    ];
    const everyone = 'Example, Anton B.; Sample, Khanya; Specimen, Lerato, Jr.';

    test('each is named once, however the catalogue lists them', () {
      expect(_record(creator: creators).author, everyone);
      // Articles arrive with every name in one value.
      expect(_record(creator: [creators.join(' ; ')]).author, everyone);
      expect(_record(creator: creators.join(' ; ')).author, everyone);
      expect(
        _record(creator: ['Example, Anton ; Sample, Khanya']).author,
        'Example, Anton; Sample, Khanya',
      );
      expect(
        _record(creator: [r"O&#39;Example, Anton$$QO&#39;Example, Anton"])
            .author,
        "O'Example, Anton",
      );
      expect(_record(creator: [r'$$QExample, Anton']).author, 'Example, Anton');
      expect(_record().author, '');
    });

    test('a contributor is credited once, and stands in for an author', () {
      const contributor = r'Editor, Zanele, editor.$$QEditor, Zanele';
      final book = _record(
        creator: creators,
        contributor: [creators[1], contributor],
      );
      expect(book.author, everyone);
      expect(book.contributor, 'Editor, Zanele, editor');

      final collection = _record(creator: const [], contributor: [contributor]);
      expect(collection.author, 'Editor, Zanele, editor');
      expect(collection.contributor, '');
    });

    test('subjects and publishers are not repeated either', () {
      final record = _record(
        publisher: [r'UCT Press$$QUCT Press'],
        subject: [r'Botany -- South Africa.$$QBotany -- South Africa.'],
      );
      expect(record.publisher, 'UCT Press');
      expect(libraryText(record.display['subject']), 'Botany -- South Africa.');
    });

    test('a citation reads like one', () {
      expect(
        _record(
          title: 'Table Mountain : a natural history / Anton B. Example',
          creator: creators,
          publisher: [r'UCT Press$$QUCT Press'],
          date: ['2019'],
        ).citation,
        'Example, Anton B.; Sample, Khanya; Specimen, Lerato, Jr. (2019). '
        'Table Mountain: a natural history. UCT Press.',
      );
      expect(
        _record(
          title: 'Whose mountain?',
          contributor: [r'Editor, Z.$$QE'],
        ).citation,
        'Editor, Z. Whose mountain?',
      );
      expect(_record().citation, 'Example.');
    });

    test('records saved before this read the same way', () async {
      final saved = _record(creator: creators, date: ['2019']);
      SharedPreferences.setMockInitialValues({
        'librarySaved': jsonEncode({'example': saved.raw}),
      });
      final preferences = await SharedPreferences.getInstance();
      final list = LibraryReadingList(preferences);
      expect(list.items.single.author, everyone);
      expect(list.items.single.citation, saved.citation);
      expect(list.contains(saved), isTrue);

      // What is stored stays as the library sent it.
      await list.toggle(saved);
      await list.toggle(saved);
      expect(jsonDecode(preferences.getString('librarySaved')!), {
        'example': saved.raw,
      });
      list.dispose();
    });
  });

  test('poll results match answers by id and by name', () {
    final results = PollResults.parse({
      'pollAnswerStats': [
        {'answerId': 1, 'answer': 'Claremont', 'numOfResponses': 3},
        {'answer': 'Tugwell', 'numOfResponses': 1},
      ],
    });
    expect(results.total, 4);
    expect(results.share({'answerId': 1}), .75);
    expect(results.share({'answerId': 9, 'answer': 'Tugwell'}), .25);
    expect(PollResults.parse({}).share({'answerId': 1}), 0);
  });

  test('published pages lose scripts and handlers, not their words', () {
    final body = publishedHtml(
      '<h2>Fees</h2><p onclick="steal()" style="color:#000">Pay at the cashier.</p>'
      '<script>steal()</script>',
      title: 'Fees',
    );
    expect(body, contains('Pay at the cashier.'));
    expect(body, isNot(contains('steal')));
    expect(body, isNot(contains('Fees')));
  });

  test('a request says until when the library keeps the book', () {
    LibraryRequest request(String status, [String? expiry]) => LibraryRequest({
      'holdstatus': status,
      'expirydate': ?expiry,
    }, DateTime(2026, 10, 14, 15));

    final waiting = request('On the hold shelf', '20261015');
    expect(waiting.waiting, isTrue);
    expect(waiting.until, 'until tomorrow');
    expect(waiting.urgency, LoanUrgency.soon);
    expect(request('On the hold shelf', '20261014').until, 'until today');
    expect(request('On the hold shelf', '20261017').until, 'until Saturday');
    expect(
      request('On the hold shelf', '20261118').until,
      'until 18 November 2026',
    );

    // Still on its way: nothing to hurry for.
    expect(request('In process', '20261015').waiting, isFalse);
    expect(request('In process', '20261015').urgency, LoanUrgency.later);
    expect(request('Not on the shelf').waiting, isFalse);
    // A day that has passed is not an invitation.
    expect(request('On the hold shelf', '20261001').waiting, isFalse);
    expect(
      request('On the hold shelf', '04/05/2026').until,
      'until 04/05/2026',
    );
    expect(request('On the hold shelf').until, '');
  });

  group('a published page', () {
    test('is cut at its largest headings, without losing a word', () {
      final parts = articleParts(
        publishedHtml(
          '<div><h2>Lost cards</h2><p>Report it &lt;today&gt;.</p>'
          '<div><p><strong>What it costs</strong></p><p>R 120</p></div>'
          'Loose words &amp; more<h4>By post</h4><p>No.</p></div>'
          '<h3>Opening hours</h3><p>Weekdays</p>',
        ),
        title: 'Lost cards',
      );
      expect(
        [for (final part in parts) part.heading],
        ['', 'What it costs', 'Opening hours'],
      );
      expect(parts.first.body, '<p>Report it &lt;today&gt;.</p>');
      expect(parts[1].body, contains('R 120'));
      expect(parts[1].body, contains('Loose words &amp; more'));
      // A smaller heading stays with its subject.
      expect(parts[1].body, contains('<h4>By post</h4>'));
      expect(articleParts(''), isEmpty);
    });

    test('gives its one number, address and opening time', () {
      final facts = articleFacts(
        publishedHtml(
          '<p>Call 021 000 0000 or <a href="tel:+27210000000">021 000 0000</a>, '
          'or write to <a href="mailto:Cards@example.test">us</a>.</p>'
          '<h3>Office hours</h3><p>Monday to Friday, 08:30 to 16:00. '
          'Closed on public holidays.</p>',
        ),
      );
      expect(facts.phone, (number: '021 000 0000', link: 'tel:0210000000'));
      expect(facts.email, 'cards@example.test');
      expect(facts.hours, (
        heading: 'Office hours',
        hours: 'Monday to Friday, 08:30 to 16:00',
      ));
    });

    test('is not summed up when it says several things', () {
      final facts = articleFacts(
        publishedHtml(
          '<ul><li>Day: 021 000 0000</li><li>Night: 021 000 0001</li></ul>'
          '<p>a@example.test, b@example.test</p>'
          '<h3>Opening hours</h3><p>Monday 08:30 to 16:00<br>'
          'Tuesday 10:00 to 16:00</p>',
        ),
      );
      expect(facts, (phone: null, email: null, hours: null));
      expect(articleFacts(''), (phone: null, email: null, hours: null));
    });

    test('never hides a price, a date or a warning', () {
      for (final body in [
        '<p>Pay R 120 at a cashier.</p>',
        '<p>Apply no later than Friday.</p>',
        '<p>Hand it in by 31 March.</p>',
        '<p>You must bring your ID.</p>',
      ]) {
        expect(articleWarns(body), isTrue, reason: body);
      }
      expect(articleWarns('<p>We are on Upper Campus.</p>'), isFalse);
    });
  });
}
