import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/freshness.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/practical/guide_article.dart';
import 'package:ridge/data/practical/guide_contacts.dart';
import 'package:ridge/data/practical/parking.dart';
import 'package:ridge/data/practical/practical_sources.dart';

import 'support/practical_fixtures.dart';

GuideArticle guide(String page) => readGuide(practicalReply(page));
ParkingGuide parking(String page) => readParking(practicalReply(page));

List<String> headings(Iterable<LiveSection> sections) => [
  for (final section in sections) section.heading,
];

void main() {
  group('a guide', () {
    test(
      'keeps the text apart from contacts, forms and the page around it',
      () {
        final article = guide(academicRecordsPage);
        expect(article.title, 'Academic records');
        expect(headings(article.sections), [
          '',
          'Academic transcripts',
          'Duplicate certificates',
          'Course outlines',
        ]);
        expect(
          article.contacts.single.emails.single.label,
          'Transcript enquiries',
        );
        final form = article.links.single;
        expect(form.label, 'Transcript request form');
        expect(form.group, 'Downloads');
        expect(form.isFile, isTrue);
        expect(article.sentences.join(), isNot(contains('helpful')));
      },
    );

    test(
      'shows the part it is about, and everything when that was renamed',
      () {
        final article = guide(academicRecordsPage);
        expect(headings(article.pick(only: 'transcript|outline')), [
          'Academic transcripts',
          'Course outlines',
        ]);
        expect(article.pick(only: 'no such heading'), article.sections);
        expect(headings(guide(examRequestsPage).pick(first: 'deferred')), [
          'Deferred examinations',
          'Extra time',
        ]);
      },
    );

    test('takes smaller headings along with the one above them', () {
      final article = guide(
        uctTemplate(
          '''
<h3>Laptops</h3><h4>Windows</h4><p>Install the sample file and restart the machine afterwards.</p>
<h3>Mobile</h3><h4>Android</h4><p>Install the sample app from the shop on your phone, then open it.</p>''',
        ),
      );
      expect(headings(article.pick(skip: '^mobile')), ['Laptops', 'Windows']);
      expect(headings(article.pick(only: '^mobile')), ['Mobile', 'Android']);
    });

    test('reads columns side by side one after the other', () {
      final article = guide(wifiPage('phone'));
      final at = headings(article.sections).indexOf('Undergraduates');
      expect(
        article.sections[at].text,
        'Ask in a student lab\nCall 021 555 0150',
      );
      expect(article.sections[at + 1].heading, 'Everyone else');
    });

    test('keeps a note across all columns and does not lose a word', () {
      final article = guide(
        uctTemplate(
          '''
<table><tr><th>Windows and Apple</th><th>Linux</th></tr>
<tr><td><p><strong>Windows:</strong></p><ol><li>Run the file you have downloaded.</li></ol></td><td><ol><li>Open the terminal and make the file executable.</li></ol></td></tr>
<tr><td colspan="2"><p>Register your laptop if you live in a residence.</p></td></tr></table>''',
        ),
      );
      expect(headings(article.sections), [
        'Windows and Apple',
        'Windows',
        'Linux',
      ]);
      expect(article.sections.last.text, contains('Register your laptop'));
    });

    test('knows which heading answers which situation', () {
      final article = guide(passwordPage);
      expect(article.choices, [
        (
          situation: 'You want to change your password.',
          heading: '1. Change your password',
        ),
        (
          situation: 'You have forgotten your password.',
          heading: '2. Reset a forgotten password',
        ),
      ]);
      expect(
        article.sections.expand((section) => section.blocks),
        isNot(contains(isA<LiveTable>())),
      );
    });

    test('leaves the table when its links lead nowhere on the page', () {
      final article = guide(
        passwordPage
            .replaceFirst('id="change"', 'id="moved"')
            .replaceFirst('id="forgot"', 'id="moved-too"'),
      );
      expect(article.choices, isEmpty);
      expect(
        article.sections.expand((section) => section.blocks),
        contains(isA<LiveTable>()),
      );
    });

    test('never repeats a bank account', () {
      final article = guide(paymentMethodsPage);
      expect(article.hasBankDetails, isTrue);
      final text = article.sections.map((section) => section.text).join('\n');
      expect(text, isNot(contains('888')));
      expect(text, isNot(contains('123456')));
      expect(text, contains('student number'));
      expect(guide(transportPage).hasBankDetails, isFalse);
    });

    test('leaves out a table of contents', () {
      final article = readGuide(
        practicalReply(
          uctTemplate(
            '''
<ul><li><a href="#a">One</a></li><li><a href="/students/example#b">Two</a></li></ul>
<h3 id="a">One</h3><p>${'Some text about the first. ' * 5}</p>
<h3 id="b">Two</h3><ul><li><a href="/students/other">Another page</a></li></ul>''',
          ),
        ),
      );
      expect(headings(article.sections), ['One', 'Two']);
    });

    for (final (name, page) in [
      ('an empty article', uctTemplate('')),
      ('a maintenance page', uctTemplate('<p>Back soon.</p>')),
      (
        'a page of another kind',
        '<html><body><p>${'x ' * 200}</p></body></html>',
      ),
    ]) {
      test('refuses $name, so the good copy stays', () {
        expect(() => guide(page), throwsFormatException);
        expect(() => parking(page), throwsFormatException);
      });
    }

    test('finds the one amount in a text', () {
      expect(onlyAmount('The cost is R145, payable here.'), 'R145');
      expect(onlyAmount('R1 250.50 a year'), 'R1 250.50');
      expect(onlyAmount('R20 or R30'), isNull);
      expect(onlyAmount('Free'), isNull);
    });
  });

  group('contacts', () {
    test('belong to the office they stand with', () {
      final offices = parking(parkingPage()).article.contacts;
      expect(offices.map((office) => office.name), [
        'Parking Office',
        'Visitor Centre',
      ]);
      final office = offices.first;
      // Printed above the name.
      expect(office.emails.single.address, 'traffic@example.uct.ac.za');
      expect(office.phones.single.label, '021 555 0112/3');
      expect(office.phones.single.link, Uri.parse('tel:+27215550112'));
      expect(office.hours, [
        'Monday to Thursday: 08:15–15:15',
        'Friday: 08:15–13:45',
      ]);
      expect(offices.last.hours, ['Hours: 07:15–15:45']);
    });

    test('tell a room from a time, and a street from a post box', () {
      final office = readContactPage(practicalReply(recordsOfficePage))
          .contacts
          .single;
      expect(office.name, 'Student Records Office');
      expect(office.place, ['Room 9.18, Example Building', 'Middle Campus']);
      expect(office.hours, [
        'Mondays and Tuesdays: 08:45 to 16:15',
        'Thursdays: 09:45 to 16:15',
      ]);
    });

    test('are not repeated in the text of the page', () {
      final article = readContactPage(practicalReply(disabilityPage));
      expect(article.contacts.single.place, [
        'Level 9, Example House',
        'Upper Campus',
      ]);
      expect(headings(article.sections), ['', 'Registering']);
      // An office page without anything else keeps its text.
      final office = readContactPage(
        practicalReply(
          uctTemplate(
            '<h2>Contact the office</h2><p>Level 9, Example House</p>'
            '<p>Tel: 021 555 0170</p><p>${'We answer in the order of arrival. ' * 4}</p>',
          ),
        ),
      );
      expect(office.sections, hasLength(1));
      expect(office.contacts, hasLength(1));
    });

    test('are none where a page only mentions a place', () {
      expect(guide(frontOfficePage).contacts, isEmpty);
      expect(guide(printersPage).contacts, isEmpty);
      expect(guide(printingPage).contacts, isEmpty);
    });

    test('become links in running text', () {
      final spans = withContactLinks(const [
        LiveSpan('Call +27 (0)21 555 0150 or write to a.b@example.uct.ac.za.'),
        LiveSpan('021 555 0199', strong: true),
      ]);
      expect(
        spans.map((span) => span.text).join(),
        'Call +27 (0)21 555 0150 or write to a.b@example.uct.ac.za.021 555 0199',
      );
      expect(spans.map((span) => span.link).nonNulls, [
        Uri.parse('tel:+27215550150'),
        Uri.parse('mailto:a.b@example.uct.ac.za'),
        Uri.parse('tel:+27215550199'),
      ]);
      const login = LiveSpan('Log in as username@wf.example.ac.za');
      expect(withContactLinks(const [login]), [login]);
      const fax = LiveSpan('Post or fax it (Fax: +27 (0)21 555 0188).');
      expect(withContactLinks(const [fax]), [fax]);
    });
  });

  group('parking', () {
    test('tells the discs apart', () {
      final guide = parking(parkingPage());
      expect(
        [for (final disc in guide.discs) (disc.name, disc.colour, disc.area)],
        [
          ('Red parking disc', DiscColour.red, null),
          ('Yellow parking disc', DiscColour.yellow, null),
          ('Doctoral parking disc – P77', null, 'P77'),
          ('Blue parking disc', DiscColour.blue, null),
          ('Green parking disc', DiscColour.green, null),
          ('Temporary parking disc', null, null),
          ('Black parking disc', DiscColour.black, null),
          ("Visitor's permit", null, null),
        ],
      );
    });

    test('says who, where and what for', () {
      final discs = parking(parkingPage()).discs;
      final blue = discs[3].rules.single;
      expect(blue.who, 'All students, except first-years');
      expect(
        blue.what,
        'Search for parking in an unmarked bay on every campus',
      );
      expect(blue.cost, 'An annual fee');
      expect(blue.users, {ParkingUser.student});

      final council = discs.first.rules[1];
      expect(council.who, 'Council members');
      expect(council.cost, 'Free of charge');
      expect(council.users, {ParkingUser.other});

      expect(discs[1].rules.single.more, [
        'Yellow discs do not count in red bays.',
      ]);
      expect(discs[6].users, {ParkingUser.student, ParkingUser.staff});
      expect(discs[7].users, {ParkingUser.other});
    });

    test('starts with the disc that is open to everybody', () {
      final guide = parking(parkingPage());
      List<String> names(ParkingUser user) => [
        for (final disc in guide.discsFor(user)) disc.name,
      ];
      expect(names(ParkingUser.student).take(2), [
        'Blue parking disc',
        'Green parking disc',
      ]);
      expect(names(ParkingUser.student), hasLength(6));
      expect(names(ParkingUser.staff), [
        'Red parking disc',
        'Yellow parking disc',
        'Black parking disc',
      ]);
      // The red one is for council members, not for whoever comes by.
      expect(names(ParkingUser.other), [
        "Visitor's permit",
        'Temporary parking disc',
        'Red parking disc',
      ]);
    });

    test('repeats a sentence it cannot take apart, whole', () {
      final rule = parking(parkingPage()).discs.first.rules.last;
      expect(rule.who, isNull);
      expect(rule.what, isNull);
      expect(rule.cost, isNull);
      expect(
        rule.text,
        'Students who help at the sports hall qualify for the bays behind it.',
      );
      expect(rule.users, {ParkingUser.student});
    });

    test('keeps every word of a rule it does take apart', () {
      for (final disc in parking(parkingPage()).discs) {
        for (final rule in disc.rules.where((rule) => rule.who != null)) {
          for (final part in [rule.who!, ...rule.more]) {
            expect(rule.text, contains(part));
          }
          expect(rule.text.toLowerCase(), contains(rule.what!.toLowerCase()));
        }
      }
    });

    test('collects the rules for everyone', () {
      final guide = parking(parkingPage());
      expect(guide.firstYears, [
        'First-year students may not park a car on the grounds.',
      ]);
      expect(
        guide.collecting,
        'Bring your student card when you collect your parking disc.',
      );
      expect(guide.rules.map((rule) => rule.text), [
        'Up to three students may share one blue disc.',
        'Discs count until 1 March of the next year.',
      ]);
      expect(guide.forms.single.label, 'Parking application form for students');
      expect(guide.trafficRules.single.label, 'Traffic rules for students');
      expect(guide.givesPrices, isFalse);
    });

    test('says until when a disc counts, and to whom it says so', () {
      final guide = parking(parkingPage());
      expect(guide.validUntil(ParkingUser.student), '1 March of the next year');

      final other = parking(
        parkingPage(
          discs: parkingDiscs.replaceFirst(
            'Discs count until 1 March of the next year.',
            'Staff discs are valid until 9 May.',
          ),
        ),
      );
      expect(other.validUntil(ParkingUser.staff), '9 May');
      expect(other.validUntil(ParkingUser.student), isNull);
    });

    test('names who a disc is for, also when the rest stays whole', () {
      final red = parking(parkingPage()).discs
          .firstWhere((disc) => disc.colour == DiscColour.red);
      final helpers = red.rules.last;
      expect(helpers.who, isNull);
      expect(helpers.holder, 'Students who help at the sports hall');
    });

    test('keeps the papers for staff and for students apart', () {
      final guide = parking(parkingPage());
      expect(
        guide.staffForms.single.label,
        'Parking application form for staff',
      );
      expect(guide.staffTrafficRules.single.label, 'Traffic rules for staff');
      expect(guide.forms.single.label, contains('students'));
    });

    test('is plain text once the discs are no longer listed', () {
      final guide = parking(
        parkingPage(
          discs:
              '<h3>Parking discs</h3><p>Every disc now costs the same and '
              'is sold online. Discs count for one car.</p>',
        ),
      );
      expect(guide.discs, isEmpty);
      expect(guide.rules, isEmpty);
      expect(guide.article.sections.last.text, contains('sold online'));
    });

    test('does not swap a full list for half a page', () {
      final full = parking(parkingPage());
      final one = parking(
        parkingPage(
          discs:
              '<h3>Parking discs</h3><p><strong>Blue parking disc</strong>'
              '</p><ul><li>All students may park.</li></ul>',
        ),
      );
      final none = parking(parkingPage(discs: ''));
      expect(plausibleParking(one, full), isFalse);
      expect(plausibleParking(one, null), isTrue);
      expect(plausibleParking(none, full), isTrue);
      expect(plausibleParking(full, full), isTrue);
    });

    test('says something about an area only when the page names it', () {
      final article = parking(parkingPage()).article;
      expect(parkingNotesFor(article, 'Quarry Parking P77'), [
        'A doctoral disc allows students to park in P77 on Upper Campus, '
            'above the old quarry.',
      ]);
      expect(parkingNotesFor(article, 'P7'), isEmpty);
      expect(parkingNotesFor(article, 'North Stop Parking'), isEmpty);
      expect(parkingNotesFor(guide(transportPage), 'Parking P88'), [
        'Travellers can use the P88 carpool parking lot if 4 cards are swiped '
            'at the boom.',
      ]);
    });
  });

  test('what changes from day to day grows old sooner than a rule', () {
    for (final source in [recordsOffice, feesOffice, paymentDeadlinesGuide]) {
      expect(source.goodFor, GoodFor.today, reason: source.id);
    }
    expect(printingPrices.goodFor, GoodFor.days);
    expect(wifiAndroidGuide.goodFor, GoodFor.weeks);
  });
}
