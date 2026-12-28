import 'package:ridge/api/library/library_client.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/services/uct_products.dart';
import 'package:ridge/features/services/faq_page.dart';
import 'package:ridge/features/services/library_page.dart';
import 'package:ridge/features/services/news_page.dart';
import 'package:ridge/features/services/service_directory_page.dart';
import 'package:ridge/features/services/service_look.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_refresh.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'support/spoken.dart';
import 'support/campus_snapshots.dart';

void main() {
  useCampusSnapshots();
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<CampusStore> store() async {
    SharedPreferences.setMockInitialValues({});
    final value = CampusStore(
      await SharedPreferences.getInstance(),
      portal: StudentPortal(
        client: MockClient((_) async => http.Response('', 503)),
        cookieReader: () async => '',
      ),
    );
    await value.load();
    return value;
  }

  test('A service has a name that people would write', () {
    for (final (title, name) in [
      ('UCT Student_Handbook', 'Student Handbook'),
      ('campus_safety', 'Campus safety'),
      ('UCT news', 'News'),
      ('UCT', 'UCT'),
    ]) {
      final feature = UctFeature.fromJson({'code': '1', 'desc': title});
      expect(serviceName(feature), name);
    }
  });

  testWidgets(
    'Financial aid uses native search, answer expansion and persistent bookmarks',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final data = (await tester.runAsync(store))!;
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: FinancialAidPage(store: data),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(WebViewWidget), findsNothing);
      expect(
        find.text('1. Where can I find application details?'),
        findsOneWidget,
      );
      await tester.tap(find.text('1. Where can I find application details?'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Apply online', findRichText: true),
        findsWidgets,
      );
      await tester.tap(find.byTooltip('Save').first);
      await tester.pumpAndSettle();
      final entry = FaqEntry.parse(
        object(object(data.content.config['productContent'])['28023']),
      ).first;
      expect(data.isFavorite('faq:28023:${entry.id}'), isTrue);
      await tester.enterText(
        find.byType(TextField).first,
        'no matching question anywhere',
      );
      await tester.pumpAndSettle();
      expect(find.text('No matching answers'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      data.dispose();
    },
  );
  testWidgets(
    'Native library details preserve catalogue metadata and reading links at large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final data = (await tester.runAsync(store))!;
      final record = LibraryRecord.fromJson({
        'pnx': {
          'control': {
            'recordid': ['book-1'],
          },
          'display': {
            'title': ['Table Mountain: a natural history'],
            'creator': ['Example Author'],
            'publisher': ['UCT Press'],
            'creationdate': ['2026'],
            'type': ['book'],
          },
        },
        'delivery': {
          'bestlocation': {
            'mainLocation': 'UCT Library',
            'callNumber': 'BA 916.821',
            'availabilityStatus': 'available',
          },
          'link': [
            {
              'linkType': 'linktorsrc',
              'displayLabel': 'Read online',
              'linkURL': 'https://uct.ac.za/library/example',
            },
          ],
        },
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.dark),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: LibraryRecordPage(
              record: record,
              store: data,
              onSave: () {},
              saved: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('A natural history'), findsOneWidget);
      expect(find.text('Example Author'), findsWidgets);
      expect(find.text('UCT Press, 2026'), findsOneWidget);
      expect(find.byType(WebViewWidget), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Read online'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('BA 916.821'), findsWidgets);
      expect(find.text('Read online'), findsOneWidget);
      expectApart(tester, buttons: ['Shelf mark\nBA 916.821\nCopy']);
      await tester.scrollUntilVisible(
        find.text('Details'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(record.title),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(record.title), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      data.dispose();
    },
  );

  group('what UCT gives to accounts only', () {
    /// A phone without any copy of it.
    Future<(CampusStore, _SessionPortal)> open(
      WidgetTester tester,
      StudentSession session,
      Widget Function(CampusStore store) page, {
      http.Response Function()? answer,
    }) async {
      tester.view.physicalSize = const Size(400, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final portal = _SessionPortal(session, answer);
      final data = (await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        return CampusStore(
          await SharedPreferences.getInstance(),
          portal: portal,
        );
      }))!;
      addTearDown(data.dispose);
      await tester.pumpWidget(
        MaterialApp(theme: ridgeTheme(Brightness.light), home: page(data)),
      );
      await tester.pumpAndSettle();
      return (data, portal);
    }

    final pages = <String, Widget Function(CampusStore)>{
      'services': (store) => ServiceDirectoryPage(store: store),
      'answers': (store) => FinancialAidPage(store: store),
      'news': (store) => NewsPage(store: store, feature: _news),
    };
    for (final MapEntry(key: name, value: page) in pages.entries) {
      testWidgets('$name: a visitor is asked for it, not for a connection', (
        tester,
      ) async {
        final (data, portal) = await open(tester, StudentSession.visitor, page);
        expect(find.text('Sign in with UCT'), findsOneWidget);
        expect(find.byType(RidgeRefresh), findsNothing);
        for (final wrong in [
          'onnection',
          'online',
          'Try again',
          'No answers',
        ]) {
          expect(find.textContaining(wrong), findsNothing, reason: wrong);
        }
        expect(portal.requests, 0);

        portal.move(StudentSession.ended);
        await tester.pumpAndSettle();
        expect(find.text('Your UCT sign-in ended'), findsOneWidget);
        expect(find.text('Sign in again'), findsOneWidget);
        expect(portal.requests, 0);
        expect(data.content.error, isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }

    for (final (name, answer, message) in [
      (
        'no signal',
        () => throw http.ClientException('No signal'),
        'Ridge can’t reach UCT right now.',
      ),
      (
        'a fault at UCT',
        () => http.Response('', 503),
        'UCT isn’t answering right now.',
      ),
    ]) {
      testWidgets('$name is named for what it is', (tester) async {
        for (final page in [pages['answers']!, pages['news']!]) {
          final (_, portal) = await open(
            tester,
            StudentSession.unconfirmed,
            page,
            answer: answer,
          );
          expect(find.textContaining(message), findsOneWidget);
          expect(find.textContaining('Sign in'), findsNothing);
          final before = portal.requests;
          await tester.tap(find.text('Try again'));
          await tester.pumpAndSettle();
          expect(portal.requests, greaterThan(before));
          await tester.pumpWidget(const SizedBox());
        }
      });
    }

    testWidgets('the services page still leads to UCT’s own', (tester) async {
      await open(tester, StudentSession.visitor, pages['services']!);
      expect(find.text('Open UCT services'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a copy on the phone stays, without a pull for a newer one', (
      tester,
    ) async {
      final (data, _) = await open(
        tester,
        StudentSession.visitor,
        pages['services']!,
      );
      data.content.features = [_news];
      await data.content.setHidden('none', false);
      await tester.pumpAndSettle();
      expect(find.text('Campus news'), findsOneWidget);
      expect(find.text('Sign in with UCT'), findsNothing);
      expect(find.byType(RidgeRefresh), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('news arrives by itself after signing in', (tester) async {
      final (_, portal) = await open(
        tester,
        StudentSession.visitor,
        pages['news']!,
        answer: () => http.Response(
          '{"items":[{"title":"A synthetic story","link":"https://news.uct.ac.za/x","description":"Text"}]}',
          200,
        ),
      );
      expect(find.text('A synthetic story'), findsNothing);
      portal.move(StudentSession.active);
      await tester.pumpAndSettle();
      expect(find.text('A synthetic story'), findsOneWidget);
      expect(find.text('Sign in with UCT'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('news stays when newer stories do not arrive', (tester) async {
      var answers = true;
      await open(
        tester,
        StudentSession.active,
        pages['news']!,
        answer: () => answers
            ? http.Response(
                '{"items":[{"title":"A synthetic story","link":"https://news.uct.ac.za/x","description":"Text"}]}',
                200,
              )
            : http.Response('', 503),
      );
      answers = false;
      await tester.drag(find.text('A synthetic story'), const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(find.text('A synthetic story'), findsOneWidget);
      expect(find.textContaining('Not updated. '), findsOneWidget);
      expect(find.text('Couldn’t load the news'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });
}

final _news = UctFeature.fromJson({
  'code': '4119',
  'desc': 'Campus news',
  'menuRefCode': 'TILE',
  'feeds': [
    {'desc': 'Campus news', 'url': 'https://news.example.test/feed'},
  ],
});

/// A portal whose session changes on request, and that counts what is asked.
class _SessionPortal extends StudentPortal {
  factory _SessionPortal(
    StudentSession session,
    http.Response Function()? answer,
  ) {
    late final _SessionPortal portal;
    return portal = _SessionPortal._(
      session,
      MockClient((_) async {
        portal.requests++;
        return answer?.call() ?? http.Response('', 503);
      }),
    );
  }

  _SessionPortal._(this._session, http.Client client)
    : super(
        client: client,
        cookieReader: () async => '',
        cookieWriter: (_, _) async {},
        cookieClearer: () async {},
      ) {
    authenticated = _session == StudentSession.active;
  }

  StudentSession _session;
  int _moves = 0;
  int requests = 0;

  void move(StudentSession session) {
    _session = session;
    authenticated = session == StudentSession.active;
    _moves++;
    notifyListeners();
  }

  @override
  StudentSession get session => _session;
  @override
  int get generation => _moves;
}
