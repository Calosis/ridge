import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/start/start_plan.dart';
import 'package:ridge/data/start/start_who.dart';

import 'campus_info_fixtures.dart' show summerCalendar, termsPage;
import 'practical_fixtures.dart' show parkingPage, uctTemplate;

/// Small made-up copies of the pages behind the start of the year. They are
/// built as UCT builds them, and say less. Dates and rooms are like UCT's own
/// at the end of 2026, only to have realistic text. Nothing in Ridge may rely
/// on them.

/// The day on which these pages were read.
final startNow = DateTime.utc(2026, 12, 28, 10, 20);

String startTable(List<String> headings, List<List<String>> rows) =>
    '<table class="table"><thead><tr>'
    '${[for (final name in headings) '<th scope="col">$name</th>'].join()}'
    '</tr></thead><tbody>'
    '${[
      for (final row in rows) '<tr>${[for (final cell in row) cell.startsWith('<td') ? cell : '<td>$cell</td>'].join()}</tr>',
    ].join()}'
    '</tbody></table>';

String registrationPage([int year = 2027]) => uctTemplate('''
<h2>UCT Registration $year: dates, requirements, and student guide</h2>
<h4>First-year students</h4>
<ul><li><p><strong>First-Year Campus Reception</strong></p><p>30 January – 01 February $year <strong>(new undergraduates only)</strong></p></li>
<li><p><strong>Orientation</strong></p><p>25 January – 05 February $year</p></li></ul>
<h3>Key dates for registration</h3>
${startTable([
  'Activity', 'Dates', 'Notes', //
], [
  ['Online registration', '18 January – 05 February $year', 'Check your faculty website'],
  ['Assisted registration', '25 January – 05 February $year', 'Upper Campus'],
  ['Start of classes – semester 1', '08 February $year', '&nbsp;'],
])}''', title: 'Registration');

/// One table for each part of the students, and headings that begin with
/// "Date" for no reason.
String sciencePage([int year = 2027]) => uctTemplate('''
<h2>Undergraduate Registration</h2>
<p><a href="/files/registration-ug-2026.pdf">Science Undergraduate Registration Steps</a></p>
<h3>First-year students (new to UCT)</h3>
${startTable([
  'Date', 'Date <strong>Cohort/Programme code</strong>', 'Date <strong>Registration type &amp; venue</strong>', 'Date <strong>Important information</strong>', //
], [
  ['4&nbsp;February $year', 'All new BSc students', 'Online: PeopleSoft programme enrolment*', 'Students must attend orientation and advising <strong>before</strong> registering'],
])}
<h4>Note</h4><p>* There will be somebody to help you <strong>on this date</strong>.</p>
<h3>Returning students</h3>
${startTable([
  'Date', 'Cohort/Programme code', 'Registration type &amp; venue', 'Important information', //
], [
  ['From 20 January to 05 February $year', '<p>All BSc students</p><p>(SB101) academically eligible to continue</p>', 'Online: PeopleSoft Programme Enrolment', 'Refer to Note (1) below'],
  ['From 28 January to 05 February $year', 'BSc students who wait for the results of supplementary exams', 'Online: PeopleSoft Programme Enrolment', 'Refer to Note (2) below'],
])}
<h4>Notes</h4>
<ul><li><p>All students must be registered by the deadline of 05 February $year. Students who register late may face a late registration penalty of R9 900.</p></li></ul>
<h2>Postgraduate Registration</h2>
${startTable([
  'Date', 'Cohort', 'Registration type', 'Information', //
], [
  ['From around 13 January $year', 'New Honours', 'Online: PeopleSoft programme enrolment', 'Departments will provide individual start dates.'],
])}''', title: 'Faculty of Science registration');

