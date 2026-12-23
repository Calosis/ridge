import '../freshness.dart';
import '../live/live.dart';
import 'club_lists.dart';
import 'club_models.dart';
import 'club_page.dart';

/// The official pages behind "Clubs and societies". None of them needs an
/// account. They change a few times a year, so a copy stays good for weeks,
/// except for what UCT Sport says about signing up at the moment.

const societiesSource = LiveSource<SocietyDirectory>(
  id: 'clubs.societies',
  page: OfficialPage.societyDirectory,
  parse: parseSocieties,
  plausible: _stillMostSocieties,
  freshFor: Duration(days: 1),
  goodFor: GoodFor.weeks,
);

const agenciesSource = LiveSource<List<Club>>(
  id: 'clubs.agencies',
  page: OfficialPage.developmentAgencies,
  parse: parseAgencies,
  freshFor: Duration(days: 1),
  goodFor: GoodFor.weeks,
);

const sportsSource = LiveSource<SportDirectory>(
  id: 'clubs.sports',
  page: OfficialPage.sportClubs,
  parse: parseSports,
  plausible: _stillMostSports,
  freshFor: Duration(days: 1),
  goodFor: GoodFor.weeks,
);

const sportTimesSource = LiveSource<List<ListedTimes>>(
  id: 'clubs.sport_times',
  page: OfficialPage.sportTimes,
  parse: parsePracticeTimes,
  freshFor: Duration(days: 1),
  goodFor: GoodFor.weeks,
);

const coordinatorsSource = LiveSource<List<SportCoordinator>>(
  id: 'clubs.sport_coordinators',
  page: OfficialPage.sportCoordinators,
  parse: parseCoordinators,
  freshFor: Duration(days: 1),
  goodFor: GoodFor.weeks,
);

const sportNoticesSource = LiveSource<List<SportNotice>>(
  id: 'clubs.sport_notices',
  page: OfficialPage.sportNews,
  parse: parseSportNotices,
  freshFor: Duration(hours: 12),
  // "Online subscriptions are now closed" opens again one day.
  goodFor: GoodFor.days,
);

const signUpSource = LiveSource<SignUpSteps>(
  id: 'clubs.sign_up',
  page: OfficialPage.joinClubs,
  parse: parseSignUp,
  freshFor: Duration(days: 1),
  goodFor: GoodFor.weeks,
);

/// For the check that goes over every source Ridge reads.
const clubSources = <LiveSource<Object>>[
  societiesSource,
  agenciesSource,
  sportsSource,
  sportTimesSource,
  coordinatorsSource,
  sportNoticesSource,
  signUpSource,
];

/// The page of one sport club. Only for a club with a [Club.page].
LiveSource<ClubPage> clubPageSource(Club club) => LiveSource(
  id: 'clubs.page.${addressKey(club.page!)}',
  page: OfficialPage.sportClubs,
  address: '${club.page}',
  opens: club.page,
  parse: parseClubPage,
  freshFor: const Duration(days: 1),
  goodFor: GoodFor.weeks,
  keep: 40,
);

/// One picture from a club's page. What is too big for a phone on data is
/// not loaded at all.
LiveSource<ClubPicture> clubPictureSource(Uri picture) => LiveSource(
  id: 'clubs.picture.${addressKey(picture)}',
  page: OfficialPage.sportClubs,
  address: '$picture',
  parse: parseClubPicture,
  freshFor: const Duration(days: 14),
  goodFor: GoodFor.weeks,
  maxBytes: 900 * 1000,
  keep: 24,
);

/// A reply that suddenly lacks most of the list is a fault, not news.
bool _stillMostSocieties(SocietyDirectory next, SocietyDirectory? before) =>
    before == null || next.societies.length * 2 > before.societies.length;

bool _stillMostSports(SportDirectory next, SportDirectory? before) =>
    before == null || next.clubs.length * 2 > before.clubs.length;

extension ClubFeeds on LiveData {
  LiveFeed<SocietyDirectory> get societies => feed(societiesSource);
  LiveFeed<List<Club>> get agencies => feed(agenciesSource);
  LiveFeed<SportDirectory> get sports => feed(sportsSource);
  LiveFeed<List<ListedTimes>> get sportTimes => feed(sportTimesSource);
  LiveFeed<List<SportCoordinator>> get sportCoordinators =>
      feed(coordinatorsSource);
  LiveFeed<List<SportNotice>> get sportNotices => feed(sportNoticesSource);
  LiveFeed<SignUpSteps> get signUp => feed(signUpSource);
}
