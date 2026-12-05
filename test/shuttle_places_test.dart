import 'dart:async';
import 'dart:convert';

import 'package:ridge/api/shuttles/place_search.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/shuttles/shuttle_journeys.dart';
import 'package:ridge/data/shuttles/shuttle_places.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/campus_snapshots.dart';

Map<String, dynamic> feature({
  String name = 'Cavendish Square',
  double lat = -33.9805167,
  double lon = 18.4632302,
}) => {
  'geometry': {
    'type': 'Point',
    'coordinates': [lon, lat],
  },
  'properties': {
    'name': name,
    'osm_id': 27248967,
    'osm_type': 'W',
    'street': 'Dreyer Street',
    'district': 'Claremont',
    'city': 'Cape Town',
  },
};

void main() {
  useCampusSnapshots();
  TestWidgetsFlutterBinding.ensureInitialized();
  test('submitted place search is scoped to Cape Town, isolated from accounts and cached', () async {
    var requests = 0;
    final search = ShuttlePlaceSearch(
      client: MockClient((request) async {
        requests++;
        expect(request.url.scheme, 'https');
        expect(request.url.queryParameters['q'], 'Cavendish Square');
        expect(
          request.url.queryParameters['bbox'],
          '18.30,-34.15,18.70,-33.80',
        );
        expect(
          request.headers.keys.map((s) => s.toLowerCase()),
          isNot(contains('cookie')),
        );
        expect(
          request.headers.keys.map((s) => s.toLowerCase()),
          isNot(contains('authorization')),
        );
        return http.Response(
          jsonEncode({
            'features': [feature()],
          }),
          200,
        );
      }),
    );
    addTearDown(search.dispose);
    final result = await search.search('Cavendish Square');
    expect(result.single.name, 'Cavendish Square');
    expect(result.single.point!.longitude, 18.4632302);
    expect(
      (await search.search('cavendish square')).single.id,
      result.single.id,
    );
    expect(requests, 1);
  });

  test('concurrent repeated submissions share a request', () async {
    var requests = 0;
    final gate = Completer<http.Response>();
    final search = ShuttlePlaceSearch(
      client: MockClient((_) {
        requests++;
        return gate.future;
      }),
    );
    final first = search.search('Cavendish');
    final second = search.search('Cavendish');
    gate.complete(
      http.Response(
        jsonEncode({
          'features': [feature()],
        }),
        200,
      ),
    );
    final results = await Future.wait([first, second]);
    expect(requests, 1);
    expect(results.first.single.id, results.last.single.id);
    search.dispose();
  });

  test('out-of-area and malformed geocoding results are ignored', () async {
    final search = ShuttlePlaceSearch(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'features': [
              feature(lat: 51.5, lon: -.1),
              {'geometry': {}},
              feature(),
            ],
          }),
          200,
        ),
      ),
    );
    expect((await search.search('Square')).length, 1);
    search.dispose();
  });

  test('failed online service reports an explicit error', () async {
    final search = ShuttlePlaceSearch(
      client: MockClient((_) async => http.Response('Unavailable', 503)),
    );
    await expectLater(search.search('Cavendish'), throwsFormatException);
    search.dispose();
  });

  test('only nearby mapped stops qualify; explicit stops remain usable without pins', () {
    const stops = [
      JourneyStop(id: 'A', name: 'A', point: ShuttlePoint(-33.96, 18.46)),
      JourneyStop(id: 'B', name: 'B', point: ShuttlePoint(-33.98, 18.48)),
      JourneyStop(id: 'C', name: 'C'),
    ];
    const place = JourneyPlace(
      id: 'place',
      name: 'Place',
      detail: '',
      point: ShuttlePoint(-33.9601, 18.4601),
    );
    expect(nearbyJourneyStops(place, stops).keys, ['A']);
    expect(
      nearbyJourneyStops(
        const JourneyPlace(id: 'stop:C', name: 'C', detail: '', stopId: 'C'),
        stops,
      ),
      {'C': 0},
    );
    expect(
      nearbyJourneyStops(
        const JourneyPlace(
          id: 'far',
          name: 'Far',
          detail: '',
          point: ShuttlePoint(-34.1, 18.3),
        ),
        stops,
      ),
      isEmpty,
    );
  });

  test(
    'bundled stop positions distinguish actual map pins from nearby landmarks',
    () async {
      final stops = parseJourneyStops(
        await rootBundle.loadString('assets/data/shuttle_stops.json'),
      );
      expect(stops.firstWhere((s) => s.id == 'UC NORTH').landmark, isFalse);
      expect(stops.firstWhere((s) => s.id == 'KRAMER').landmark, isTrue);
      expect(
        stops.firstWhere((s) => s.id == 'KRAMER').locationNote,
        contains('Confirm'),
      );
    },
  );

  test('campus and stop lookup works without an online client', () async {
    SharedPreferences.setMockInitialValues({});
    final store = CampusStore(await SharedPreferences.getInstance());
    await store.load();
    final stops = journeyStops(store.routes);
    expect(
      localJourneyPlaces(
        stops: stops,
        content: store.content,
        query: 'Menzies',
      ).first.name,
      'Menzies Building',
    );
    expect(
      localJourneyPlaces(
        stops: stops,
        content: store.content,
        query: 'FHS',
      ).any((p) => p.stopId == 'FHS'),
      isTrue,
    );
    store.dispose();
  });
}
