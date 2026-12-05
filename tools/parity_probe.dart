// Developer read-only diagnostics for this Flutter app's OWN UCT session.
// Run: flutter run -t tools/parity_probe.dart
// Restore the normal app afterwards: flutter run -t lib/main.dart
// Prints availability/counts only; never credentials, records or response bodies.
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/services/uct_products.dart';
import 'package:ridge/data/content_json.dart';
import 'package:ridge/api/library/library_client.dart';
import 'package:ridge/api/polls/poll_client.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const MaterialApp(
      home: Scaffold(
        body: Center(child: Text('Read-only UCT API diagnostics')),
      ),
    ),
  );
  final portal = StudentPortal();
  LibraryClient? library;
  Future<void> check(String label, Future<String> Function() operation) async {
    try {
      debugPrint('PARITY $label: ${await operation()}');
    } catch (e) {
      debugPrint('PARITY $label: unavailable (${e.runtimeType})');
    }
  }

  try {
    final signedIn = await portal.restore();
    debugPrint('PARITY own session valid: $signedIn');
    if (!signedIn) return;
    final config = await portal.configuration();
    debugPrint(
      'PARITY published menu entries: ${records(config['menu']).length}',
    );
    await check(
      'guides',
      () async =>
          '${records((await portal.pocketGuide())['content']).length} groups',
    );
    await check(
      'map',
      () async =>
          '${object((await portal.mapData())['positions']).length} published places',
    );
    await check(
      'open polls',
      () async => '${(await PollClient(portal).load()).length}',
    );
    await check(
      'poll history',
      () async => '${(await PollClient(portal).load(history: true)).length}',
    );
    final product = object(publishedProducts(config)['2062']);
    if (product.isNotEmpty) {
      final current = LibraryClient(
        portal,
        baseUrl: product['baseUrl'] as String,
        vid: product['vid'] as String,
      );
      library = current;
      await check(
        'catalogue',
        () async =>
            '${(await current.search('Table Mountain')).records.length} results on first page',
      );
      for (final area in ['loans', 'requests', 'fines', 'blocks_messages']) {
        await check('library $area', () async {
          await current.account(area);
          return 'available';
        });
      }
    }
    await check('lab availability', () async {
      await portal.livePositions('PCAVAIL');
      return 'available';
    });
  } finally {
    library?.dispose();
    portal.dispose();
  }
}
