import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/data/live/live.dart';

/// Made-up pages with the structure of the UCT pages behind the practical
/// guides. Every rule, name, number and price in here is invented.

/// What the clocks at UCT show in these tests.
final practicalNow = DateTime.utc(2027, 3, 17, 10, 20);

String uctTemplate(
  String body, {
  String title = 'Example',
  String summary = '',
  String aside = '',
}) =>
    '''
<!DOCTYPE html><html><head><title>$title</title></head><body>
<nav><a href="/menu">Menu</a></nav>
<div class="region region-hero"><h1 class="node__title">$title</h1>
<div class="field--name-body"><p>$summary</p></div></div>
<div class="region region-content">
<article class="node node--type-page node--view-mode-full">
<section class="node__section">$body</section>
${aside.isEmpty ? '' : '<aside class="node__aside">$aside</aside>'}
<div class="rw-paragraph--feedback-form"><p>Was this page helpful?</p></div>
</article></div><footer>Footer</footer></body></html>''';

LiveReply practicalReply(String page, {String path = '/students/example'}) =>
    LiveReply.text(
      page,
      address: 'https://uct.ac.za$path',
      checkedAt: practicalNow.subtract(const Duration(hours: 4)),
    );

const parkingDiscs = '''
<h3>Parking discs</h3>
<p class="note">Bring your student card when you collect your parking disc.</p>
<p>Discs are only valid for the vehicle they were bought for. First-year students may not park a car on the grounds.</p>
<p>The following discs are available:</p>
<p><strong>Red parking disc</strong></p>
<ul>
<li>All staff may purchase these parking discs for an annual fee. This allows them to park in a marked red bay.</li>
<li>Council members are entitled to obtain this disc, free of charge. This entitles them to park in any red bay.</li>
<li>Students who help at the sports hall qualify for the bays behind it.</li>
</ul>
<p><strong>Yellow parking disc</strong></p>
<ul><li>All staff may purchase this parking disc for an annual fee. This allows them to search for parking in yellow bays. Yellow discs do not count in red bays.</li></ul>
<div class="alert"><p><strong>Doctoral parking disc – P77</strong></p>
<p>Sixty of these are sold in person, first come, first served.</p>
<p>*a doctoral disc allows students to park in P77 on Upper Campus, above the old quarry.</p></div>
<p><strong>Blue parking disc</strong></p>
<ul><li>All students, except first-years, may purchase this parking disc for an annual fee. This allows them to search for parking in an unmarked bay on every campus.</li></ul>
<p><strong>Green parking disc</strong></p>
<ul><li>All students living in Sample Hall may purchase this parking disc for an annual fee. This allows them to park in a numbered bay between the residences.</li></ul>
<p><strong>Temporary parking disc</strong></p>
<ul>
<li>Visitors who stay longer than a day may purchase this parking disc for a daily fee. This allows them to park in yellow or unmarked bays.</li>
<li>Students, second-year and above, may buy one from the visitor centre by the day, week or month.</li>
</ul>
<p><strong>Black parking disc</strong></p>
<ul><li>All staff and students who come by motorcycle are required to purchase this parking disc for an annual fee. This allows them to park in motorcycle bays.</li></ul>
<p><strong>Visitor's permit</strong></p>
<ul><li>Casual visitors (anyone who is not a student or staff member) may obtain a visitor's permit, free of charge. This allows them to park in a visitor's bay until the time on the permit.</li></ul>
<p>Up to three students may share one blue disc.</p>
<p>Discs count until 1 March of the next year.</p>''';

const parkingAside = '''
<h3>Contact us</h3>
<p><a href="mailto:traffic@example.uct.ac.za">traffic@example.uct.ac.za</a></p>
<p><strong>Parking Office</strong><br>Tel: +27 (0)21 555 0112/3</p>
<p><strong>Open:</strong><br>Monday to Thursday: 08:15–15:15<br>Friday: 08:15–13:45</p>
<p><strong>Visitor Centre</strong><br>Tel: 021 555 0140<br>Hours: 07:15–15:45</p>''';

