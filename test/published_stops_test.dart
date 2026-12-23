import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/live/official_pages.dart';
import 'package:ridge/features/shuttles/journeys/published_stops.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shuttle_journeys_test.dart' show route;
import 'shuttle_widgets_test.dart' show ShuttleTestStore;

UctMap map(
  String name,
  Map<String, List<String>> categories, {
  bool live = false,
}) => UctMap.fromJson({
  'code': name,
  'desc': name,
  'locations': [
    for (final MapEntry(:key, :value) in categories.entries)
      {
        'code': key,
        'desc': key,
        'positions': value,
        if (live) 'realTimeData': 'Y',
      },
  ],
});

CampusPosition position(
  String id,
  String name, {
  bool placed = true,
  String note = '',
}) => CampusPosition.fromJson(id, {
  'desc': name,
  'note': note,
  if (placed) ...{'latitude': '-33.95', 'longitude': '18.46'},
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<UctContent> content(
    List<UctMap> maps,
    List<CampusPosition> positions,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = ShuttleTestStore(await SharedPreferences.getInstance());
    addTearDown(store.dispose);
    return store.content
      ..maps = maps
      ..positions = {for (final place in positions) place.id: place};
  }

  test(
    'takes the stops from a category that UCT names after the shuttle',
    () async {
      final stops = publishedStops(
        await content(
          [
            map('Sample campus', {
              'Buildings': ['hall'],
              'Shuttle stops': ['a', 'b', 'lost', 'gone'],
            }),
          ],
          [
            position('hall', 'Sample Hall'),
            position(
              'a',
              'Sample Corner',
              note: '<p>Next to the <b>sample</b> gate.</p>',
            ),
            position('b', 'Upper Campus South', note: '<p>&nbsp;</p>'),
            position('lost', 'Somewhere', placed: false),
          ],
        ),
        routes: [
          route('1', [
            ['UC SOUTH', 'CLAREMONT'],
            ['07:10', '07:30'],
          ]),
        ],
      );
      // The timetable shortens the second name; both must mean one stop.
      expect(stops.map((stop) => stop.id), ['SAMPLE CORNER', 'UC SOUTH']);
      expect(stops.first.point?.latitude, -33.95);
      expect(stops.first.locationNote, 'Next to the sample gate.');
      expect(stops.last.locationNote, isNull);
      expect(stops.first.sourceUrl, OfficialPage.uctMobile.address);
    },
  );

  test('has none when UCT publishes no such category', () async {
    final stops = publishedStops(
      await content(
        [
          map('Sample campus', {
            'Buildings': ['hall'],
          }),
        ],
        [position('hall', 'Sample Hall')],
      ),
    );
    expect(stops, isEmpty);
  });

  test('does not take buses on the move for stops', () async {
    final stops = publishedStops(
      await content(
        [
          map('Shuttle', {
            'Buses': ['bus'],
          }, live: true),
        ],
        [position('bus', 'Sample bus')],
      ),
    );
    expect(stops, isEmpty);
  });
}
