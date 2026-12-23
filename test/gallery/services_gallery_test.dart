import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/library/library_client.dart';
import 'package:ridge/api/polls/poll_client.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/services/uct_products.dart';
import 'package:ridge/features/services/faq_page.dart';
import 'package:ridge/features/services/library_page.dart';
import 'package:ridge/features/services/polls_page.dart';
import 'package:ridge/features/services/service_pages.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/campus_info_fixtures.dart';
import '../support/campus_snapshots.dart';
import 'gallery.dart';

http.Response reply(Object? data) => http.Response(
  jsonEncode(data),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

String ymd(int days) =>
    uctTime(DateTime.now())
        .add(Duration(days: days))
        .toIso8601String()
        .substring(0, 10)
        .replaceAll('-', '');

const _services = {
  '34909': ('UCT Libraries', ''),
  '34911': ('UCT email', ''),
  '71064': ('Amathuba', ''),
  '79981': ('Course Results', ''),
  '71132': ('Fee Account', ''),
  '79608': ('FAQ: Student Financial Aid', ''),
  '76762': ('Quick polls', ''),
  '3817': ('Timetables', ''),
  '4012': ('Maps', ''),
  '4119': ('UCT news', 'feed'),
  '23012': ('UCT Shuttle', 'guide'),
  '3609': ('Welcome', 'guide'),
  '82666': ('UCT Writing Centre', 'guide'),
  '15966': ('Student Wellness', 'guide'),
  '25056': ('Student Card', 'guide'),
  '25830': ('OIC Case Reporting', 'guide'),
  '50688': ('Careers Service', 'https://mycareer.example.test'),
  '50689': ('Career Guide', 'https://careers.example.test'),
  '3601': ('UCT Radio', 'https://radio.example.test'),
  '71130': ('Clubs', 'https://clubs.example.test'),
  '71131': ('Societies', 'https://societies.example.test'),
  '59214': ('Resource Booker', 'https://booker.example.test'),
  '78240': ('PG Events', 'https://events.example.test'),
  '54153': ('Phepha Apha-eFHS', 'https://handbook.example.test'),
  '23631': ('UCT Chatbot', 'https://wa.me/0'),
};

const _cardGuide = '''
<h2>Replace a lost card</h2>
<p style="color:#000080;font-family:Arial">Report a lost card straight away so that nobody else can use it to get into a residence or a computer lab. You can still write exams with another photo ID.</p>
<p>&nbsp;</p>
<ol>
<li>Block the card on <a href="https://example.test/cards">the Access Control page</a>.</li>
<li>Pay the replacement fee at any cashier. Keep the slip.</li>
<li>Bring the slip and your ID to the Access Control office on Upper Campus.</li>
</ol>
<p><strong>What it costs</strong></p>
<table bgcolor="#ffffff" border="1"><tr><th>Card</th><th>Fee</th></tr>
<tr><td>First card</td><td>Free</td></tr>
<tr><td>Lost or damaged</td><td>R 120</td></tr>
<tr><td>Stolen, with a case number</td><td>Free</td></tr></table>
<blockquote>Cards are printed while you wait, except in the first two weeks of a semester.</blockquote>
<h3>Opening hours</h3>
<p>Monday to Friday, 08:30 to 16:00. Call <a href="tel:0210000000">021 000 0000</a> before you make a special trip.</p>
<iframe src="https://www.google.com/maps/embed?pb=example"></iframe>
''';

List<GuideItem> _guides(String menu) => [
  for (final (index, json) in <Map<String, dynamic>>[
    {'desc': 'Get your first card', 'htmlContent': _cardGuide},
    {
      'desc': 'Replace a lost card',
      'htmlContent': _cardGuide,
      'items': [
        {
          'itemNo': 'fees',
          'desc': 'Fees and payment',
          'htmlContent': '<p>x</p>',
        },
        {'itemNo': 'hours', 'desc': 'Holiday hours', 'htmlContent': '<p>x</p>'},
      ],
    },
    {
      'desc': 'Access to buildings, labs and residences after hours',
      'items': [
        for (var i = 0; i < 6; i++) {'itemNo': 'a$i', 'desc': 'Building $i'},
      ],
    },
    {
      'desc': 'Discounts',
      'items': [
        for (var i = 0; i < 3; i++) {'itemNo': 'd$i', 'desc': 'Discount $i'},
      ],
    },
    {'desc': 'Book a photo session', 'url': 'https://example.test/book'},
    {'desc': 'Questions and answers', 'htmlContent': '<p>Example.</p>'},
  ].indexed)
    GuideItem.fromJson({'itemNo': '$menu-$index', ...json}, menuId: menu),
];

final _products = {
  '2062': {
    'baseUrl': 'https://uct.primo.exlibrisgroup.com',
    'vid': '27UCT_INST:27UCT',
  },
  '9143': {
    'results': true,
    'help': [
      'Quick polls are short questions from UCT departments. Most take under a minute.',
      'Anonymous polls do not store your student number with your answer.',
    ],
    'acknowledgement': [
      'Thank you. The Student Representative Council reads the results every Friday.',
    ],
  },
  '28023': {
    'categories': [
      {
        'title': 'Applying for funding',
        'items': [
          {
            'itemTitle': '1. How do I apply for NSFAS?',
            'description': '<p>Apply online at the <a href="https://example.test/nsfas">NSFAS website</a> before 31 January. You need:</p><ul><li>a certified copy of your ID</li><li>proof of household income for the last three months</li><li>your proof of registration</li></ul><p>UCT cannot apply for you, but the Financial Aid office can check your documents. See www.example.test/checklist for the full list.</p>',
            'url': 'https://funding.example.test/',
          },
          {
            'itemTitle':
                '2. When do applications close for returning students?',
            'description': '<p>Example.</p>',
          },
          {
            'itemTitle': '3. Can I appeal if my application was declined because of my marks last year?',
            'description': '<p>Example.</p>',
          },
        ],
      },
      {
        'title': 'Allowances',
        'items': [
          {
            'itemTitle': '4. When is the book allowance paid?',
            'description': '<p>Example.</p>',
          },
          {
            'itemTitle': '5. How do I change my bank details?',
            'description': '<p>Example.</p>',
          },
        ],
      },
      {
        'title': 'Fee clearance',
        'items': [
          {
            'itemTitle': '6. What is a fee block and how do I lift it?',
            'description': '<p>Example.</p>',
          },
        ],
      },
    ],
  },
};

Map<String, dynamic> _record(
  String id,
  String title,
  String type,
  String date, {
  String creator = '',
  String publisher = '',
  Map<String, dynamic>? best,
  List<Map<String, dynamic>> holding = const [],
  List<String> links = const [],
  String availability = '',
  Map<String, dynamic> more = const {},
}) => {
  'pnx': {
    'control': {
      'recordid': [id],
    },
    'display': {
      'title': [title],
      if (creator.isNotEmpty) 'creator': ['$creator\$\$Q$creator'],
      if (publisher.isNotEmpty) 'publisher': [publisher],
      'creationdate': [date],
      'type': [type],
      ...more,
    },
  },
  'delivery': {
    'availability': [availability],
    'bestlocation': ?best,
    'holding': holding,
    'link': [
      for (final label in links)
        {
          'linkType': 'linktorsrc',
          'displayLabel': label,
          'linkURL': 'https://library.example.test/$id',
        },
    ],
  },
};

final _catalogue = [
  _record(
    'alma-1',
    'Table Mountain : a natural history / Anton Example',
    'book',
    '2019',
    creator: 'Example, Anton',
    publisher: 'UCT Press',
    best: {
      'mainLocation': 'Main Library',
      'subLocation': 'African Studies, Level 4',
      'callNumber': 'BA 508.6873 EXAM',
      'availabilityStatus': 'available',
    },
    holding: [
      {
        'mainLocation': 'Main Library',
        'subLocation': 'African Studies, Level 4',
        'callNumber': 'BA 508.6873 EXAM',
        'availabilityStatus': 'available',
      },
      {
        'mainLocation': 'Bolus Herbarium Library',
        'subLocation': 'Reference',
        'callNumber': 'QK 402 EXA',
        'availabilityStatus': 'unavailable',
      },
    ],
    more: {
      'description': [
        'The mountain has more plant species on its slopes than the whole of the British Isles. This account follows a year on the plateau, from the first disas of January to the silver trees of the eastern slopes, and explains how fire, cloud and sandstone made room for so many of them. It includes keys to the common proteas and ericas, and maps of the paths that the public may walk.',
      ],
      'subject': ['Natural history', 'Table Mountain (South Africa)', 'Fynbos'],
      'language': ['English'],
      'format': ['312 pages, illustrations, maps, 25 cm'],
      'identifier': [r'$$CISBN$$V9780000000000'],
    },
  ),
  _record(
    'cdi-2',
    'Cloud water harvesting by fynbos on the upper slopes of Table Mountain',
    'article',
    '2023',
    creator: 'Sample, Naledi ; Person, Johan',
    publisher: 'Journal of Mountain Ecology',
    links: ['View full text'],
    availability: 'fulltext',
  ),
  _record(
    'alma-3',
    'Introduction to algorithms',
    'book',
    '2022',
    creator: 'Example, Thomas H.',
    best: {
      'mainLocation': 'Main Library',
      'subLocation': 'Short Loan',
      'callNumber': '005.1 INTR',
      'availabilityStatus': 'unavailable',
    },
  ),
  _record(
    'alma-4',
    'South African journal of botany',
    'journal',
    '1935-',
    links: ['Read online'],
    best: {
      'mainLocation': 'Bolus Herbarium Library',
      'callNumber': 'QK 1 SOUT',
      'availabilityStatus': 'available',
    },
  ),
  _record(
    'alma-5',
    'Fire and regeneration in the silver tree forests of the Cape Peninsula',
    'dissertation',
    '2017',
    creator: 'Sample, Khanya',
    links: ['OpenUCT'],
  ),
  _record(
    'alma-6',
    'The mountain in the sea',
    'video',
    '2011',
    best: {
      'mainLocation': 'Hiddingh Hall Library',
      'callNumber': 'DVD 591.77',
      'availabilityStatus': 'check_holdings',
    },
  ),
];

/// Answers like UCT and Primo. Set [failing] to lose the connection.
class _Campus {
  bool signedIn = true;
  bool failing = false;
  bool searchFinds = true;
  bool hang = false;
  Map<String, dynamic> loans = {
    'loan': [
      {
        'id': 'loan-1',
        'title': 'Operating systems : three easy pieces',
        'author': 'Example, Remzi',
        'mainlocationname': 'Main Library',
        'duedate': ymd(-2),
        'duehour': '2359',
        'loandate': ymd(-16),
        'renew': 'N',
      },
      {
        'id': 'loan-2',
        'title': 'Introduction to the theory of computation',
        'author': 'Example, Michael',
        'mainlocationname': 'Main Library',
        'duedate': ymd(1),
        'duehour': '2000',
        'loandate': ymd(-13),
        'renew': 'Y',
      },
      {
        'id': 'loan-3',
        'title': 'Principles and practice of structural equation modelling in the social sciences',
        'duedate': ymd(12),
        'duehour': '2359',
        'renew': 'Y',
      },
    ],
  };
  List<Map<String, dynamic>> polls = [
    {
      'pollId': 1,
      'pollOccurrenceId': 11,
      'enabled': true,
      'startDate': '2026-10-19T08:00:00Z',
      'poll': {
        'question': 'Which Jammie route needs a later last bus?',
        'responseType': 'SingleSelection',
        'pollAnswers': [
          for (final (i, name) in const [
            'Claremont',
            'Tugwell',
            'Hiddingh',
            'Forest Hill',
          ].indexed)
            {'answerId': i + 1, 'answerOrder': i, 'answer': name},
        ],
      },
    },
    {
      'pollId': 2,
      'pollOccurrenceId': 12,
      'enabled': true,
      'startDate': '2026-10-12T08:00:00Z',
      'poll': {
        'question': 'How have you been sleeping during the run-up to exams, and what would help you to rest?',
        'responseType': 'MultipleSelection',
        'anon': true,
        'wellbeingPoll': true,
        'pollAnswers': [
          for (final (i, name) in const [
            'Quieter residences',
            'Fewer 08:00 lectures',
            'Longer library hours',
            'Someone to talk to',
            'A gym that opens earlier',
            'I sleep well',
          ].indexed)
            {'answerId': i + 1, 'answerOrder': i, 'answer': name},
        ],
      },
    },
    {
      'pollId': 3,
      'pollOccurrenceId': 13,
      'enabled': true,
      'poll': {
        'question': 'What is one thing you would change about registration?',
        'responseType': 'FreeTextResponse',
        'pollAnswers': [
          {'answerId': 9, 'charLimit': 280},
        ],
      },
    },
  ];

  Future<http.Response> portal(http.Request r) async {
    final path = r.url.path;
    if (path == '/campusm/sso/state') {
      return signedIn
          ? reply({
              'personID': 123,
              'profileID': '13307',
              'firstname': 'Example',
              'authUserInfo': {'profileGroupId': '11769'},
            })
          : reply({});
    }
    if (failing) return http.Response('', 503);
    if (path.contains('almaprimo/token')) return reply({'token': 'delegated'});
    if (path.contains('getPollResponsesStats')) {
      return reply({
        'data': {
          'totalNumOfResponses': 1284,
          'pollAnswerStats': [
            {'answerId': 1, 'answer': 'Claremont', 'numOfResponses': 603},
            {'answerId': 2, 'answer': 'Tugwell', 'numOfResponses': 398},
            {'answerId': 3, 'answer': 'Hiddingh', 'numOfResponses': 77},
            {'answerId': 4, 'answer': 'Forest Hill', 'numOfResponses': 206},
          ],
        },
      });
    }
    if (path.contains('addPollResponse')) return reply(1);
    if (path.contains('/getPolls/')) {
      if (path.endsWith('/1')) return reply(polls);
      return reply([
        {
          ...polls.first,
          'selectedAnswer': '2',
          'selectedAnswerCreatedDate': '2026-10-20T10:00:00Z',
        },
        {
          ...polls[1],
          'selectedAnswer': '3',
          'selectedAnswerCreatedDate': '2026-09-02T10:00:00Z',
        },
      ]);
    }
    if (path == '/campusm/rss/feed') {
      return reply({
        'items': [
          for (final (title, body) in const [
            (
              'UCT astronomers map a river of gas between two galaxies',
              'The MeerKAT telescope caught a faint bridge of hydrogen that is longer than the Milky Way is wide. The team explains how a student project found it.',
            ),
            (
              'Main Library extends its hours for the exam period',
              'The Jagger Reading Room stays open until midnight from Monday.',
            ),
            (
              'New bursary for first-generation students in engineering',
              'Applications open next week and close at the end of November.',
            ),
            (
              'What the southeaster does to a city',
              'Climate scientists put sensors on forty rooftops to find out where the wind goes.',
            ),
            ('Graduation: dates and ceremonies for December', ''),
          ])
            {
              'title': title,
              'link': 'https://news.example.test/story',
              'description': body,
            },
        ],
      });
    }
    // Content refreshes never finish, so pages keep the copy they have.
    return Completer<http.Response>().future;
  }

  Future<http.Response> library(http.Request r) async {
    final path = r.url.path;
    if (hang) return Completer<http.Response>().future;
    if (failing) return http.Response('', 503);
    if (path.contains('/configuration/')) return reply({});
    if (path.endsWith('suprimaLogin')) {
      return http.Response(
        '',
        302,
        headers: {
          'location':
              'https://uct.primo.exlibrisgroup.com/discovery/search?jwt=token',
        },
      );
    }
    if (path.endsWith('/pnxs')) {
      return reply({
        'info': {'total': searchFinds ? 1284 : 0},
        'docs': searchFinds ? _catalogue : [],
      });
    }
    if (path.endsWith('/myaccount')) return reply({});
    if (path.endsWith('/renew_loans')) {
      return reply({
        'loans': {
          'loan': [
            {'renewed': 'Y'},
          ],
        },
      });
    }
    if (path.endsWith('/renew_all_loans')) {
      return reply({
        'loans': {
          'loan': [
            {
              'id': 'loan-2',
              'renewed': 'N',
              'renewmessage': 'Another reader has asked for this item.',
            },
            {'id': 'loan-3', 'renewed': 'Y'},
          ],
        },
      });
    }
    if (path.endsWith('/loans')) {
      return reply({
        'loans': r.url.queryParameters['type'] == 'history'
            ? {
                'loan': [
                  {
                    'title': 'Calculus : early transcendentals',
                    'author': 'Example, James',
                    'returndate': '20260614',
                  },
                  {
                    'title': 'A short history of the Cape',
                    'returndate': '20260301',
                  },
                ],
              }
            : loans,
      });
    }
    if (path.endsWith('/requests')) {
      return reply({
        'requests': {
          'request': [
            {
              'requestid': 'r1',
              'type': 'hold',
              'title': 'Clean code',
              'holdstatus': 'On the hold shelf',
              'mainlocationname': 'Main Library',
              'expirydate': ymd(1),
              'cancel': 'Y',
            },
          ],
        },
      });
    }
    if (path.endsWith('/fines')) {
      return reply({
        'fines': {
          'fine': [
            {
              'title': 'Operating systems : three easy pieces',
              'description': 'Overdue fine',
              'finesum': '24.00',
              'currency': 'ZAR',
            },
          ],
        },
      });
    }
    return reply({'blocksmessages': {}});
  }

  Future<T> run<T>(Future<T> Function() body) =>
      http.runWithClient(body, () => MockClient(library));
}

Future<CampusStore> _store(
  WidgetTester tester,
  _Campus campus, {
  Map<String, Object> saved = const {},
  StudentPortal? portal,
}) async => (await tester.runAsync(() async {
  SharedPreferences.setMockInitialValues({'contentProfile': '13307', ...saved});
  final store = CampusStore(
    await SharedPreferences.getInstance(),
    live: campusInfoLive(),
    portal:
        portal ??
        StudentPortal(
          client: MockClient(campus.portal),
          cookieReader: () async => campus.signedIn ? 'session=example' : '',
          cookieWriter: (_, _) async {},
        ),
  );
  if (campus.signedIn) await store.studentPortal.restore();
  final content = store.content;
  content
    ..features = [
      for (final MapEntry(key: id, value: (title, action)) in _services.entries)
        UctFeature.fromJson({
          'code': id,
          'desc': title,
          'menuRefCode': 'TILE',
          if (action.startsWith('https')) 'action': action,
          if (action == 'feed')
            'feeds': [
              {'desc': title, 'url': 'https://news.example.test/feed'},
            ],
        }),
    ]
    ..guides = {
      for (final MapEntry(key: id, value: (_, action)) in _services.entries)
        if (action == 'guide') id: _guides(id),
    }
    ..config = {'productContent': _products}
    ..updatedAt = DateTime.now().subtract(const Duration(days: 2))
    ..loading = false
    ..error = null;
  return store;
}))!;

/// Stays in one state, whatever is asked of it.
class _SessionPortal extends StudentPortal {
  _SessionPortal(this.session)
    : super(cookieReader: () async => '', cookieClearer: () async {});

  @override
  final StudentSession session;
  @override
  bool get offline => session == StudentSession.unconfirmed;
  @override
  String? get account => '123';
  @override
  Future<bool> restore() async => false;
}

/// The status line as it looks once a check has finished.
Future<void> _settleContent(WidgetTester tester, CampusStore store) async {
  store.content.loading = false;
  await store.content.setHidden('none', false);
  await tester.pumpAndSettle();
}

Future<void> _close(WidgetTester tester, CampusStore store) async {
  debugDisableShadows = true;
  await tester.pumpWidget(const SizedBox());
  // The store was made outside the clock of the test, so its last steps take
  // turns between both.
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(seconds: 20));
  }
  store.dispose();
}