/// Times in a column of their own, days without a first month, and rows that
/// are not about registering.
String commercePage([int year = 2027]) => uctTemplate(
  '''
<h2>Undergraduate</h2>
<h3>First-year students</h3>
${startTable([
    'Date', 'Time', 'Cohort', 'Type of registration (&amp; venue)', 'Important information', //
  ], [
    ['29 January $year', '14h00 – 17h00', 'Cape Town based students', 'Programme Enrolment – Sample Lab', 'Firm Offer Acceptance'],
    ['05 February $year', '14h00 – 17h00', 'Students from further away', 'Programme Enrolment – Sample Lab', 'Firm Offer Acceptance'],
  ])}
<h3>Returning students</h3>
${startTable([
    'Date', 'Time', 'Cohort', 'Type of registration (&amp; venue)', 'Important information', //
  ], [
    ['11-30 January $year', '08h30 - 17h00', 'All returning CONT students', 'ONLINE: Programme Enrolment', 'You will hear from your department.'],
    ['01-05 February $year', '08h30 - 17h00', 'All returning NON CONT students', 'IN PERSON: various venues', '&nbsp;'],
    ['08-12 February $year', '08h30 – 17h00', 'Term Starts, Change of Curriculum week', 'Service requests', '&nbsp;'],
    ['12 February $year', '08h30 – 17h00', 'Registration Ends', 'Last day', '&nbsp;'],
  ])}
<ul><li><a href="/files/degree-2026.pdf">Choose Your Degree (1st Year Students) Registration</a></li>
<li><a href="/files/ug-2026.pdf">Commerce Undergraduate Registration Steps</a></li>
<li><a href="/files/gsb-2026.pdf">Commerce GSB Registration Steps</a></li></ul>''',
  title: 'Faculty of Commerce registration',
);

/// Several days in one cell, and the same line for programme after programme.
String engineeringPage([int year = 2027]) => uctTemplate('''
<h2>Undergraduate</h2>
<ul><li>No late registration will be allowed.</li></ul>
<h3>First-year students</h3>
${startTable([
  'Date', 'Cohort/Programme code', 'Type of registration', 'Important information', //
], [
  for (final name in ['Chemical Engineering EB901', 'Civil Engineering EB902', 'Geomatics EB919']) ['27 January $year', name, 'Online Registration via PeopleSoft', 'New students'],
])}
<h3>Returning students &amp; ASPECT students</h3>
${startTable([
  'Date', 'Cohort/Programme code', 'Type of registration', 'Important information', //
], [
  ['<p>18 January $year</p><p>SEAT</p><p>27 January $year</p><p>PS</p>', 'Chemical Engineering EB901', '<p>Student Advising – SEAT</p><p>Online Registration via PeopleSoft</p>', 'Returning students'],
])}''', title: 'Faculty of Engineering registration');

/// The day is the one from which on they can register.
String healthPage([int year = 2027]) => uctTemplate('''
<h2>Undergraduate</h2>
<h3>First-year students</h3>
${startTable([
  'Date', 'Time', 'Programme code', 'Type of registration', 'Information', //
], [
  ['26 January $year', '09:00 – 15:00', 'MBChB: MB914', 'Online: PeopleSoft programme enrolment', 'Students must log into the PeopleSoft student portal from the dates noted above to receive the registration link. All students must be registered by the deadline of 12 February $year.'],
])}
<h3>Returning students</h3>
${startTable([
  'Date', 'Time', 'Programme code', 'Type of registration', 'Information', //
], [
  ['04 January $year', '09:00 – 15:00', 'MBChB: MB914', 'Online: Programme enrolment', 'All students must be registered by the deadline of 12 February $year.'],
])}''', title: 'Faculty of Health Sciences registration');

/// A column for the cohort in place of headings, days without a year but with
/// their weekday, and one of them from last year.
String humanitiesPage() => uctTemplate('''
<h2>General programmes (BA/BSocSc)</h2>
<table class="table"><thead><tr><th colspan="2">Student Cohort</th><th>Date</th><th>Advice Times</th><th>Advice Venue</th><th>PS Support Time</th></tr></thead><tbody>
<tr><td>Returning</td><td>All</td><td><p><strong>Wed 20 Jan&nbsp;– Fri 29 Jan</strong></p><p>(except 27 Jan)</p></td><td>08:30 – 16:00</td><td>Sample Hall</td><td>08:30 – 16:30</td></tr>
<tr><td>First-year</td><td>Attended Orientation Programme 1</td><td><strong>Wed 27 Jan</strong></td><td>08:30 – 16:00</td><td>Sample Hall</td><td>08:30 – 16:30</td></tr>
<tr><td>First-year</td><td>Attended Orientation Programme 2</td><td><p><strong>Wed 03 Feb</strong></p><p><strong>Thu 04 Feb – Fri 05 Feb</strong></p></td><td>10:00 - 16:00</td><td>Sample Foyer</td><td>08:30 – 16:30</td></tr>
<tr><td colspan="2">Overflow*</td><td><strong>Week of 8 Feb</strong></td><td colspan="3"><em>tbc - you will be emailed</em></td></tr>
</tbody></table>
<h2>Named programmes</h2>
<table class="table"><thead><tr><th colspan="2">Student Cohort</th><th>Date</th><th>Advice Times</th><th>Advice Venue</th><th>PS Support Time</th></tr></thead><tbody>
<tr><td>BA (SP)</td><td>All students</td><td><strong>Mon 02 Feb</strong></td><td>10:00 – 14:00</td><td>Sample Lab</td><td>10:00 – 14:00</td></tr>
<tr><td rowspan="2">BSocSc (PPE)</td><td>First-year</td><td><strong>Wed 03 Feb</strong></td><td>12:00 – 13:00</td><td>Sample Lab</td><td>12:00 – 13:00</td></tr>
<tr><td>Returners</td><td><strong>Tues 02 Feb</strong></td><td>09:00 – 13:00</td><td>Email</td><td>09:00 – 13:00</td></tr>
</tbody></table>''', title: 'Faculty of Humanities registration');

