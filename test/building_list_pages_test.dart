import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/features/profile/saved_page.dart';
import 'package:ridge/features/search/search_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// UCT's page of buildings, with enough of them to be believed.
final _page = [
  '<html><body><article class="node--view-mode-full"><table>',
  '<tr><th>Building</th><th>Campus</th><th>Co-ordinates</th></tr>',
  '<tr><td>Test Tower</td><td>Upper Campus</td><td>D4</td></tr>',
  for (var i = 0; i < 24; i++)
    '<tr><td>Sample Hall $i</td><td>Middle Campus</td><td>E$i</td></tr>',
  '</table></article></body></html>',
].join();

void main() {
  late Completer<http.Response> answer;
  late CampusStore store;

  Future<void> start({List<String> saved = const []}) async {
    SharedPreferences.setMockInitialValues({'favorites': saved});
    answer = Completer();
    final offline = MockClient((_) async => http.Response('', 503));
    store = CampusStore(
      await SharedPreferences.getInstance(),
      client: offline,
      portal: StudentPortal(client: offline, cookieReader: () async => ''),
      live: LiveData(
        client: MockClient(
          (request) => request.url.path == '/robots.txt'
              ? Future.value(http.Response('', 404))
              : answer.future,
        ),
        storage: LiveStorage.memory(),
      ),
    );
    addTearDown(store.dispose);
  }

  Future<void> show(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      MaterialApp(theme: ridgeTheme(Brightness.light), home: page),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> reply(WidgetTester tester, http.Response response) async {
    // The page is parsed in another isolate, which needs real time.
    await tester.runAsync(() async {
      answer.complete(response);
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  http.Response page() =>
      http.Response(_page, 200, headers: {'content-type': 'text/html'});

  testWidgets('A saved building is not called gone while its list loads', (
    tester,
  ) async {
    await start(
      saved: ['building:Test Tower:Upper Campus', 'building:Old Hut:Hiddingh'],
    );
    await show(tester, SavedPage(store: store));
    expect(find.text('Nothing saved yet'), findsNothing);
    expect(find.textContaining('doesn’t list'), findsNothing);
    expect(find.text('2 more saved items are still loading.'), findsOneWidget);
    expect(SavedPage.summary(store), '2 saved things');

    await reply(tester, http.Response('', 503));
    expect(find.textContaining('UCT’s lists didn’t load'), findsOneWidget);
    expect(find.textContaining('doesn’t list'), findsNothing);

    answer = Completer();
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await reply(tester, page());
    expect(find.text('Test Tower'), findsOneWidget);
    // Now UCT has said that this one is not on its list.
    expect(
      find.textContaining('UCT doesn’t list one of your saved items'),
      findsOneWidget,
    );
    expect(find.textContaining('did not load'), findsNothing);
  });

  testWidgets('What needs an account is said to come back with one', (
    tester,
  ) async {
    await start(
      saved: ['building:Test Tower:Upper Campus', 'position:p1', 'service:1'],
    );
    await show(tester, SavedPage(store: store));
    await reply(tester, page());
    expect(find.text('Test Tower'), findsOneWidget);
    expect(
      find.text('2 saved items come back when you sign in'),
      findsOneWidget,
    );
    expect(find.textContaining('did not load'), findsNothing);
    expect(find.textContaining('doesn’t list'), findsNothing);
  });

  testWidgets('Search does not deny a building that it cannot know', (
    tester,
  ) async {
    await start();
    final briefing = CampusBriefing(store.studentPortal);
    addTearDown(briefing.dispose);
    await show(tester, SearchPage(store: store, briefing: briefing));
    await tester.enterText(find.byType(TextField), 'test tower');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('No match on campus'), findsNothing);
    expect(find.text('Nothing yet'), findsOneWidget);

    await reply(tester, http.Response('', 503));
    expect(find.text('No match on campus'), findsNothing);
    expect(find.text('Couldn’t load UCT’s buildings'), findsOneWidget);

    answer = Completer();
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await reply(tester, page());
    expect(find.text('Test Tower', findRichText: true), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'quidditch');
    await tester.pump(const Duration(seconds: 1));
    // The map and the stops need an account, so this is not all of campus.
    expect(find.text('No match on campus'), findsNothing);
    expect(
      find.textContaining('Sign in to search places and Jammie stops too'),
      findsOneWidget,
    );

    store.content.positions = {
      'p1': CampusPosition.fromJson('p1', {
        'desc': 'Sarah Baartman Hall',
        'latitude': '-33.957',
        'longitude': '18.461',
      }),
    };
    await tester.enterText(find.byType(TextField), 'quidditch pitch');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('No match on campus'), findsOneWidget);
  });
}