void main() {
  useCampusSnapshots();
  setUpAll(loadGalleryFonts);
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  galleryTest('libraries: loans, results and a record', (
    tester,
    brightness,
    look,
  ) async {
    final campus = _Campus();
    final store = await _store(
      tester,
      campus,
      saved: {
        'libraryHistory': [
          'table mountain',
          'operating systems',
          'xhosa grammar',
          'statistical mechanics',
          'cape dutch architecture',
        ],
        'librarySaved': jsonEncode({
          'alma-1': _catalogue[0],
          'cdi-2': _catalogue[1],
          'alma-5': _catalogue[4],
        }),
      },
    );
    await campus.run(() async {
      await pumpGallery(
        tester,
        LibraryPage(store: store),
        brightness: brightness,
      );
      await shoot(tester, 'library-loans-$look');
      await tester.tap(find.text('Renew').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await shoot(tester, 'library-renewed-$look');
      await tester.pumpAndSettle(const Duration(seconds: 1));
      await tester.tap(find.text('Renew all'));
      await tester.pumpAndSettle();
      expect(find.text('1 of 2 loans renewed'), findsOneWidget);
      await shoot(tester, 'library-partly-renewed-$look');
      await tester.pumpAndSettle(const Duration(seconds: 1));
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -620),
      );
      await tester.pumpAndSettle();
      await shoot(tester, 'library-loans-end-$look');

      await tester.tap(find.text('See all'));
      await tester.pumpAndSettle();
      await shoot(tester, 'library-reading-list-$look');
      await tester.tap(find.byTooltip('Back').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Loan history'));
      await tester.pumpAndSettle();
      await shoot(tester, 'library-history-$look');
      await tester.tap(find.byTooltip('Back').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'table mountain');
      await tester.tap(find.byTooltip('Search the library'));
      await tester.pumpAndSettle();
      await shoot(tester, 'library-results-$look');
      await tester.tap(find.byTooltip('Search options'));
      await tester.pumpAndSettle();
      await shoot(tester, 'library-options-$look');
      await tester.tap(find.text('Show results'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('a natural history').first);
      await tester.pumpAndSettle();
      await shoot(tester, 'library-record-$look');
      await tester.drag(
        find.byType(CustomScrollView).last,
        const Offset(0, -560),
      );
      await tester.pumpAndSettle();
      await shoot(tester, 'library-record-more-$look');
    });
    await _close(tester, store);
  });

  galleryTest('libraries: other states', (tester, brightness, look) async {
    final campus = _Campus()
      ..signedIn = false
      ..searchFinds = false;
    var store = await _store(tester, campus);
    await campus.run(() async {
      await pumpGallery(
        tester,
        LibraryPage(store: store),
        brightness: brightness,
      );
      await shoot(tester, 'library-signed-out-$look');
      await tester.enterText(find.byType(TextField).first, 'tabel mountin');
      await tester.tap(find.byTooltip('Search the library'));
      await tester.pumpAndSettle();
      await shoot(tester, 'library-nothing-$look');
      campus.hang = true;
      await tester.tap(find.text('Books'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      await shoot(tester, 'library-searching-$look');
    });
    await _close(tester, store);

    final offline = _Campus()..failing = true;
    store = await _store(tester, offline);
    await offline.run(() async {
      await pumpGallery(
        tester,
        LibraryPage(store: store),
        brightness: brightness,
      );
      await shoot(tester, 'library-offline-$look');
    });
    await _close(tester, store);
  });

  galleryTest('sessions that ended or cannot be checked', (
    tester,
    brightness,
    look,
  ) async {
    for (final (name, session, title) in const [
      ('ended', StudentSession.ended, 'Your UCT sign-in ended'),
      ('no-signal', StudentSession.unconfirmed, 'Couldn’t load '),
      ('visitor', StudentSession.visitor, 'Sign in with UCT'),
    ]) {
      final campus = _Campus()..signedIn = false;
      final store = await _store(
        tester,
        campus,
        portal: _SessionPortal(session),
      );
      await campus.run(() async {
        await pumpGallery(
          tester,
          LibraryPage(key: UniqueKey(), store: store),
          brightness: brightness,
        );
        expect(find.textContaining(title), findsOneWidget);
        await shoot(tester, 'library-$name-$look');
        await pumpGallery(
          tester,
          QuickPollsPage(key: UniqueKey(), store: store),
          brightness: brightness,
        );
        expect(find.textContaining(title), findsOneWidget);
        await shoot(tester, 'polls-$name-$look');
        // Without signal nobody is asked for an account they have given.
        await pumpGallery(
          tester,
          ServiceDirectoryPage(key: UniqueKey(), store: store),
          brightness: brightness,
        );
        expect(
          find.text('UCT account'),
          session == StudentSession.unconfirmed ? findsNothing : findsWidgets,
        );
        await shoot(tester, 'directory-$name-$look');
        if (session == StudentSession.unconfirmed) return;

        // A phone that never had a copy of what UCT gives to accounts only.
        store.content
          ..features = []
          ..config = {};
        for (final (page, screen) in [
          ('directory', ServiceDirectoryPage(key: UniqueKey(), store: store)),
          ('faq', FinancialAidPage(key: UniqueKey(), store: store)),
        ]) {
          await pumpGallery(tester, screen, brightness: brightness);
          expect(find.textContaining(title), findsOneWidget);
          await shoot(tester, '$page-$name-empty-$look');
        }
      });
      await _close(tester, store);
    }
  });

  galleryTest('records of other kinds', (tester, brightness, look) async {
    final campus = _Campus();
    final store = await _store(tester, campus);
    for (final (name, index) in const [
      ('article', 1),
      ('unavailable', 2),
      ('thesis', 4),
      ('video', 5),
    ]) {
      await pumpGallery(
        tester,
        LibraryRecordPage(
          key: ValueKey(index),
          record: LibraryRecord.fromJson(_catalogue[index]),
          store: store,
          onSave: () {},
          saved: index == 2,
          onCheck: index == 4 ? (_) {} : null,
        ),
        brightness: brightness,
      );
      await shoot(tester, 'library-record-$name-$look');
    }
    await _close(tester, store);
  });

  galleryTest('all services', (tester, brightness, look) async {
    final campus = _Campus();
    final store = await _store(
      tester,
      campus,
      saved: {
        'favorites': ['service:15966', 'service:82666'],
      },
    );
    await pumpGallery(
      tester,
      ServiceDirectoryPage(store: store),
      brightness: brightness,
    );
    await shoot(tester, 'directory-$look');
    await tester.enterText(find.byType(TextField), 'shuttle');
    await tester.pumpAndSettle();
    await shoot(tester, 'directory-search-$look');
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Arrange services'));
    await tester.pumpAndSettle();
    await store.content.setHidden('50689', true);
    await tester.pumpAndSettle();
    await shoot(tester, 'directory-arrange-$look');
    await tester.tap(find.text('Tiles'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back').last);
    await tester.pumpAndSettle();
    await shoot(tester, 'directory-tiles-$look');
    store.content
      ..features = []
      ..error = 'UCT content is unavailable.';
    await store.content.setGridView(false);
    await tester.pumpAndSettle();
    await shoot(tester, 'directory-failed-$look');
    await _close(tester, store);
  });

  galleryTest('guides', (tester, brightness, look) async {
    final campus = _Campus();
    final store = await _store(tester, campus);
    final guides = store.content.guides['25056']!;
    await pumpGallery(
      tester,
      GuideMenuPage(store: store, title: 'Student Card', items: guides),
      brightness: brightness,
    );
    await shoot(tester, 'guide-menu-$look');
    await tester.tap(find.text('Replace a lost card'));
    await tester.pumpAndSettle();
    await shoot(tester, 'guide-article-$look');
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -900),
    );
    await tester.pumpAndSettle();
    await shoot(tester, 'guide-article-end-$look');
    await _close(tester, store);
  });

  galleryTest('financial aid', (tester, brightness, look) async {
    final campus = _Campus();
    final store = await _store(tester, campus);
    await pumpGallery(
      tester,
      FinancialAidPage(store: store),
      brightness: brightness,
    );
    await _settleContent(tester, store);
    await shoot(tester, 'faq-$look');
    await tester.tap(find.text('1. How do I apply for NSFAS?'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save').first);
    await tester.pumpAndSettle();
    await shoot(tester, 'faq-open-$look');
    await tester.enterText(find.byType(TextField), 'parking');
    await tester.pumpAndSettle();
    await shoot(tester, 'faq-none-$look');
    await _close(tester, store);
  });

  galleryTest('polls', (tester, brightness, look) async {
    final campus = _Campus();
    final store = await _store(tester, campus);
    await pumpGallery(
      tester,
      QuickPollsPage(store: store),
      brightness: brightness,
    );
    await shoot(tester, 'polls-$look');
    await tester.tap(find.text('Tugwell'));
    await tester.pumpAndSettle();
    await shoot(tester, 'poll-choosing-$look');
    await tester.tap(find.text('Send answer'));
    await tester.pumpAndSettle();
    await shoot(tester, 'poll-sent-$look');
    await tester.tap(find.text('Back to polls'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Answered'));
    await tester.pumpAndSettle();
    await shoot(tester, 'polls-answered-$look');
    await pumpGallery(
      tester,
      PollDetailPage(
        store: store,
        poll: QuickPoll.fromJson(campus.polls[1]),
        client: PollClient(store.studentPortal),
        history: false,
        config: const {},
        initialChoice: '3',
      ),
      brightness: brightness,
    );
    await tester.tap(find.text('Someone to talk to'));
    await tester.pumpAndSettle();
    await shoot(tester, 'poll-multiple-$look');
    await pumpGallery(
      tester,
      PollDetailPage(
        key: const ValueKey('text'),
        store: store,
        poll: QuickPoll.fromJson(campus.polls[2]),
        client: PollClient(store.studentPortal),
        history: false,
        config: const {},
      ),
      brightness: brightness,
    );
    await tester.enterText(
      find.byType(TextField),
      'Let us save a draft timetable before the portal opens.',
    );
    await tester.pumpAndSettle();
    await shoot(tester, 'poll-text-$look');
    await _close(tester, store);

    final guest = _Campus()..signedIn = false;
    final other = await _store(tester, guest);
    await pumpGallery(
      tester,
      QuickPollsPage(key: UniqueKey(), store: other),
      brightness: brightness,
    );
    await shoot(tester, 'polls-signed-out-$look');
    await _close(tester, other);
  });

  galleryTest('news', (tester, brightness, look) async {
    final campus = _Campus();
    final store = await _store(tester, campus);
    await pumpGallery(
      tester,
      NewsPage(store: store, feature: store.content.feature('4119')!),
      brightness: brightness,
    );
    await shoot(tester, 'news-$look');
    campus.failing = true;
    await pumpGallery(
      tester,
      NewsPage(
        key: UniqueKey(),
        store: store,
        feature: store.content.feature('4119')!,
      ),
      brightness: brightness,
    );
    await shoot(tester, 'news-failed-$look');
    await _close(tester, store);
  });

  galleryTest('web pages', (tester, brightness, look) async {
    for (final (name, waiting, failure) in const [
      ('loading', true, null),
      ('failed', false, 'Check your connection, then try again.'),
    ]) {
      await pumpGallery(
        tester,
        RidgeWebPage(
          title: 'Resource Booker',
          host: 'bookmyresource.uct.ac.za',
          progress: waiting ? .4 : null,
          onReload: () {},
          child: WebPageStage(
            waiting: waiting,
            failure: failure,
            onRetry: () {},
            onBrowser: () {},
            child: const ColoredBox(color: Colors.white),
          ),
        ),
        brightness: brightness,
        settle: false,
      );
      await tester.pump(const Duration(seconds: 1));
      await shoot(tester, 'web-$name-$look');
    }
  });

  Future<void> open(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).first);
    await tester.pumpAndSettle();
  }

  Future<void> openBesideList(WidgetTester tester, String text) async {
    if (RidgeWindow(tester.view.physicalSize / 2).splits) {
      await tester.dragUntilVisible(
        find.text(text),
        find.byType(CustomScrollView).first,
        const Offset(0, -120),
      );
      await Scrollable.ensureVisible(
        tester.element(find.text(text).first),
        alignment: .5,
      );
      await tester.pumpAndSettle();
      await open(tester, text);
    }
  }

  Future<void> scroll(WidgetTester tester, double by) async {
    await tester.drag(find.byType(CustomScrollView).last, Offset(0, -by));
    await tester.pumpAndSettle();
  }

  _onDevices('library', (store, _) => LibraryPage(store: store));
  _onDevices(
    'library-end',
    (store, _) => LibraryPage(store: store),
    visit: (tester) async {
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
    },
  );
  _onDevices(
    'library-results',
    (store, _) => LibraryPage(store: store),
    visit: (tester) async {
      await tester.enterText(find.byType(TextField).first, 'table mountain');
      await tester.tap(find.byTooltip('Search the library'));
      await tester.pumpAndSettle();
      await openBesideList(tester, 'Introduction to algorithms');
    },
  );
  _onDevices(
    'library-record',
    (store, _) => LibraryRecordPage(
      record: LibraryRecord.fromJson(_catalogue[0]),
      store: store,
      onSave: () {},
      saved: true,
    ),
  );
  _onDevices(
    'library-record-end',
    (store, _) => LibraryRecordPage(
      record: LibraryRecord.fromJson(_catalogue[0]),
      store: store,
      onSave: () {},
      saved: true,
    ),
    visit: (tester) => scroll(tester, 900),
  );
  _onDevices('directory', (store, _) => ServiceDirectoryPage(store: store));
  _onDevices(
    'directory-open',
    (store, _) => ServiceDirectoryPage(store: store),
    visit: (tester) async {
      await tester.enterText(find.byType(TextField).first, 'card');
      await tester.pumpAndSettle();
      await open(tester, 'Student Card');
    },
  );
  _onDevices('directory-tiles', (store, _) {
    store.content.setGridView(true);
    return ServiceDirectoryPage(store: store);
  });
  _onDevices('arrange', (store, _) => PersonaliseServicesPage(store: store));
  _onDevices(
    'guide-menu',
    (store, _) => GuideMenuPage(
      store: store,
      title: 'Student Card',
      items: store.content.guides['25056']!,
    ),
    visit: (tester) => openBesideList(tester, 'Replace a lost card'),
  );
  _onDevices(
    'guide',
    (store, _) =>
        GuidePage(store: store, item: store.content.guides['25056']![1]),
  );
  _onDevices(
    'faq',
    (store, _) => FinancialAidPage(
      store: store,
      initialEntry: FaqEntry.parse(
        object(object(store.content.config['productContent'])['28023']),
      ).first.id,
    ),
  );
  _onDevices(
    'polls',
    (store, _) => QuickPollsPage(store: store),
    visit: (tester) => openBesideList(tester, 'Tugwell'),
  );
  _onDevices(
    'poll',
    (store, campus) => PollDetailPage(
      store: store,
      poll: QuickPoll.fromJson(campus.polls[1]),
      client: PollClient(store.studentPortal),
      history: false,
      config: const {},
    ),
  );
  _onDevices(
    'news',
    (store, _) =>
        NewsPage(store: store, feature: store.content.feature('4119')!),
  );
  _onDevices(
    'web-failed',
    (_, _) => RidgeWebPage(
      title: 'Resource Booker',
      host: 'bookmyresource.uct.ac.za',
      onReload: () {},
      child: WebPageStage(
        waiting: false,
        failure: 'Check your connection, then try again.',
        onRetry: () {},
        onBrowser: () {},
        child: const ColoredBox(color: Colors.white),
      ),
    ),
  );

  testWidgets(
    'a tablet keeps the list, the open item and the bookmark in step',
    (tester) async {
      final campus = _Campus();
      final store = await _store(tester, campus);
      await campus.run(() async {
        await pumpGallery(
          tester,
          LibraryPage(store: store),
          size: galleryDevices['tablet-side']!.size,
        );
        await tester.enterText(find.byType(TextField).first, 'table mountain');
        await tester.tap(find.byTooltip('Search the library'));
        await tester.pumpAndSettle();
        await open(tester, 'Introduction to algorithms');

        // Both the list and the record are on screen, and agree on what is saved.
        expect(find.text('6 results'), findsNothing);
        expect(find.text('005.1 INTR'), findsOneWidget);
        expect(find.byTooltip('Remove from reading list'), findsNothing);
        await tester.tap(find.byTooltip('Save to reading list').last);
        await tester.pumpAndSettle(const Duration(seconds: 1));
        expect(find.byTooltip('Remove from reading list'), findsNWidgets(2));

        // Folding the screen keeps the record, and Back returns to the results.
        tester.view.physicalSize = phone * 2;
        await tester.pumpAndSettle();
        expect(find.text('005.1 INTR'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Introduction to algorithms'), findsOneWidget);
        expect(find.text('table mountain'), findsOneWidget);
        // The next Back leaves the results for the loans.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('On loan'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
      await _close(tester, store);
    },
  );

  testWidgets('an unfolded answer moves beside the questions and back', (
    tester,
  ) async {
    final store = await _store(tester, _Campus());
    await pumpGallery(tester, FinancialAidPage(store: store));
    await open(tester, '1. How do I apply for NSFAS?');
    expect(
      find.textContaining('certified copy', findRichText: true),
      findsWidgets,
    );

    tester.view.physicalSize = galleryDevices['tablet-side']!.size * 2;
    await tester.pumpAndSettle();
    expect(find.text('1. How do I apply for NSFAS?'), findsWidgets);
    expect(
      find.textContaining('certified copy', findRichText: true),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
    await _close(tester, store);
  });
}

/// [galleryDeviceTest] for pages that need a store and a signed-in campus.
void _onDevices(
  String name,
  Widget Function(CampusStore store, _Campus campus) page, {
  Future<void> Function(WidgetTester tester)? visit,
}) {
  for (final MapEntry(key: device, value: spec) in galleryDevices.entries) {
    galleryTest('$name on $device', (tester, brightness, look) async {
      final campus = _Campus();
      final store = await _store(
        tester,
        campus,
        saved: {
          'favorites': ['service:15966'],
          'libraryHistory': ['table mountain', 'operating systems'],
          'librarySaved': jsonEncode({
            'alma-1': _catalogue[0],
            'cdi-2': _catalogue[1],
            'alma-5': _catalogue[4],
            'alma-4': _catalogue[3],
          }),
        },
      );
      await campus.run(() async {
        await pumpGallery(
          tester,
          page(store, campus),
          brightness: brightness,
          size: spec.size,
          insets: spec.insets,
          textScale: spec.text,
        );
        await visit?.call(tester);
        await shoot(tester, '$name-$device-$look');
      });
      await _close(tester, store);
    });
  }
}
