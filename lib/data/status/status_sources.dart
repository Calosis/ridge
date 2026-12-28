import '../freshness.dart';
import '../live/live.dart';
import 'status_alert.dart';
import 'status_reader.dart';

/// Where ICTS, UCT's IT department, writes when something is down. See
/// status_reader.dart for why it takes more than its page "Service status".

/// The articles about problems, and what became of them.
const statusNews = LiveSource<List<StatusAlert>>(
  id: 'status.news',
  page: OfficialPage.itNews,
  keepOnly: cutStatusNews,
  parse: parseStatusNews,
  goodFor: GoodFor.today,
);

const statusBoard = LiveSource<List<StatusAlert>>(
  id: 'status.board',
  page: OfficialPage.itStatus,
  parse: parseStatusBoard,
  goodFor: GoodFor.today,
);

/// The Sundays on which ICTS works on everything at once.
const maintenancePlan = LiveSource<MaintenancePlan>(
  id: 'status.maintenance',
  page: OfficialPage.itMaintenance,
  parse: parseMaintenancePlan,
  freshFor: Duration(days: 1),
  goodFor: GoodFor.days,
);

const statusSources = <LiveSource<Object>>[
  statusNews,
  statusBoard,
  maintenancePlan,
];

/// The page of one alert, for one that isn't over yet.
LiveSource<StatusDetail> statusDetail(Uri page) => LiveSource(
  id: 'status.alert.${addressKey(page)}',
  page: OfficialPage.itNews,
  address: '$page',
  opens: page,
  parse: parseStatusDetail,
  goodFor: GoodFor.today,
  keep: 6,
);
