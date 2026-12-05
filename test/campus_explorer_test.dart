import 'dart:convert';

import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/features/campus/campus_explorer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/campus_snapshots.dart';

void main() {
  useCampusSnapshots();
  TestWidgetsFlutterBinding.ensureInitialized();
  late CampusStore store;
  late CampusExplorer directory;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = CampusStore(
      await SharedPreferences.getInstance(),
      portal: StudentPortal(
        client: MockClient((_) async => http.Response('', 503)),
        cookieReader: () async => '',
      ),
    );
    final geo = object(
      jsonDecode(await rootBundle.loadString('assets/data/campus_maps.json')),
    );
    store.content.maps = records(geo['maps']).map(UctMap.fromJson).toList();
    store.content.positions = {
      for (final entry in object(geo['positions']).entries)
        entry.key: CampusPosition.fromJson(entry.key, object(entry.value)),
    };
    directory = CampusExplorer(store.content);
  });
  tearDown(() => store.dispose());

  test(
    'search combines name, published note, campus and category in any order',
    () {
      final result = directory.search(query: 'UPPER arts humanities');
      expect(result.map((p) => p.name), contains('Example Arts Building'));
      expect(
        directory.search(query: 'building arts').first.name,
        'Example Arts Building',
      );
      expect(directory.search(query: 'no such place anywhere'), isEmpty);
      expect(directory.search(query: 'computer labs').length, 2);
    },
  );

  test('campus, category and cluster filters never leak other places', () {
    final map = store.content.maps.first;
    final category = map.categories.first;
    final filtered = directory.search(campus: map.id, category: category.id);
    expect(filtered.map((p) => p.id).toSet(), category.positionIds);
    final acrossCampuses = directory.search(category: category.id);
    expect(acrossCampuses.length, greaterThan(filtered.length));
    expect(
      acrossCampuses.map((p) => p.id).toSet(),
      store.content.maps
          .expand((m) => m.categories)
          .where((c) => c.id == category.id)
          .expand((c) => c.positionIds)
          .toSet(),
    );
    expect(directory.search(campus: map.id, category: 'missing'), isEmpty);
    final place = store.content.positions.values.first;
    expect(directory.search(only: {place.id}).single, place);
    expect(directory.search(campus: map.id).length, map.positionIds.length);
  });

  test('HTML markup is excluded from search and exact names rank first', () {
    store.content.positions['fixture'] = CampusPosition.fromJson('fixture', {
      'desc': 'Menzies',
      'note': '<a href="https://hidden-secret.invalid">An office</a>',
    });
    expect(directory.search(query: 'Menzies').first.id, 'fixture');
    expect(directory.search(query: 'hidden secret'), isEmpty);
    expect(
      directory.search(query: 'an office').map((p) => p.id),
      contains('fixture'),
    );
  });
}
