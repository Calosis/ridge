import '../freshness.dart';
import '../live/live.dart';
import 'registration_page.dart';
import 'start_pages.dart';
import 'start_who.dart';

/// UCT changes these pages in the weeks before the year starts, and hardly at
/// other times. They are read only for a student who has opened their list.
const _fresh = Duration(hours: 12);

const registrationDates = LiveSource<RegistrationDates>(
  id: 'start.registration',
  page: OfficialPage.registration,
  parse: readRegistrationDates,
  freshFor: _fresh,
  goodFor: GoodFor.days,
);

const _commerce = LiveSource<RegistrationPage>(
  id: 'start.commerce',
  page: OfficialPage.registrationCommerce,
  parse: readRegistration,
  freshFor: _fresh,
  goodFor: GoodFor.days,
);

const _engineering = LiveSource<RegistrationPage>(
  id: 'start.engineering',
  page: OfficialPage.registrationEngineering,
  parse: readRegistration,
  freshFor: _fresh,
  goodFor: GoodFor.days,
);

const _health = LiveSource<RegistrationPage>(
  id: 'start.health',
  page: OfficialPage.registrationHealth,
  parse: readRegistration,
  freshFor: _fresh,
  goodFor: GoodFor.days,
);

const _humanities = LiveSource<RegistrationPage>(
  id: 'start.humanities',
  page: OfficialPage.registrationHumanities,
  parse: readRegistration,
  freshFor: _fresh,
  goodFor: GoodFor.days,
);

const _law = LiveSource<RegistrationPage>(
  id: 'start.law',
  page: OfficialPage.registrationLaw,
  parse: readRegistration,
  freshFor: _fresh,
  goodFor: GoodFor.days,
);

const _science = LiveSource<RegistrationPage>(
  id: 'start.science',
  page: OfficialPage.registrationScience,
  parse: readRegistration,
  freshFor: _fresh,
  goodFor: GoodFor.days,
);

/// When and how [faculty] registers its students.
LiveSource<RegistrationPage> registrationOf(StartFaculty faculty) =>
    switch (faculty) {
      StartFaculty.commerce => _commerce,
      StartFaculty.engineering => _engineering,
      StartFaculty.health => _health,
      StartFaculty.humanities => _humanities,
      StartFaculty.law => _law,
      StartFaculty.science => _science,
    };

const orientationProgrammes = LiveSource<List<OrientationProgramme>>(
  id: 'start.orientation',
  page: OfficialPage.orientationProgrammes,
  parse: readOrientation,
  freshFor: _fresh,
  goodFor: GoodFor.days,
);

const preRegistration = LiveSource<PreRegistration>(
  id: 'start.pre_registration',
  page: OfficialPage.preRegistration,
  parse: readPreRegistration,
  freshFor: _fresh,
  goodFor: GoodFor.days,
);

const itChecklist = LiveSource<ItChecklist>(
  id: 'start.it',
  page: OfficialPage.newStudentChecklist,
  parse: readItChecklist,
  freshFor: Duration(days: 1),
  goodFor: GoodFor.weeks,
);

/// Every page that only the start of the year reads.
const startSources = <LiveSource<Object>>[
  registrationDates,
  _commerce,
  _engineering,
  _health,
  _humanities,
  _law,
  _science,
  orientationProgrammes,
  preRegistration,
  itChecklist,
];
