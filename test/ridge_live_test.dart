import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/data/freshness.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/ui/ridge_live.dart';

import 'gallery/gallery.dart';

const _source = LiveSource<String>(
  id: 'test.hours',
  page: OfficialPage.libraryHours,
  address: 'https://example.org/hours',
  hosts: {'example.org'},
  parse: _parse,
  goodFor: GoodFor.today,
);

String _parse(LiveReply reply) => reply.text.startsWith('ok')
    ? reply.text
    : throw const FormatException('not hours');

void main() {
  setUpAll(loadGalleryFonts);

  late http.Response Function() answer;
  late LiveData data;
  late DateTime now;
  var asked = 0;

  setUp(() {
    asked = 0;
    now = DateTime.now().toUtc();
    answer = () => http.Response('ok 1', 200);
    data = LiveData(
      client: MockClient((_) async {
        asked++;
        return answer();
      }),
      storage: LiveStorage.memory(),
      now: () => now,
    );
  });
  tearDown(() => data.dispose());

  Widget page() {
    final feed = data.feed(_source);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            LiveBuilder(
              feed: feed,
              builder: (context, state) => Text(switch (state) {
                LiveWaiting() => 'waiting',
                LiveCopy(:final value) => value,
                LiveMissing() => 'nothing',
              }),
            ),
            LiveMissingNote(feed, what: 'Library hours'),
            LiveSourceLine(feed),
          ],
        ),
      ),
    );
  }

  for (final (name, size, scale) in const [
    ('phone', phone, 1.0),
    ('small', smallPhone, 1.0),
    ('large-text', smallPhone, 2.0),
  ]) {
    galleryTest('states on $name', (tester, brightness, look) async {
      Future<void> show(String state) async {
        await pumpGallery(
          tester,
          page(),
          brightness: brightness,
          size: size,
          textScale: scale,
        );
        await shoot(tester, 'live-$state-$name-$look');
      }

      answer = () => throw http.ClientException('no network');
      await show('offline');
      expect(find.text('Couldn’t load library hours'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      answer = () => http.Response('ok 1', 200);
      await tester.ensureVisible(find.text('Try again'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('ok 1'), findsOneWidget);
      expect(find.textContaining(', updated '), findsOneWidget);
      expect(find.text('Couldn’t load library hours'), findsNothing);
      await shoot(tester, 'live-copy-$name-$look');

      // Nothing newer can be read: the copy stays, and so does the calm line.
      answer = () => http.Response('<p>New website</p>', 200);
      await data.feed(_source).refresh();
      await show('changed');
      expect(find.text('ok 1'), findsOneWidget);
      expect(find.textContaining(', updated '), findsOneWidget);
      expect(find.textContaining('may have changed'), findsNothing);
    });
  }

  testWidgets('asks once for all who show it, and again on return', (
    tester,
  ) async {
    await pumpGallery(tester, page());
    expect(asked, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(asked, 1, reason: 'the copy is still current');

    now = now.add(const Duration(hours: 9));
    answer = () => http.Response('ok 2', 200);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(asked, 2);
    expect(find.text('ok 2'), findsOneWidget);
  });

  testWidgets('the line is one button that says where it leads', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpGallery(tester, page());
    expect(
      find.bySemanticsLabel(
        RegExp(r', updated \d\d:\d\d\. Open the official page'),
      ),
      findsOneWidget,
    );
    expect(
      tester.getSize(find.byType(LiveSourceLine)).height,
      greaterThanOrEqualTo(44),
    );
    handle.dispose();
  });

  testWidgets('a copy says that it may have changed only once it is old', (
    tester,
  ) async {
    now = now.subtract(const Duration(days: 3));
    await data.feed(_source).open();
    now = now.add(const Duration(days: 3));
    answer = () => throw http.ClientException('no network');
    await pumpGallery(tester, page());

    expect(find.text('ok 1'), findsOneWidget);
    expect(
      find.textContaining('last updated 3 days ago. It may have changed since'),
      findsOneWidget,
    );
  });

  testWidgets('what failed is tried again by itself while it is on screen', (
    tester,
  ) async {
    answer = () => throw http.ClientException('no network');
    await pumpGallery(tester, page());
    expect(find.text('nothing'), findsOneWidget);
    final before = asked;

    // Not while the student is somewhere else.
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    now = now.add(const Duration(seconds: 5));
    await tester.pump(const Duration(minutes: 5));
    expect(asked, before);

    for (final state in const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    answer = () => http.Response('ok 1', 200);
    now = now.add(const Duration(seconds: 15));
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(find.text('ok 1'), findsOneWidget);
  });
}
