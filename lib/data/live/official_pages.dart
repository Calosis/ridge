/// Every official page Ridge opens for a student or reads for them.
///
/// Links are what goes stale first, so they all live here and one check goes
/// over them: `test/live_sources_live_test.dart`. Add a page under the body
/// that publishes it, with the name a student knows that body by.
///
/// Not here, on purpose: sign-in hosts, redirect rules and service addresses
/// that Ridge talks to with a session. Those are security rules and stay with
/// the client they protect. Nothing in here may loosen them.
enum OfficialPage {
  // University of Cape Town
  campusMaps('https://uct.ac.za/contacts-maps/campus-maps', _uct),
  buildings(
    'https://uct.ac.za/contacts-maps/buildings-departments-and-offices',
    _uct,
  ),
  shuttleRoutes(
    'https://uct.ac.za/students/services-transport-parking-uct-shuttle/route-maps-timetables',
    'UCT Shuttle',
  ),
  paymentDeadlines(
    'https://uct.ac.za/students/fees-funding-fees/payment-and-rebate-deadlines',
    'UCT Fees Office',
  ),
  paymentMethods(
    'https://uct.ac.za/students/fees-funding-fees/payment-methods',
    'UCT Fees Office',
  ),
  undergraduateFunding(
    'https://uct.ac.za/students/fees-funding/undergraduate-funding',
    'UCT Student Financial Aid',
  ),
  societyDirectory(
    'https://uct.ac.za/dsa/student-development/student-societies-organisations',
    'UCT Student Affairs',
  ),
  developmentAgencies(
    'https://uct.ac.za/dsa/development-agencies',
    'UCT Student Affairs',
  ),
  sportCoordinators(
    'https://uct.ac.za/dsa/uct-sport-coordinators',
    'UCT Student Affairs',
  ),
  sportNews('https://sport.uct.ac.za/', 'UCT Sport'),
  sportClubs('https://sport.uct.ac.za/about-us', 'UCT Sport'),
  sportTimes(
    'https://sport.uct.ac.za/sports-clubs-practising-times',
    'UCT Sport',
  ),
  joinClubs('https://sport.uct.ac.za/signing-peoplesoft', 'UCT Sport'),
  bookMyResource('https://bookmyresource.uct.ac.za', 'UCT Resource Booker'),
  writingCentre('https://ched.uct.ac.za/writing-centre', 'UCT Writing Centre'),
  careers('https://mycareer.uct.ac.za/students', 'UCT Careers Service'),
  careerAdvice(
    'https://careers.uct.ac.za/students-career-advice/planning-your-career',
    'UCT Careers Service',
  ),
  news('https://www.news.uct.ac.za/', 'UCT News'),
  radio('https://www.uct.ac.za/radio', 'UCT Radio'),
  inclusivity(
    'https://www.uct.ac.za/oic',
    'UCT Office for Inclusivity and Change',
  ),
  uctMobile('https://uct.ombiel.co.uk/campusm/home', 'UCT Mobile'),

  // Safety and wellbeing
  wellness(
    'https://www.uct.ac.za/dsa/health-and-wellbeing',
    'UCT Student Wellness Service',
  ),

  // Hours, events and dates
  libraryHours('https://lib.uct.ac.za/about-us/library-hours', 'UCT Libraries'),
  libraryEvents(
    'https://uct.ac.za.libcal.com/calendar/libraryevents',
    'UCT Libraries',
  ),
  events('https://uct.ac.za/calendar-events/all-events', 'UCT events calendar'),
  terms('https://uct.ac.za/calendar/terms', 'UCT Registrar'),
  academicCalendar('https://uct.ac.za/academic-calendar', 'UCT Registrar'),
  healthSciencesCalendar(
    'https://health.uct.ac.za/calendar/academic-calendar',
    'UCT Health Sciences',
  ),
  examSite('https://examtimetable.uct.ac.za/', 'UCT Exams Office'),
  examPolicy(
    'https://examtimetable.uct.ac.za/Exams%20Policy%20Manual.htm',
    'UCT Exams Office',
  ),
  handbooks(
    'https://uct.ac.za/students/study-uct-handbooks/handbooks',
    'UCT handbooks',
  ),
  computerLabs(
    'https://icts.uct.ac.za/services-student-computing/icts-managed-student-computing-labs',
    'UCT ICTS',
  ),
  wellnessServicePoints(
    'https://uct.ac.za/dsa/health-and-wellbeing/service-points',
    'UCT Student Wellness Service',
  ),
  gym(
    'https://uct.ac.za/students/student-life-sports-fitness/uct-gym',
    'UCT Sport and Recreation',
  ),

