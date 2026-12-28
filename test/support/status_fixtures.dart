import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/transport/reach.dart';
import 'package:ridge/data/live/live.dart';

import 'campus_info_fixtures.dart' show campusInfoNow;

/// Made-up copies of the pages on which ICTS says that something is down. The
/// structure is that of the real ones at the end of 2026, the texts, dates and
/// addresses are invented.

/// 10:20 on Wednesday 17 March 2027, as an instant.
final statusInstant = campusInfoNow.subtract(const Duration(hours: 2));

/// An article in the list of ICTS's news. [posted] is as the page prints it:
/// "Wed, 03/17/2027 - 09:41", the month first.
typedef NewsItem = (String title, String posted);

String slugOf(String title) => title
    .toLowerCase()
    .replaceAll(RegExp('[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-|-$'), '');

String newsPage(List<NewsItem> items) =>
    '''
<!DOCTYPE html><html><head><title>News archive | UCT ICTS</title></head><body>
<main><article class="node node--type-page node--view-mode-full"><h1>News archive</h1>
<div class="views-element-container"><div class="view view-uct-archive view-id-uct_archive view-display-id-bk_archive">
<div class="view-content"><h3>March 2027</h3>
${[for (final (title, posted) in items) '''
<div class="archive--item"><span class="node__title"><a href="/articles/${slugOf(title)}" rel="bookmark"><span property="schema:name" class="field field--name-title field--type-string field--label-hidden">$title</span></a></span>
<span property="schema:name" content="$title" class="rdf-meta hidden"></span>  -  $posted</div>
'''].join()}
</div></div></div></article></main><footer>ICTS</footer></body></html>''';

/// A row on "Service status": its first and last day, and what it says.
typedef BoardItem = ({String title, String from, String until, String text});

String boardPage([List<BoardItem> items = const []]) =>
    '''
<!DOCTYPE html><html><head><title>Service Status | UCT ICTS</title></head><body>
<main><article class="node node--view-mode-full"><h1 class="node__title">Service Status</h1>
<div class="noticeboard"><div class="view view-uct-notices view-id-uct_notices view-display-id-bk_notice_table">
<div class="view-filters"><form><select><option>Urgent announcements</option></select><input name="before"></form></div>
${items.isEmpty ? '<div class="view-empty">No upcoming notices. Please try again later.</div>' : '''
<div class="view-content"><div class="table-scroll"><table class="cols-5"><thead><tr><th>Date</th><th>Title</th><th>Description</th><th>Type</th><th>File(s)</th></tr></thead><tbody>
${[for (final item in items) '''
<tr><td class="views-field views-field-field-daterange"><time datetime="${item.from}T12:00:00Z" class="datetime">${item.from}</time> - <time datetime="${item.until}T12:00:00Z" class="datetime">${item.until}</time></td>
<td class="views-field views-field-title">${item.title}</td>
<td class="views-field views-field-body"><p>${item.text}</p></td>
<td class="views-field views-field-field-type-ref">Urgent announcements</td>
<td class="views-field views-field-field-file-ref-multi"></td></tr>
'''].join()}
</tbody></table></div></div>'''}
</div></div></article></main></body></html>''';

/// The Sundays of 2027, as (time, day, what).
const planSundays = [
  ('09:00 to 17:00', 'Sunday 21 February', 'Scheduled maintenance'),
  ('09:00 to 17:00', 'Sunday 28 March', 'Scheduled maintenance'),
  ('08:00 to 17:00', 'Sunday 25 April', 'Scheduled maintenance'),
];

String planPage([
  List<(String, String, String)> rows = planSundays,
  int year = 2027,
]) =>
    '''
<!DOCTYPE html><html><head><title>Maintenance slots | UCT ICTS</title></head><body>
<main><article class="node node--view-mode-full"><h1 class="node__title">Scheduled ICTS maintenance slots</h1>
<div class="field--name-body"><p>ICTS works on its systems on one Sunday a month.</p>
<h4>Affected services</h4><p>Amathuba, UCT email and other Microsoft services will not be impacted during these maintenance slots. However, all other UCT services (including PeopleSoft and eduroam connectivity) will be unavailable.</p>
<h4>Scheduled maintenance slots for $year</h4>
<table><tbody><tr><td>Date and time</td><td>Slot</td><td>Details</td></tr>
${[for (final (time, day, what) in rows) '<tr><td>$time<br>$day</td><td>$what</td><td>Limited ICT services will be available, unless advised to the contrary.</td></tr>'].join('\n')}
</tbody></table></div></article></main></body></html>''';

/// The page of one article. Times are as in its head: "2027-03-17T09:41:06+0200".
String articlePage(
  String title,
  List<String> paragraphs, {
  String posted = '2027-03-17T09:41:06+0200',
  String? changed,
}) =>
    '''
<!DOCTYPE html><html><head><title>$title | UCT ICTS</title>
<meta property="article:published_time" content="$posted">
<meta property="article:modified_time" content="${changed ?? posted}"></head><body>
<main><article class="node node--type-article node--view-mode-full"><h1 class="node__title">$title</h1>
<div class="clearfix text-formatted field field--name-body">${[for (final text in paragraphs) '<p>$text</p>'].join()}</div>
</article><aside><article class="node--view-mode-teaser"><h2>Problem affecting something older</h2><time datetime="2026-11-25">25 Nov</time></article></aside></main></body></html>''';

