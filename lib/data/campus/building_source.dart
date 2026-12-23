import '../freshness.dart';
import '../live/live_html.dart';
import '../live/live_source.dart';
import '../live/official_pages.dart';
import 'building.dart';

/// UCT's list of buildings, departments and offices, with the campus and the
/// square of the official map each one is in.
const buildingDirectory = LiveSource<List<Building>>(
  id: 'campus.buildings',
  page: OfficialPage.buildings,
  parse: parseBuildings,
  plausible: _plausible,
  freshFor: Duration(days: 7),
  goodFor: GoodFor.weeks,
);

/// A list that lost half its places in a week is a broken page.
bool _plausible(List<Building> next, List<Building>? before) =>
    before == null || next.length * 2 > before.length;

/// Reads every table with a building, a campus and a map square per row.
List<Building> parseBuildings(LiveReply reply) {
  final found = <String, Building>{};
  for (final table in uctPage(reply.html()).querySelectorAll('table')) {
    var name = -1, campus = -1, grid = -1;
    for (final row in table.querySelectorAll('tr')) {
      final cells = [for (final cell in row.children) plain(cell)];
      if (name < 0) {
        int column(String word) =>
            cells.indexWhere((cell) => cell.toLowerCase().contains(word));
        campus = column('campus');
        grid = column('ordinates');
        if (campus >= 0 && grid >= 0) name = column('building');
        continue;
      }
      if ([name, campus, grid].any((column) => column >= cells.length)) {
        continue;
      }

      final building = Building(
        name: cells[name],
        campus: cells[campus],
        grid: cells[grid],
      );
      if (building.name.isNotEmpty && building.campus.isNotEmpty) {
        found[building.id] = building;
      }
    }
  }
  if (found.length < 20) {
    throw const FormatException('No list of buildings on this page');
  }
  return List.unmodifiable(found.values);
}