  // Practical guides
  parking(
    'https://uct.ac.za/students/services-transport-parking/campus-parking',
    'UCT Traffic Administration',
  ),
  transport(
    'https://uct.ac.za/students/services-transport-parking/introduction-transport-and-parking',
    _uct,
  ),
  accessControl(
    'https://uct.ac.za/students/services-access-control/access-control-overview',
    'UCT Access Control',
  ),
  wifiAndroid(
    'https://icts.uct.ac.za/services-internet-and-networking-wireless/connect-your-android-device-uct-wireless-service',
    'UCT ICTS',
  ),
  wifiApple(
    'https://icts.uct.ac.za/services-internet-and-networking-wireless/connect-your-ios-device-uct-wireless-service',
    'UCT ICTS',
  ),
  wifiLaptop(
    'https://icts.uct.ac.za/services-internet-and-networking-wireless/automatically-set-your-wireless-connection-using-eduroam-cat',
    'UCT ICTS',
  ),
  password(
    'https://icts.uct.ac.za/services-your-account-passwords/managing-your-password',
    'UCT ICTS',
  ),
  printing(
    'https://icts.uct.ac.za/mps/services/student-printing',
    'UCT Managed Print Services',
  ),
  printingPrices(
    'https://icts.uct.ac.za/mps/about/pricing',
    'UCT Managed Print Services',
  ),
  printers(
    'https://icts.uct.ac.za/mps/about/printer-locations',
    'UCT Managed Print Services',
  ),
  itFrontOffice('https://icts.uct.ac.za/support/icts-front-office', 'UCT ICTS'),
  itServiceDesk('https://icts.uct.ac.za/support/it-service-desk', 'UCT ICTS'),
  itStatus('https://icts.uct.ac.za/service-status', 'UCT ICTS'),
  itNews('https://icts.uct.ac.za/news-archive', 'UCT ICTS'),
  itMaintenance(
    'https://icts.uct.ac.za/about-icts/scheduled-icts-maintenance-slots',
    'UCT ICTS',
  ),
  studentRecordsAnswers(
    'https://uct.ac.za/students/current-students-student-records/student-records-office-faq',
    'UCT Student Records Office',
  ),
  academicRecords(
    'https://uct.ac.za/students/current-students-student-records/academic-records',
    'UCT Student Records Office',
  ),
  studentRecordsOffice(
    'https://uct.ac.za/students/current-students-student-records/student-records-contacts',
    'UCT Student Records Office',
  ),
  examRequests(
    'https://uct.ac.za/students/current-students-student-records/specialised-examination-requests',
    'UCT Student Records Office',
  ),
  courseChanges(
    'https://uct.ac.za/students/current-students/curriculum-and-course-changes',
    _uct,
  ),
  feesOffice(
    'https://uct.ac.za/students/fees-funding-fees/fees-office-contacts',
    'UCT Fees Office',
  ),
  disabilityService(
    'https://uct.ac.za/students/support/disability-service',
    'UCT Disability Service',
  ),
  foodProgramme(
    'https://uct.ac.za/students/support/food-programme',
    'UCT Student Affairs',
  ),

  // The start of the year
  registration('https://uct.ac.za/students/registration', _uct),
  registrationCommerce(
    'https://uct.ac.za/students/faculty-commerce-registration',
    'Faculty of Commerce',
  ),
  registrationEngineering(
    'https://uct.ac.za/students/faculty-engineering-built-environment-registration',
    'Faculty of EBE',
  ),
  registrationHealth(
    'https://uct.ac.za/students/faculty-health-sciences-registration',
    'Faculty of Health Sciences',
  ),
  registrationHumanities(
    'https://uct.ac.za/students/faculty-humanities-registration',
    'Faculty of Humanities',
  ),
  registrationLaw(
    'https://uct.ac.za/students/faculty-law-registration',
    'Faculty of Law',
  ),
  registrationScience(
    'https://uct.ac.za/students/faculty-science-registration',
    'Faculty of Science',
  ),
  studentsOnline('https://studentsonline.uct.ac.za/', _uct),
  orientation('https://uct.ac.za/students/orientation', _uct),
  orientationProgrammes(
    'https://uct.ac.za/dsa/student-orientation/orientation-programmes',
    'UCT Student Affairs',
  ),
  preRegistration(
    'https://uct.ac.za/international/pre-registration',
    'UCT International Office',
  ),
  newStudentChecklist(
    'https://icts.uct.ac.za/services-student-computing/setting-your-it-uct-students',
    'UCT ICTS',
  ),

  // Government
  publicHolidays(
    'https://www.gov.za/about-sa/public-holidays',
    'South African Government',
  ),

  // Ridge itself
  ridgeMap(
    'https://github.com/Calosis/ridge/blob/master/config/map.json',
    'Ridge',
  );

  const OfficialPage(this.address, this.publisher);

  final String address;

  /// Who says so, as in "UCT Libraries, checked 2 h ago".
  final String publisher;

  Uri get uri => Uri.parse(address);
}

const _uct = 'University of Cape Town';