String parkingPage({
  String discs = parkingDiscs,
  String aside = parkingAside,
}) => uctTemplate(
  '''
<p>Everyone who parks on the grounds needs a disc that can be seen from outside.</p>
<div class="alert"><p><a href="/students/media/9001">Parking application form for students</a></p>
<p><a href="/students/media/9002">Parking application form for staff</a></p></div>
<h3>Traffic rules</h3>
<ul><li><a href="/students/media/9003">Traffic rules for students</a></li>
<li><a href="/students/media/9004">Traffic rules for staff</a></li></ul>
$discs''',
  title: 'Campus parking',
  aside: aside,
);

final transportPage = uctTemplate(
  '''
<h3>Buses</h3><ul><li>The shuttle runs every day.<ul><li>Show your card.</li></ul></li><li>City buses stop on the main road.</li></ul>
<h3>Driving in</h3><p>First-years can apply to park at the monument, a short walk away.</p>
<h3>Carpooling</h3><p>Travellers can use the P88 carpool parking lot if 4 cards are swiped at the boom. The car needs a disc.</p>
<h3>On foot</h3><p>Walk in a group after dark and keep to the official routes, which have emergency points along the way.</p>''',
  title: 'Transport and parking',
);

final cardPage = uctTemplate(
  '''
<p class="note">Register first, then collect your card.</p>
<p>The office makes and replaces cards. If you need a replacement card the following conditions apply:</p>
<ul>
<li><strong>Lost or badly damaged cards:</strong> You pay for a new one. The cost is R145, payable at the sample cashier. Bring the receipt.</li>
<li><strong>Worn cards:</strong> A card that is worn from normal use is replaced free of charge.</li>
<li><strong>Stolen cards:</strong> A stolen card is replaced free of charge if you bring an affidavit from the police.</li>
<li><strong>Proof of identification:</strong> Bring an identity document whatever the reason.</li>
</ul>''',
  title: 'Access control',
  aside: '''
<h3>Contact us</h3><p>Help Desk<br>Tel: +27 (0)21 555 0199</p>
<h3>Find us</h3><p>Room 9.01<br>Sample Services Building<br>Upper Campus</p>''',
);

String wifiPage(String device) => uctTemplate(
  '''
<p>To connect your $device, secure it first and then set up eduroam.</p>
<h4>Step 1: Secure your device</h4>
<ul><li>Install the latest updates.</li><li>Use a virus scanner.</li></ul>
<h4>Step 2: Set up your eduroam connection</h4>
<ol>
<li>Download the <a href="https://example.org/app">sample connection app</a>.</li>
<li>Open it and search for <strong>Sample University</strong>.</li>
<li>Log in with <strong>username@wf.example.ac.za</strong> and your network password.<ul><li>Use the name on your card.</li><li>Do not use your e-mail address.</li></ul></li>
<li>Tap <strong>Connect</strong>.</li>
</ol>
<h4>Get support</h4>
<table><thead><tr><th>Undergraduates</th><th>Everyone else</th></tr></thead>
<tbody><tr><td><ul><li>Ask in a student lab</li><li>Call 021 555 0150</li></ul></td>
<td><ul><li>Write to <a href="mailto:help@example.uct.ac.za">help@example.uct.ac.za</a></li></ul></td></tr></tbody></table>''',
  title: 'Connect your $device',
  aside: '''
<h3>Service Level Agreement</h3><ul><li><a href="/sla">Network agreement</a></li></ul>
<h3>See also</h3><ul><li><a href="/guests">Wireless access for guests</a></li></ul>''',
);

