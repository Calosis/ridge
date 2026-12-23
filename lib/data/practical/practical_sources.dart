import '../freshness.dart';
import '../live/live.dart';
import 'guide_article.dart';
import 'parking.dart';

/// The official pages behind the practical guides. UCT edits them a few times
/// a year, so one request a day per page a student opens is plenty. How old a
/// copy may be before the page says so depends on what is on it: rules keep,
/// opening hours and deadlines do not.
const _fresh = Duration(days: 1);

const parkingSource = LiveSource<ParkingGuide>(
  id: 'practical.parking',
  page: OfficialPage.parking,
  parse: readParking,
  plausible: plausibleParking,
  freshFor: _fresh,
  // Rules, and the hours of the offices that sell the discs.
  goodFor: GoodFor.today,
);

const transportGuide = LiveSource<GuideArticle>(
  id: 'practical.transport',
  page: OfficialPage.transport,
  parse: readGuide,
  freshFor: _fresh,
  goodFor: GoodFor.weeks,
);

const studentCardGuide = LiveSource<GuideArticle>(
  id: 'practical.student_card',
  page: OfficialPage.accessControl,
  parse: readGuide,
  freshFor: _fresh,
  // With what a new card costs.
  goodFor: GoodFor.days,
);

const wifiAndroidGuide = LiveSource<GuideArticle>(
  id: 'practical.wifi_android',
  page: OfficialPage.wifiAndroid,
  parse: readGuide,
  freshFor: _fresh,
  goodFor: GoodFor.weeks,
);

const wifiAppleGuide = LiveSource<GuideArticle>(
  id: 'practical.wifi_apple',
  page: OfficialPage.wifiApple,
  parse: readGuide,
  freshFor: _fresh,
  goodFor: GoodFor.weeks,
);

const wifiLaptopGuide = LiveSource<GuideArticle>(
  id: 'practical.wifi_laptop',
  page: OfficialPage.wifiLaptop,
  parse: readGuide,
  freshFor: _fresh,
  goodFor: GoodFor.weeks,
);

const passwordGuide = LiveSource<GuideArticle>(
  id: 'practical.password',
  page: OfficialPage.password,
  parse: readGuide,
  freshFor: _fresh,
  goodFor: GoodFor.weeks,
);

const printingGuide = LiveSource<GuideArticle>(
  id: 'practical.printing',
  page: OfficialPage.printing,
  parse: readGuide,
  freshFor: _fresh,
  // With the hours in which somebody helps.
  goodFor: GoodFor.today,
);

const printingPrices = LiveSource<GuideArticle>(
  id: 'practical.printing_prices',
  page: OfficialPage.printingPrices,
  parse: readGuide,
  freshFor: _fresh,
  goodFor: GoodFor.days,
);

const printerLocations = LiveSource<GuideArticle>(
  id: 'practical.printers',
  page: OfficialPage.printers,
  parse: readGuide,
  freshFor: _fresh,
  goodFor: GoodFor.weeks,
);

const itFrontOffice = LiveSource<GuideArticle>(
  id: 'practical.it_front_office',
  page: OfficialPage.itFrontOffice,
  parse: readGuide,
  freshFor: _fresh,
  // With its opening hours.
  goodFor: GoodFor.today,
);

const itServiceDesk = LiveSource<GuideArticle>(
  id: 'practical.it_service_desk',
  page: OfficialPage.itServiceDesk,
  parse: readGuide,
  freshFor: _fresh,
  goodFor: GoodFor.weeks,
);

const recordsAnswers = LiveSource<GuideArticle>(
  id: 'practical.records_answers',
  page: OfficialPage.studentRecordsAnswers,
  parse: readGuide,
  freshFor: _fresh,
  goodFor: GoodFor.weeks,
);

const academicRecords = LiveSource<GuideArticle>(
  id: 'practical.academic_records',
  page: OfficialPage.academicRecords,
  parse: readGuide,
  freshFor: _fresh,
  // With what a course outline costs.
  goodFor: GoodFor.days,
);

const recordsOffice = LiveSource<GuideArticle>(
  id: 'practical.records_office',
  page: OfficialPage.studentRecordsOffice,
  parse: readContactPage,
  freshFor: _fresh,
  goodFor: GoodFor.today,
);

const examRequests = LiveSource<GuideArticle>(
  id: 'practical.exam_requests',
  page: OfficialPage.examRequests,
  parse: readGuide,
  freshFor: _fresh,
  goodFor: GoodFor.weeks,
);

const courseChanges = LiveSource<GuideArticle>(
  id: 'practical.course_changes',
  page: OfficialPage.courseChanges,
  parse: readGuide,
  freshFor: _fresh,
  goodFor: GoodFor.weeks,
);

const paymentMethodsGuide = LiveSource<GuideArticle>(
  id: 'practical.payment_methods',
  page: OfficialPage.paymentMethods,
  parse: readGuide,
  freshFor: _fresh,
  goodFor: GoodFor.weeks,
);

const paymentDeadlinesGuide = LiveSource<GuideArticle>(
  id: 'practical.payment_deadlines',
  page: OfficialPage.paymentDeadlines,
  parse: readGuide,
  freshFor: _fresh,
  goodFor: GoodFor.today,
);

const feesOffice = LiveSource<GuideArticle>(
  id: 'practical.fees_office',
  page: OfficialPage.feesOffice,
  parse: readContactPage,
  freshFor: _fresh,
  goodFor: GoodFor.today,
);

const disabilityGuide = LiveSource<GuideArticle>(
  id: 'practical.disability',
  page: OfficialPage.disabilityService,
  parse: readContactPage,
  freshFor: _fresh,
  goodFor: GoodFor.weeks,
);

const foodProgrammeGuide = LiveSource<GuideArticle>(
  id: 'practical.food_programme',
  page: OfficialPage.foodProgramme,
  parse: readGuide,
  freshFor: _fresh,
  goodFor: GoodFor.weeks,
);

/// All of them, for the check that every page still answers and still reads.
const practicalSources = <LiveSource<Object>>[
  parkingSource,
  transportGuide,
  studentCardGuide,
  wifiAndroidGuide,
  wifiAppleGuide,
  wifiLaptopGuide,
  passwordGuide,
  printingGuide,
  printingPrices,
  printerLocations,
  itFrontOffice,
  itServiceDesk,
  recordsAnswers,
  academicRecords,
  recordsOffice,
  examRequests,
  courseChanges,
  paymentMethodsGuide,
  paymentDeadlinesGuide,
  feesOffice,
  disabilityGuide,
  foodProgrammeGuide,
];