/// Orientation in the same table, and a row for others than its heading says.
String lawPage([int year = 2027]) => uctTemplate('''
<h2>Undergraduate</h2>
<h3>Returning students</h3>
${startTable([
  'Date', 'Information', //
], [
  ['18 January $year – 05 February $year', 'Returning students begin registering.'],
])}
<h3>First-year students (including transferring students)</h3>
${startTable([
  'Date', 'Cohort', 'Programme', 'Advisors Venue', 'Venue', 'Time', //
], [
  ['02 February $year – 05 February $year', 'All new undergraduate students', 'Orientation', 'Sample Building', 'LT9 Sample Building', '08:00-14:00'],
  ['03&nbsp;February $year', 'All new undergraduate students', 'Registration', 'Sample LT9', 'LT9 Sample Building', '14:00-16:00'],
  ['25 January $year - 05 February $year', 'All returning students who require academic advice', 'Registration', 'Sample Law Building', 'Sample Law Building', '09:00-14:00'],
])}
<h2>Postgraduate</h2>
${startTable([
  'Date', 'Cohort', //
], [
  ['From 04 January $year', 'PhD and Masters by Dissertation (new and returning)'],
  ['01-03 February $year', 'Postgraduate orientation (New students)'],
])}''', title: 'Faculty of Law registration');

/// One fold for each faculty. Science has nothing yet.
String orientationPage([int year = 2027]) {
  String fold(String faculty, String text) =>
      '''
<div class="uct-accordion__item"><button class="uct-accordion__question h4">$faculty</button>
<div class="uct-accordion__collapse collapse"><div class="uct-accordion__content"><div class="tex2jax_process">$text</div></div></div></div>''';
  String programme(String name, int id) =>
      '<p><a href="https://www.uct.ac.za/dsa/media/$id" target="_blank">$name, $year</a></p>';
  return uctTemplate(
    '<p>Every faculty welcomes its new students in its own way, on days of its own.</p>'
    '${fold('Faculty of Commerce', programme('Faculty of Commerce Orientation Programme', 9001))}'
    '${fold('Faculty of Humanities', programme('Faculty of Humanities Orientation Programme 1', 9002) + programme('Faculty of Humanities Orientation Programme 2', 9003))}'
    '${fold('Faculty of Law', programme('Faculty of Law Postgraduate Orientation Programme', 9004) + programme('Faculty of Law LLB Orientation Programme', 9005))}'
    '${fold('Faculty of Science', '<p>Coming soon.</p>')}',
    title: 'Orientation programmes',
  );
}

String preRegistrationPage([int year = 2027]) => uctTemplate(
  '''
<h3>Pre-registration</h3>
<p>International students show their study visa and that their fees are paid before they register at UCT, every year again.</p>
<p>Pre-registration for the $year academic year will open on 4 Jan $year. We need 3-to-5 working days.</p>
<ul><li>Certified copy of your passport</li><li>Certified copy of your study visa</li></ul>''',
  title: 'Pre-registration',
);