final passwordPage = uctTemplate(
  '''
<h4>About passwords</h4><p>Passwords keep your marks, mail and money safe from other people.</p>
<h4>Password standards</h4><ul><li>At least 21 characters long.</li><li>Not one you used before.</li></ul>
<h4>Manage your password</h4><p>Choose what applies to you:</p>
<table><tr><th>If...</th><th>Then...</th></tr>
<tr><td>You want to change your password.</td><td><a href="#change">Follow these steps</a></td></tr>
<tr><td>You have forgotten your password.</td><td><a href="#forgot">Follow these steps</a></td></tr></table>
<h5><a id="change"></a>1. Change your password</h5>
<ol><li>Open the <a href="https://password.example.ac.za">password page</a>.</li><li>Log on.</li><li>Choose a new password.</li></ol>
<h5 id="forgot">2. Reset a forgotten password</h5>
<ol><li>Click <strong>Forgot</strong>.</li><li>Type the code from your phone.</li></ol>''',
  title: 'Managing your password',
);

final printingPage = uctTemplate(
  '''
<p>Printers stand on every campus, and a job can be released from any of them.</p>
<h4>Printing instructions</h4><ul><li>Install the printer.</li><li>Choose a PIN.</li></ul>
<h4>Load credits</h4><ul><li><strong>Pay points:</strong> for cash and cards.</li><li><strong>Portal:</strong> for transfers. See <a href="https://pay.example.ac.za">the portal</a>.</li></ul>''',
  title: 'Student printing',
);

final pricesPage = uctTemplate(
  '''
<p>All prices are per page and include VAT. There is no monthly charge for using a device on any campus.</p>
<h2>Prices in effect from 1 January 2027</h2>
<table><tr><td>A4 s/s black and white</td><td>R0.91</td></tr><tr><td>A4 d/s black and white</td><td>R1.82 each</td></tr>
<tr><td>A4 s/s colour</td><td>R2.13</td></tr><tr><td>Scan</td><td>R0.17</td></tr></table>
<p>* <strong>s/s</strong>: single sided</p><p>* <strong>d/s</strong>: double sided</p>''',
  title: 'Pricing',
);

final printersPage = uctTemplate(
  '''
<p>There are printers in buildings on every campus.</p>
<h3>Printer locations</h3><h4>Upper Campus</h4>
<ul>${[for (var i = 1; i <= 14; i++) '<li>Sample Building $i - Floor $i Lab</li>'].join()}</ul>
<h4>Middle Campus</h4><ul><li>Example Hall - Print Room</li><li>Example Hall - Library</li></ul>''',
  title: 'Printer locations',
);

final frontOfficePage = uctTemplate(
  '''
<p>The walk-in centres help staff and students with accounts and devices.</p>
<h4>Locations</h4><ul><li><strong>Upper Campus:</strong> in the Sample Science building, opposite the food court.</li>
<li><strong>Lower Campus:</strong> Room 9.15, 99 Example Road.</li></ul>
<h4>Opening times</h4><p>Monday to Friday from 8:15 a.m. to 4:45 p.m.</p>''',
  title: 'The front office',
);

final serviceDeskPage = uctTemplate(
  '''
<p>The service desk answers questions about every service we run.</p>
<h5>Log a call</h5><ol><li>Open the <a href="https://desk.example.ac.za">portal</a>.</li><li>Choose a service.</li><li>Click <strong>Submit</strong>.</li></ol>
<h5>Call us</h5><p>Call 021 555 0150 if it is urgent.</p>''',
  title: 'The service desk',
);

final recordsAnswersPage = uctTemplate(
  '''
<div class="uct-accordion"><button class="uct-accordion__question">What does the office do?</button>
<div class="uct-accordion__content"><p>It keeps the records of every student.</p></div>
<button class="uct-accordion__question">What do I do if I need proof of registration?</button>
<div class="uct-accordion__content"><p>Follow these instructions:</p><ol>
<li>Log in to <a href="https://records.example.ac.za">the student system</a>.</li>
<li>Choose ‘proof of registration’ and the year.</li>
<li>Send it to your student mail.</li><li>Print it and have it stamped at the office.</li></ol></div>
<button class="uct-accordion__question">What do I do if I need proof of residence?</button>
<div class="uct-accordion__content"><p>Ask the housing office for a letter.</p></div></div>''',
  title: 'Student records questions',
);

