// Opt in: flutter test test/live_sources_live_test.dart \
//   --dart-define=VERIFY_LIVE_SOURCES=true
//
// Asks every official page Ridge opens or reads for its current state, once
// and one after the other, with the same anonymous request the app makes.
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/api/transport/public_http_client.dart';
import 'package:ridge/data/live/live.dart';

import 'support/live_sources.dart';

const _wanted = bool.fromEnvironment('VERIFY_LIVE_SOURCES');
const _pause = Duration(milliseconds: 700);

void main() {
  test(
    'every source can still be read',
    () async {
      final data = LiveData(storage: LiveStorage.memory());
      final broken = <String>[];
      try {
        for (final source in allLiveSources) {
          final feed = data.feed(source);
          final watch = Stopwatch()..start();
          await feed.open();
          final said = switch (feed.value) {
            LiveCopy() => 'ok',
            LiveMissing(:final problem) => problem.name.toUpperCase(),
            LiveWaiting() => 'NO ANSWER',
          };
          // ignore: avoid_print
          print('$said  ${watch.elapsedMilliseconds} ms  ${source.id}');
          if (said != 'ok') broken.add('$said  ${source.id}  ${source.uri}');
          await Future<void>.delayed(_pause);
        }
      } finally {
        data.dispose();
      }
      expect(broken, isEmpty, reason: '\n${broken.join('\n')}');
    },
    skip: !_wanted,
    timeout: const Timeout(Duration(minutes: 8)),
  );

  test(
    'every official page still opens',
    () async {
      final client = PublicHttpClient();
      // Those were asked a moment ago.
      final read = {for (final source in allLiveSources) '${source.uri}'};
      final broken = <String>[];
      try {
        for (final page in OfficialPage.values) {
          if (read.contains(page.address)) continue;
          String said;
          try {
            final reply = await client.fetch(
              page.uri,
              allows: (_) => true,
              timeout: const Duration(seconds: 20),
              maxBytes: 20000000,
              headers: const {
                'User-Agent': 'Mozilla/5.0 (compatible; CampusReader/1.0)',
              },
            );
            said = reply.status == 200
                ? 'ok'
                : 'STATUS ${reply.status} at ${reply.address}';
          } catch (error) {
            said = 'NO ANSWER ($error)';
          }
          // ignore: avoid_print
          print('$said  ${page.name}');
          if (said != 'ok') broken.add('$said  ${page.name}  ${page.address}');
          await Future<void>.delayed(_pause);
        }
      } finally {
        client.close();
      }
      expect(broken, isEmpty, reason: '\n${broken.join('\n')}');
    },
    skip: !_wanted,
    timeout: const Timeout(Duration(minutes: 8)),
  );
}