final itPage = uctTemplate('''
<h5>Before you arrive on campus:</h5>
<table border="1"><tbody>
<tr><td><i class="fa-solid fa-unlock-alt">&nbsp;</i></td><td><a href="/managing_password">Manage your account</a> by changing your <a href="https://password.uct.ac.za">temporary password</a>. It came in your acceptance letter with your student number.</td></tr>
<tr><td><i class="fa-solid fa-lock">&nbsp;</i></td><td>Once you have changed your password, <a href="https://icts.uct.ac.za/set-up-MFA">set up your MFA</a>.</td></tr>
<tr><td><i class="fa-solid fa-envelope">&nbsp;</i></td><td>Access <a href="/myUCT">your myUCT email</a>.</td></tr>
</tbody></table>
<h5>When you get to campus:</h5>
<table border="1"><tbody>
<tr><td><i class="fa-solid fa-wifi">&nbsp;</i></td><td>Connect to <a href="https://icts.uct.ac.za/wireless-at-UCT">eduroam</a> (the wireless network).</td></tr>
</tbody></table>''', title: 'Setting up your IT');

final startCardPage = uctTemplate(
  '''
<p class="note">You need to be registered before you can get your student card. These cards will be issued during Orientation once you are registered.</p>
<ul><li><strong>Worn cards:</strong> A card that is worn from normal use is replaced free of charge.</li>
<li><strong>Lost cards:</strong> You pay for a new one. The cost is R145.</li></ul>''',
  title: 'Access control',
);

String startFeesPage([int year = 2027]) => uctTemplate(
  '''
<p>Fees are paid in parts over the year. The document has the days, for students from here and from other countries.</p>
<p><a href="/students/media/9100">$year Fees and payment dates</a></p>
<p>Students who still owe fees from before may not register again.</p>''',
  title: 'Payment deadlines',
);

final startParkingPage = parkingPage();

/// The pages as they are at the end of 2026, all of them for 2027.
Map<OfficialPage, String> startPages() => {
  OfficialPage.registration: registrationPage(),
  OfficialPage.registrationCommerce: commercePage(),
  OfficialPage.registrationEngineering: engineeringPage(),
  OfficialPage.registrationHealth: healthPage(),
  OfficialPage.registrationHumanities: humanitiesPage(),
  OfficialPage.registrationLaw: lawPage(),
  OfficialPage.registrationScience: sciencePage(),
  OfficialPage.orientationProgrammes: orientationPage(),
  OfficialPage.preRegistration: preRegistrationPage(),
  OfficialPage.newStudentChecklist: itPage,
  OfficialPage.accessControl: startCardPage,
  OfficialPage.parking: startParkingPage,
  OfficialPage.paymentDeadlines: startFeesPage(),
  termsSource.page: termsPage(),
};

/// The same before UCT has changed any of them: all still say 2026.
Map<OfficialPage, String> oldStartPages() => {
  ...startPages(),
  OfficialPage.registration: registrationPage(2026),
  OfficialPage.registrationCommerce: commercePage(2026),
  OfficialPage.registrationEngineering: engineeringPage(2026),
  OfficialPage.registrationHealth: healthPage(2026),
  OfficialPage.registrationLaw: lawPage(2026),
  OfficialPage.registrationScience: sciencePage(2026),
  OfficialPage.orientationProgrammes: orientationPage(2026),
  OfficialPage.preRegistration: preRegistrationPage(2026),
  OfficialPage.paymentDeadlines: startFeesPage(2026),
};

/// Answers with [pages] and nothing else, as if read a little before [now] on
/// the campus clock. Without [pages] there is no connection.
LiveData startLive({
  Map<OfficialPage, String>? pages,
  bool offline = false,
  DateTime? now,
}) => LiveData(
  storage: LiveStorage.memory(),
  now: () => (now ?? startNow).subtract(const Duration(hours: 2, minutes: 5)),
  client: MockClient((request) async {
    if (offline) throw http.ClientException('No connection');
    if (request.url.path == academicDaysSource.uri.path) {
      return summerCalendar();
    }
    final page = (pages ?? startPages()).entries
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
);

/// Reads all that the list of [who] is made from, before a page is shown.
Future<void> readStart(LiveData live, StartWho who) => Future.wait([
  for (final feed in StartFacts.feedsFor(live, who)) feed.open(),
]);

/// Made-up students.
const scienceFirstYear = StartWho(isNew: true, faculty: StartFaculty.science);
const commerceReturning = StartWho(
  isNew: false,
  faculty: StartFaculty.commerce,
);