final academicRecordsPage = uctTemplate(
  '''
<p>The office helps with academic records of current and former students.</p>
<h2>Academic transcripts</h2><ul><li>Requests must be in writing.</li><li>It takes at least 9 working days.</li></ul>
<h2>Duplicate certificates</h2><ul><li>The fee is R912.</li></ul>
<h2>Course outlines</h2><ul><li>An outline costs R163.</li></ul>''',
  title: 'Academic records',
  aside: '''
<h3>Contact us</h3><p><a href="mailto:transcripts@example.uct.ac.za">Transcript enquiries</a></p>
<h3>Downloads</h3><ul><li><a href="/sites/default/files/request-form.pdf">Transcript request form</a></li></ul>''',
);

final recordsOfficePage = uctTemplate(
  '''
<div class="alert"><p><strong>Please note:</strong> Write to one address only. If you are unsure use <a href="mailto:records@example.uct.ac.za">records@example.uct.ac.za</a></p></div>
<table><tr><th>Type of query</th><th>Email address</th><th>Notes</th></tr><tr><td>General</td><td>records@example.uct.ac.za</td><td>For letters</td></tr></table>
<p><strong>Physical Address:<br></strong>Student Records Office<br>Room 9.18, Example Building<br>Middle Campus</p>
<p><strong>Office Hours:<br></strong>Mondays and Tuesdays: 08:45 to 16:15<br>Thursdays: 09:45 to 16:15</p>
<p><strong>Postal Address:<br></strong>Student Records Office<br>Private Bag X99</p>''',
  title: 'Student records contacts',
);

final examRequestsPage = uctTemplate(
  '''
<h3>Extra time</h3><p>Read rule G99 in the <a href="/handbook.pdf">handbook</a> about extra time in exams.</p>
<h3>Deferred examinations</h3><p><a href="https://forms.example.ac.za/defer">Apply for a deferred examination</a></p>
<p>For more about deferred examinations read rules G98 and G97 in the <a href="/handbook.pdf">handbook</a>.</p>''',
  title: 'Examination requests',
);

final courseChangesPage = uctTemplate(
  '''
<p>To change your curriculum, complete the <a href="https://forms.example.ac.za/change.pdf">change of curriculum</a> form.</p>
<p>Take the completed form to your faculty office, together with your unofficial transcript.</p>''',
  title: 'Course changes',
);

final paymentMethodsPage = uctTemplate(
  '''
<h2>Bank details for fee accounts</h2><p>Use your <strong>student number</strong> as the reference. Payments may take up to 6 days to show on the account.</p>
<table><tr><td>Bank</td><td>Sample Bank</td></tr><tr><td>Account number</td><td>99 888 777 66</td></tr><tr><td>Branch code</td><td>123456</td></tr></table>
<h2>From abroad</h2><p>Pay through the <a href="https://pay.example.ac.za">sample portal</a> in your own currency.</p>''',
  title: 'Payment methods',
  aside: '''
<h3>Contact</h3><p><strong>Fees Office</strong><br>Tel: 021 555 0170<br><a href="mailto:fees@example.uct.ac.za">fees@example.uct.ac.za</a></p>
<h3>Forms</h3><ul><li><a href="/media/9101">Refund form</a></li></ul>
<h3>Other UCT bank accounts</h3><ul><li><a href="/other">Another school</a></li></ul>''',
);