const serviceDeskPage = '''
<!DOCTYPE html><html><body><main><article class="node node--view-mode-full"><h1 class="node__title">IT service desk</h1>
<div class="field--name-body"><p>The IT service desk helps students and staff with computers, accounts and the network.</p>
<h4>IT service desk</h4><p>Tel: 021 650 0000</p><p>Email: <a href="mailto:helpdesk@example.uct.ac.za">helpdesk@example.uct.ac.za</a></p>
<p>Monday to Friday: 08:00-17:00</p></div></article></main></body></html>''';

const wifiPage = '''
<!DOCTYPE html><html><body><main><article class="node node--view-mode-full"><h1 class="node__title">Connect your device</h1>
<div class="field--name-body"><h4>Set up your connection</h4><p>Choose eduroam in the settings of your device and sign in with your UCT network password.</p><ol><li>Open Settings.</li><li>Choose Wi-Fi.</li><li>Tap eduroam and type your username, followed by the address of your account.</li><li>Leave every other setting as it is, and tap Connect.</li></ol><p>Your device finds the network by itself from then on, in every building on campus.</p></div></article></main></body></html>''';

/// Everyday news, which is about nothing that is down.
const NewsItem quietNews = (
  'New laptops for student loans',
  'Mon, 03/08/2027 - 11:02',
);
const NewsItem olderProblem = (
  'Resolved: Problem affecting external mail',
  'Tue, 02/09/2027 - 13:33',
);
const NewsItem amathubaDown = (
  'Problem affecting access to Amathuba',
  'Wed, 03/17/2027 - 09:41',
);
final amathubaArticle = articlePage(amathubaDown.$1, [
  'ICTS is aware of a problem affecting access to Amathuba. Some students can’t sign in, and pages load slowly for others.',
  'We are working with the supplier and will post an update when the problem has been resolved.',
], changed: '2027-03-17T10:05:00+0200');

/// Everything ICTS says, over a client that counts who is asked.
class StatusPages {
  StatusPages({
    this.news = const [quietNews, olderProblem],
    this.board = const [],
    this.articles = const {},
    this.guides = const {},
    this.now,
  });

  List<NewsItem> news;
  List<BoardItem> board;

  /// Pages by the title of their article.
  Map<String, String> articles;

  /// Other pages by a part of their address.
  Map<String, String> guides;
  DateTime Function()? now;

  /// Answers for any address that contains the key, before everything else.
  final instead = <String, Future<http.Response> Function()>{};
  final asked = <String>[];
  final headers = <Map<String, String>>[];

  int askedFor(String part) => asked.where((url) => url.contains(part)).length;

  late final live = LiveData(
    client: MockClient((request) async {
      final url = '${request.url}';
      asked.add(url);
      headers.add(request.headers);
      for (final MapEntry(:key, :value) in instead.entries) {
        if (url.contains(key)) return value();
      }
      final page = switch (url) {
        _ when url.endsWith('/news-archive') => newsPage(news),
        _ when url.endsWith('/service-status') => boardPage(board),
        _ when url.contains('maintenance-slots') => planPage(),
        _ when url.endsWith('/it-service-desk') => serviceDeskPage,
        _ => [
          for (final MapEntry(:key, :value) in articles.entries)
            if (url.endsWith('/articles/${slugOf(key)}')) value,
          for (final MapEntry(:key, :value) in guides.entries)
            if (url.contains(key)) value,
        ].firstOrNull,
      };
      return page == null
          ? http.Response('Not found', 404)
          : http.Response.bytes(
              utf8.encode(page),
              200,
              headers: {'content-type': 'text/html; charset=utf-8'},
            );
    }),
    storage: LiveStorage.memory(),
    now: now ?? () => statusInstant,
  );
}

/// What Ridge would have seen of the services by [statusInstant].
void seeReach({
  Map<String, DateTime> answered = const {},
  Map<String, DateTime> failed = const {},
  Map<String, DateTime> errorPages = const {},
}) => Reach.instance.seen(
  answered: answered,
  failed: failed,
  errorPages: errorPages,
);

/// What every address of UCT's website answers while it is down: a full page
/// that calls itself a success and has the error in its title.
Future<http.Response> websiteDown() async => http.Response(
  '<!DOCTYPE html><html><head><meta charset="utf-8">'
  '<title>503 | University of Cape Town</title></head><body><main>'
  '<h1>Sorry, this page is taking a break</h1>${'<p>&nbsp;</p>' * 30000}'
  '</main></body></html>',
  200,
  headers: {'content-type': 'text/html; charset=utf-8'},
);