final feesOfficePage = uctTemplate(
  '''
<h2>Fees office</h2><p>Level 9, Example Building, Middle Campus</p>
<p>Office hours:<br>Weekdays 09:15 to 15:15 (except Thursdays)</p>
<p>Tel: +27 (0)21 555 0170<br>Fax: +27 (0)21 555 0171<br>Email: <a href="mailto:fees@example.uct.ac.za">fees@example.uct.ac.za</a></p>''',
  title: 'Fees office contacts',
);

final paymentDeadlinesPage = uctTemplate(
  '''
<h3>Payment deadlines</h3><p>Read the first chapter of the fees handbook for the dates of this year.</p>
<h3>Deadlines for withdrawal</h3><ol><li>Look up the deadline.</li><li>Hand in the cancellation form.</li></ol>
<h3>Deadlines for dropping a course</h3><p>To be paid back, complete the refund form by the deadline in the handbook.</p>''',
  title: 'Payment deadlines',
);

final disabilityPage = uctTemplate(
  '''
<p>The service supports staff and students with disabilities on every campus.</p>
<h3>Location & contact details</h3><p>Email: <a href="mailto:access@example.uct.ac.za">access@example.uct.ac.za</a></p><p>Level 9, Example House<br>Upper Campus</p>
<h3>Registering</h3><p>Come to the office soon after you have registered at the university, and bring your documents.</p>''',
  title: 'Disability Service',
);

final foodPage = uctTemplate(
  '''
<p>The programme gives out a grocery pack each month to students who need one.</p>
<p>Students who are eligible are:</p><ul><li>registered</li><li>without enough funding</li></ul>
<p>To apply, write to <a href="mailto:food@example.uct.ac.za">the programme</a>.</p>''',
  title: 'Food Programme',
);

/// The page behind each address Ridge asks for.
final practicalPages = <OfficialPage, String>{
  OfficialPage.parking: parkingPage(),
  OfficialPage.transport: transportPage,
  OfficialPage.accessControl: cardPage,
  OfficialPage.wifiAndroid: wifiPage('Android phone'),
  OfficialPage.wifiApple: wifiPage('iPhone'),
  OfficialPage.wifiLaptop: wifiPage('laptop'),
  OfficialPage.password: passwordPage,
  OfficialPage.printing: printingPage,
  OfficialPage.printingPrices: pricesPage,
  OfficialPage.printers: printersPage,
  OfficialPage.itFrontOffice: frontOfficePage,
  OfficialPage.itServiceDesk: serviceDeskPage,
  OfficialPage.studentRecordsAnswers: recordsAnswersPage,
  OfficialPage.academicRecords: academicRecordsPage,
  OfficialPage.studentRecordsOffice: recordsOfficePage,
  OfficialPage.examRequests: examRequestsPage,
  OfficialPage.courseChanges: courseChangesPage,
  OfficialPage.paymentMethods: paymentMethodsPage,
  OfficialPage.paymentDeadlines: paymentDeadlinesPage,
  OfficialPage.feesOffice: feesOfficePage,
  OfficialPage.disabilityService: disabilityPage,
  OfficialPage.foodProgramme: foodPage,
};

/// Answers with [pages], and 503 for one that is missing. [asked] collects the
/// addresses.
LiveData practicalLive({
  Map<OfficialPage, String>? pages,
  List<Uri>? asked,
  FutureOr<http.Response> Function(http.Request request)? answer,
  DateTime Function()? now,
  LiveStorage? storage,
}) => LiveData(
  client: MockClient((request) async {
    asked?.add(request.url);
    if (answer != null) return answer(request);
    final page = (pages ?? practicalPages).entries
        .where((entry) => entry.key.uri.path == request.url.path)
        .firstOrNull;
    return page == null
        ? http.Response('', 503)
        : http.Response.bytes(
            utf8.encode(page.value),
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
  }),
  storage: storage ?? LiveStorage.memory(),
  // UCT's clocks are two hours ahead of UTC.
  now: now ?? () => practicalNow.subtract(const Duration(hours: 2)),
);
