import 'dart:async';
import 'dart:io' show SocketException;

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/transport/public_http_client.dart';
import 'package:ridge/api/transport/reach.dart';
import 'package:ridge/api/transport/reading.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/amathuba/amathuba_exception.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/portal/portal_exception.dart';
import 'package:ridge/data/practical/practical_sources.dart';
import 'package:ridge/data/status/status_words.dart';
import 'package:ridge/data/status/uct_service.dart';
import 'package:ridge/data/status/uct_status.dart';
import 'package:ridge/features/search/campus_destinations.dart';
import 'package:ridge/features/status/status_notice.dart';
import 'package:ridge/features/status/status_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/campus_landscape_painter.dart';
import 'package:ridge/ui/landscape/sky_art.dart';
import 'package:ridge/ui/landscape/status/status_board.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/campus_info_fixtures.dart';
import 'support/status_fixtures.dart';

Future<http.Response> _down() async => http.Response('', 503);
Future<http.Response> _noWay() => throw const SocketException('No way through');

/// [UctStatus] over made-up pages, at a time that can be moved.
class _World {
  _World(this.pages) {
    pages.now = () => now;
    status = UctStatus(pages.live, now: () => now);
  }

  final StatusPages pages;
  DateTime now = statusInstant;
  late final UctStatus status;

  StatusView get view => status.view;
  (String, String) get answer => statusAnswer(view, justSilent(view.now));
  void later(Duration time) => now = now.add(time);
}

void main() {
  group('When it asks', () {
    test('beside a failure, and not again for ten minutes', () async {
      final world = _World(StatusPages());
      Future<int> fail() async {
        world.status.somethingFailed();
        await pumpEventQueue();
        return world.pages.askedFor('news-archive');
      }

      expect(await fail(), 1);
      expect(world.pages.askedFor('service-status'), 1);
      world.later(const Duration(minutes: 9));
      expect(await fail(), 1);
      world.later(const Duration(minutes: 2));
      expect(await fail(), 2);
      // The Sundays of a year need no more than a look a day.
      expect(world.pages.askedFor('maintenance-slots'), 1);
    });

    test('never for Home, and never by itself', () async {
      final world = _World(StatusPages(news: [amathubaDown]))
        ..status.addListener(() {});
      await world.status.restore();
      seeReach(failed: {'amathuba.uct.ac.za': statusInstant});
      world.view;
      await pumpEventQueue();
      expect(world.pages.asked, isEmpty);
    });

    test('with a neutral name, and nothing about the student', () async {
      final world = _World(StatusPages());
      await world.status.look();
      for (final headers in world.pages.headers) {
        expect(
          headers['user-agent'] ?? headers['User-Agent'],
          'Mozilla/5.0 (compatible; CampusReader/1.0)',
        );
        expect(
          headers.keys.map((key) => key.toLowerCase()),
          isNot(contains('cookie')),
        );
      }
    });

    test('for the page of an alert only while that isn’t over', () async {
      final world = _World(
        StatusPages(
          news: [amathubaDown, olderProblem],
          articles: {amathubaDown.$1: amathubaArticle},
        ),
      );
      await world.status.look();
      await pumpEventQueue();
      expect(world.pages.asked.where((url) => url.contains('/articles/')), [
        endsWith('/articles/problem-affecting-access-to-amathuba'),
      ]);
      expect(world.view.current.single.text, contains('ICTS is aware'));
      expect(
        world.view.current.single.changed,
        DateTime.utc(2027, 3, 17, 10, 5),
      );
    });
  });

  group('What it knows', () {
    test('silence is only said after a fresh look at both pages', () async {
      final world = _World(StatusPages());
      expect(world.view.saysNothing, isFalse);
      await world.status.look();
      expect(world.view.saysNothing, isTrue);
      expect(world.answer, (
        'UCT hasn’t posted a problem',
        'Ridge looked at 10:20',
      ));
      world.later(const Duration(minutes: 31));
      expect(world.view.saysNothing, isFalse);
      expect(world.answer.$1, 'Ridge can’t see UCT’s notices');
    });

    test('one page alone can’t say that there is nothing', () async {
      for (final page in ['news-archive', 'service-status']) {
        final world = _World(StatusPages()..instead[page] = _down);
        await world.status.look();
        expect(world.view.saysNothing, isFalse, reason: page);
        expect(world.view.current, isEmpty, reason: page);
      }
    });

    test('an alert counts although the other page is gone', () async {
      final world = _World(
        StatusPages(news: [amathubaDown])..instead['service-status'] = _down,
      );
      await world.status.look();
      expect(world.view.about(UctService.amathuba), isNotNull);
      expect(world.answer, ('UCT posted a problem', 'With Amathuba at 09:41'));
    });

    test('an alert belongs to what it names and to nothing else', () async {
      final world = _World(StatusPages(news: [amathubaDown]));
      await world.status.look();
      for (final service in UctService.values) {
        expect(
          world.view.about(service),
          service == UctService.amathuba ? isNotNull : isNull,
          reason: service.words,
        );
      }
    });

    test('mail may be down with Microsoft 365, and says which', () async {
      final world = _World(
        StatusPages(
          news: [
            ('Microsoft 365 services unavailable', 'Wed, 03/17/2027 - 07:13'),
          ],
        ),
      );
      await world.status.look();
      final alert = world.view.about(UctService.mail)!;
      expect(
        alertWords(
          alert,
          world.view.named(alert, UctService.mail),
          world.view.now,
        ),
        'UCT posted a problem with Microsoft 365 at 07:13',
      );
    });

    test('something else never sets the headline', () async {
      for (final title in [
        'Problem affecting some ICT systems and services',
        'Problem affecting the doors of a computer lab',
        'Problem affecting phone calls to the printing office',
        'Problem affecting Wi-Fi in the drawing lab',
      ]) {
        final world = _World(
          StatusPages(news: [(title, 'Wed, 03/17/2027 - 08:00')]),
        );
        await world.status.look();
        expect(world.answer, (
          'Nothing posted about Amathuba, mail or Wi-Fi',
          'Ridge looked at 10:20',
        ), reason: title);
        // It is on the page, in UCT's words.
        expect(world.view.current.single.title, title);
        expect(world.view.forHome, isNull, reason: title);
        expect(
          UctService.values.map(world.view.about).nonNulls,
          isEmpty,
          reason: title,
        );
      }
    });

    test('maintenance is for Home within a day, and spares Amathuba', () async {
      final world = _World(StatusPages());
      await world.status.look();
      expect(world.view.planned.single.from, DateTime.utc(2027, 3, 28, 9));
      expect(world.view.forHome, isNull);

      // 11:00 on the Saturday before.
      world.now = DateTime.utc(2027, 3, 27, 9);
      expect(alertHeadline(world.view.forHome!, world.view.now), (
        'UCT plans maintenance',
        'Tomorrow, 09:00 to 17:00',
      ));
      expect(world.view.about(UctService.peopleSoft), isNull);

      world.now = DateTime.utc(2027, 3, 28, 8);
      expect(
        alertWords(world.view.about(UctService.mobile)!, null, world.view.now),
        'UCT is doing maintenance until 17:00',
      );
      expect(world.view.about(UctService.amathuba), isNull);
      expect(world.view.about(UctService.mail), isNull);

      world.now = DateTime.utc(2027, 3, 28, 15);
      expect(world.view.forHome, isNull);
    });

    test('work on one service says which', () async {
      final world = _World(
        StatusPages(
          news: [
            (
              'PeopleSoft unavailable 19 March from 18:00 to 20:00',
              'Tue, 03/16/2027 - 12:00',
            ),
          ],
        ),
      )..now = DateTime.utc(2027, 3, 18, 18);
      await world.status.look();
      expect(alertHeadline(world.view.forHome!, world.view.now), (
        'UCT plans maintenance',
        'PeopleSoft tomorrow, 18:00 to 20:00',
      ));
      world.now = DateTime.utc(2027, 3, 19, 17);
      expect(alertLine(world.view.forHome!, world.view.now), (
        'Maintenance',
        'On PeopleSoft until 20:00',
      ));
    });

    test('maintenance that was called off is not claimed', () async {
      final world = _World(
        StatusPages(
          news: [
            (
              'Scheduled maintenance this Sunday postponed',
              'Thu, 03/25/2027 - 10:00',
            ),
          ],
        ),
      )..now = DateTime.utc(2027, 3, 28, 8);
      await world.status.look();
      expect(world.view.current, isEmpty);
      expect(world.view.forHome, isNull);
    });
  });

  group('When UCT is done with it', () {
    test('it says so in the headline of the same article', () async {
      final world = _World(
        StatusPages(
          news: [
            (
              'Resolved: Problem affecting mail from outside UCT',
              'Tue, 03/16/2027 - 13:33',
            ),
          ],
        ),
      );
      await world.status.look();
      expect(world.view.current, isEmpty);
      expect(world.answer.$1, 'UCT hasn’t posted a problem');
      expect(world.view.earlier.single.resolved, isTrue);
    });

    test('or on its page, before the list does', () async {
      final world = _World(
        StatusPages(
          news: [amathubaDown],
          articles: {
            amathubaDown.$1: articlePage(amathubaDown.$1, [
              'The problem affecting access to Amathuba has been resolved.',
              'Previous message: 17th March at 9.41 a.m.',
              'ICTS is aware of a problem affecting access to Amathuba.',
            ]),
          },
        ),
      );
      await world.status.look();
      await pumpEventQueue();
      expect(world.view.current, isEmpty);
      expect(world.answer.$1, 'UCT hasn’t posted a problem');
    });

    test('or never. After a day that is no longer now', () async {
      const title = 'Some Microsoft 365 services may be unavailable';
      final world = _World(
        StatusPages(
          news: [(title, 'Sat, 03/13/2027 - 07:13')],
          articles: {
            title: articlePage(
              title,
              [
                'Users may be unable to reach Microsoft 365. This is a problem '
                    'of the supplier.',
                'ICTS will write again when the issue has been resolved.',
              ],
              posted: '2027-03-13T07:13:08+0200',
              changed: '2027-03-13T07:29:06+0200',
            ),
          },
        ),
      );
      await world.status.look();
      await pumpEventQueue();
      expect(world.view.current, isEmpty);
      expect(world.view.forHome, isNull);
      expect(world.view.about(UctService.mail), isNull);
      expect(world.answer.$1, 'UCT hasn’t posted anything new');
      expect(
        silenceWords(world.view, UctService.mail),
        'UCT last posted a problem with Microsoft 365 on Saturday at 07:13',
      );
      expect(
        silenceWords(world.view, UctService.amathuba),
        'UCT hadn’t posted anything new at 10:20',
      );
      final old = world.view.earlier.single;
      expect(old.resolved, isFalse);
      expect(postedDay(old.posted!, world.view.now), 'Saturday at 07:13');
    });

    test('unless it has just written something new in it', () async {
      const title = 'Problem affecting eduroam';
      final world = _World(
        StatusPages(
          news: [(title, 'Mon, 03/15/2027 - 07:13')],
          articles: {
            title: articlePage(
              title,
              ['Eduroam is unavailable again.'],
              posted: '2027-03-15T07:13:08+0200',
              changed: '2027-03-17T09:50:00+0200',
            ),
          },
        ),
      );
      await world.status.look();
      await pumpEventQueue();
      // By its day, not as if it were this morning's.
      expect(world.answer, (
        'UCT posted a problem',
        'With campus Wi-Fi on Monday at 07:13',
      ));
    });

    test('Home lets go two hours after the last look', () async {
      final world = _World(StatusPages(news: [amathubaDown]));
      await world.status.look();
      expect(world.view.forHome, isNotNull);
      world.later(const Duration(hours: 2, minutes: 1));
      expect(world.view.forHome, isNull);
    });
  });

  group('What Ridge has seen', () {
    final at = DateTime.utc(2027, 3, 17, 8);
    const amathuba = 'amathuba.uct.ac.za', icts = 'icts.uct.ac.za';
    void on(int minute, void Function() seen) =>
        withClock(Clock.fixed(at.add(Duration(minutes: minute))), seen);

    test('is said before UCT’s silence, and by its time', () async {
      final world = _World(StatusPages());
      await world.status.look();
      on(18, () => Reach.instance.answered(amathuba, 502));
      expect(world.answer, (
        'Amathuba had an error at 10:18',
        'UCT hadn’t posted a problem at 10:20',
      ));

      on(19, () => Reach.instance.answered('graph.microsoft.com', 503));
      expect(world.answer.$1, '2 services gave no answer');

      // Answered since, or too long ago to be news.
      on(20, () => Reach.instance.answered('graph.microsoft.com', 200));
      expect(world.answer.$1, 'Amathuba had an error at 10:18');
      world.later(const Duration(minutes: 29));
      expect(world.answer.$1, isNot(contains('Amathuba')));
    });

    test('leaves the first word to UCT when UCT explains it', () async {
      final world = _World(StatusPages(news: [amathubaDown]));
      await world.status.look();
      on(18, () => Reach.instance.answered(amathuba, 502));
      expect(world.answer, ('UCT posted a problem', 'With Amathuba at 09:41'));
    });

    test('stands beside what UCT says about something else', () async {
      final world = _World(
        StatusPages(
          news: [('Problem affecting eduroam', 'Wed, 03/17/2027 - 08:00')],
        ),
      );
      await world.status.look();
      on(18, () => Reach.instance.answered(amathuba, 502));
      expect(world.answer, (
        'Amathuba had an error at 10:18',
        'UCT posted a problem with campus Wi-Fi at 08:00',
      ));
    });

    test('mail that asks for a sign-in is not down', () {
      for (final status in [200, 401, 403, 429]) {
        on(0, () => Reach.instance.answered('graph.microsoft.com', status));
      }
      expect(justSilent(campusInfoNow), isEmpty);
      expect(
        Reach.instance.sighting(UctService.mail.answersFrom).failed,
        isNull,
      );
    });

    test('no way through counts only while somebody else answers', () {
      final reach = Reach();
      const broken = SocketException('Failed host lookup');
      on(0, () => reach.failed(amathuba, broken));
      expect(reach.sighting(UctService.amathuba.answersFrom).failed, isNull);
      on(1, () => reach.answered(icts, 200));
      expect(reach.sighting(UctService.amathuba.answersFrom).failed, at);
    });

    test('it is the phone until somebody else answers', () async {
      expect(Reach.instance.phoneIsOffline, isFalse);
      await readAgain<void>(
        _noWay,
        stopped: () => false,
      ).then<void>((_) {}, onError: (_) {});
      Reach.instance.failed(amathuba, const SocketException('No'));
      expect(Reach.instance.phoneIsOffline, isTrue);
      Reach.instance.answered(icts, 200);
      expect(Reach.instance.phoneIsOffline, isFalse);
    });
  });

  group('While UCT’s website is down', () {
    Future<void> look(_World world) =>
        withClock(Clock(() => world.now), () => world.status.look(now: true));

    test('it says so itself, and that comes first', () async {
      final world = _World(StatusPages()..instead['uct.ac.za'] = websiteDown);
      await look(world);
      expect(world.view.problem, LiveProblem.down);
      expect(world.answer, ('UCT’s website is down', 'Ridge looked at 10:20'));
      expect(world.view.saysNothing, isFalse);
      expect(world.view.forHome, isNull);

      world.later(const Duration(minutes: 5));
      world.pages.instead.clear();
      await look(world);
      expect(world.answer, (
        'UCT hasn’t posted a problem',
        'Ridge looked at 10:25',
      ));
    });

    test('silence is not called down', () async {
      Future<http.Response> silent() =>
          throw TimeoutException('No answer from icts.uct.ac.za');
      final world = _World(StatusPages()..instead['uct.ac.za'] = silent);
      await look(world);
      expect(world.answer, (
        'UCT’s website gives no answer',
        'Ridge looked at 10:20',
      ));
    });

    test('Amathuba still comes first when it fails too', () async {
      final world = _World(StatusPages()..instead['uct.ac.za'] = websiteDown);
      await look(world);
      seeReach(
        failed: {'amathuba.uct.ac.za': DateTime.utc(2027, 3, 17, 8, 18)},
      );
      expect(world.answer, (
        'Amathuba gave no answer at 10:18',
        'UCT’s website is down too',
      ));
    });

    test(
      'a page that Ridge can’t read is not a website that is down',
      () async {
        Future<http.Response> other() async => http.Response('<p>New</p>', 200);
        final world = _World(StatusPages()..instead['uct.ac.za'] = other);
        await look(world);
        expect(world.view.problem, LiveProblem.changed);
        expect(world.answer.$1, 'Ridge can’t see UCT’s notices');
      },
    );

    test('a file in place of a page is seen for what it is', () async {
      final client = PublicHttpClient(client: MockClient((_) => websiteDown()));
      addTearDown(client.close);
      await client.get(
        Uri.parse('https://uct.ac.za/shuttle'),
        timeout: const Duration(seconds: 1),
        unavailableMessage: '',
      );
      final seen = Reach.instance.sighting(UctService.website.answersFrom);
      expect(seen.errorPage, isTrue);
      expect(seen.answered, isNull);
    });
  });

  test('who a failure was about', () {
    for (final (error, who, service) in [
      (const AmathubaException.of(Trouble.offline), 'UCT', UctService.amathuba),
      (Trouble.noAnswer, 'Amathuba', UctService.amathuba),
      (
        const PortalException.of(Trouble.offline, who: 'Outlook'),
        'UCT',
        UctService.mail,
      ),
      (const PortalException.of(Trouble.offline), 'UCT', UctService.mobile),
      (Trouble.noAnswer, 'the library', UctService.library),
      (Trouble.noAnswer, 'the weather forecast', null),
    ]) {
      expect(UctService.of(error, who), service, reason: '$error $who');
    }
  });

  group('On a page', () {
    late SharedPreferences preferences;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      preferences = await SharedPreferences.getInstance();
    });

    CampusStore store(StatusPages pages) {
      final store = CampusStore(
        preferences,
        live: pages.live,
        now: () => statusInstant,
      );
      addTearDown(store.dispose);
      return store;
    }

    /// The big pages are read off this thread.
    Future<void> answers(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump(const Duration(milliseconds: 400));
      }
      await tester.pumpAndSettle();
    }

    Future<void> pump(
      WidgetTester tester,
      CampusStore store,
      Widget child, {
      bool page = false,
    }) async {
      tester.view.physicalSize = const Size(824, 2800);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ClockScope(
          clock: StoppedClock(),
          child: MaterialApp(
            theme: ridgeTheme(Brightness.light),
            builder: (context, child) => StatusScope(
              status: store.status,
              onOpen: (context) => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => StatusPage(store: store),
                ),
              ),
              child: child!,
            ),
            home: page ? child : Scaffold(body: child),
          ),
        ),
      );
      await answers(tester);
    }

    const trouble = RidgeTrouble(
      AmathubaException.of(Trouble.noAnswer),
      what: 'your courses',
      onRetry: null,
    );

    testWidgets('a failure says what UCT has posted and leads there', (
      tester,
    ) async {
      final pages = StatusPages(
        news: [amathubaDown],
        articles: {amathubaDown.$1: amathubaArticle},
      );
      await pump(tester, store(pages), trouble);
      final line = find.text(
        'UCT posted a problem with Amathuba at\u00A009:41',
      );
      expect(line, findsOneWidget);
      // The message itself is what it was.
      expect(find.text(Trouble.noAnswer.words('Amathuba')), findsOneWidget);

      await tester.tap(line);
      await tester.pumpAndSettle();
      expect(find.text('Is it down?'), findsOneWidget);
      expect(find.text('Problem affecting access to Amathuba'), findsOneWidget);
      expect(find.text('Solved?'), findsOneWidget);
    });

    testWidgets('silence is said with its time', (tester) async {
      await pump(tester, store(StatusPages()), trouble);
      expect(
        find.text('UCT hadn’t posted a problem at\u00A010:20'),
        findsOneWidget,
      );
    });

    testWidgets('a failure of the source is quiet beside another', (
      tester,
    ) async {
      final pages = StatusPages()..instead['icts.uct.ac.za'] = _down;
      await pump(tester, store(pages), trouble);
      expect(find.text('Is it down for everyone?'), findsOneWidget);
      expect(find.textContaining('posted'), findsNothing);
    });

    testWidgets('without a connection it is the phone', (tester) async {
      final pages = StatusPages()..instead['icts.uct.ac.za'] = _noWay;
      final campus = store(pages);
      await pump(
        tester,
        campus,
        const RidgeTrouble(
          AmathubaException.of(Trouble.offline),
          what: 'your courses',
          onRetry: null,
        ),
      );
      expect(find.byType(RidgePosted), findsOneWidget);
      expect(find.textContaining('Is it down'), findsNothing);
      expect(find.textContaining('posted'), findsNothing);

      await pump(tester, campus, StatusPage(store: campus), page: true);
      expect(find.text('Your phone is offline'), findsOneWidget);
      // Neither guide can be opened, so neither is offered.
      expect(find.text('Set up the Wi-Fi again'), findsNothing);
      expect(find.text('Reset your UCT password'), findsNothing);
    });

    testWidgets('a guide that is saved is offered offline', (tester) async {
      final pages = StatusPages(guides: {'uct-wireless-service': wifiPage});
      final campus = store(pages);
      await tester.runAsync(campus.live.feed(wifiAndroidGuide).open);
      pages.instead['icts.uct.ac.za'] = _noWay;
      await pump(tester, campus, StatusPage(store: campus), page: true);
      expect(find.text('Your phone is offline'), findsOneWidget);
      expect(find.text('Set up the Wi-Fi again'), findsOneWidget);
      expect(find.text('Reset your UCT password'), findsNothing);
    });

    testWidgets('it looks again when the phone is back', (tester) async {
      final pages = StatusPages()..instead['icts.uct.ac.za'] = _noWay;
      final campus = store(pages);
      await pump(tester, campus, StatusPage(store: campus), page: true);
      pages.instead.clear();
      await tester.runAsync(
        () => readAgain<void>(() async {}, stopped: () => false),
      );
      await answers(tester);
      expect(find.text('UCT hasn’t posted a problem'), findsOneWidget);
    });

    bool closed(WidgetTester tester) =>
        tester.widget<StatusBoard>(find.byType(StatusBoard)).closed;

    testWidgets('while UCT’s website is down, what answers stands below', (
      tester,
    ) async {
      final pages = StatusPages()..instead['uct.ac.za'] = websiteDown;
      final campus = store(pages);
      await pump(tester, campus, StatusPage(store: campus), page: true);
      seeReach(
        answered: {'graph.microsoft.com': DateTime.utc(2027, 3, 17, 8, 2)},
        errorPages: {'icts.uct.ac.za': statusInstant},
      );
      await tester.pumpAndSettle();
      expect(find.text('UCT’s website is down'), findsOneWidget);
      expect(find.textContaining('nobody can read them'), findsOneWidget);
      expect(find.text('Showed an error page'), findsOneWidget);
      expect(find.text('Answered Ridge'), findsOneWidget);
      // That page is down as well.
      expect(find.text('Open UCT’s page'), findsNothing);
      expect(closed(tester), isTrue);

      pages.instead.clear();
      await tester.tap(find.text('Look again'));
      await answers(tester);
      expect(find.text('Look again'), findsNothing);
      expect(closed(tester), isFalse);
    });

    testWidgets('while Ridge looks again, it does not say that UCT is silent', (
      tester,
    ) async {
      final pages = StatusPages()
        ..instead['uct.ac.za'] = () async => http.Response('', 503);
      final campus = store(pages);
      await pump(tester, campus, StatusPage(store: campus), page: true);
      await tester.pumpAndSettle();
      expect(find.text('Look again'), findsOneWidget);
      expect(find.text('Looking at UCT’s notices'), findsNothing);

      final answer = Completer<http.Response>();
      pages.instead['uct.ac.za'] = () => answer.future;
      await tester.tap(find.text('Look again'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Looking at UCT’s notices'), findsOneWidget);
      expect(find.text('Look again'), findsNothing);
      expect(find.byType(RidgeNote), findsNothing);
      // The shutters don't swing for every attempt.
      expect(closed(tester), isTrue);

      answer.complete(http.Response('', 503));
      await answers(tester);
      expect(find.text('Look again'), findsOneWidget);
    });

    testWidgets('while Ridge looks the board is open, and it says when that '
        'takes long', (tester) async {
      final answer = Completer<http.Response>();
      final pages = StatusPages()..instead['uct.ac.za'] = () => answer.future;
      final campus = store(pages);
      await tester.runAsync(() async {
        campus.status.look().ignore();
        await Future<void>.delayed(const Duration(milliseconds: 60));
      });
      await pump(tester, campus, StatusPage(store: campus), page: true);
      expect(find.text('Looking at UCT’s notices'), findsOneWidget);
      expect(closed(tester), isFalse);
      expect(find.text('Look again'), findsNothing);

      await tester.pump(const Duration(seconds: 8));
      expect(find.text('UCT’s website is slow to answer'), findsOneWidget);
      expect(closed(tester), isFalse);

      await tester.runAsync(() async {
        answer.complete(await websiteDown());
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await answers(tester);
      expect(find.text('UCT’s website is slow to answer'), findsNothing);
      expect(closed(tester), isTrue);
    });

    testWidgets('the sun keeps clear of the words at every hour', (
      tester,
    ) async {
      final campus = store(StatusPages());
      await tester.runAsync(campus.status.look);
      for (final width in [320.0, 412.0, 800.0]) {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        for (var hour = 6; hour < 20; hour++) {
          for (final minute in [0, 30]) {
            await tester.pumpWidget(
              ClockScope(
                clock: StoppedClock(DateTime.utc(2027, 3, 17, hour, minute)),
                child: MaterialApp(
                  theme: ridgeTheme(Brightness.light),
                  home: StatusPage(store: campus),
                ),
              ),
            );
            await tester.pump();
            final sky = find.byWidgetPredicate(
              (widget) => widget is CustomPaint && widget.painter is SkyPainter,
            );
            final box = tester.renderObject<RenderBox>(sky.first);
            final painter =
                tester.widget<CustomPaint>(sky.first).painter! as SkyPainter;
            final sun = box.localToGlobal(painter.place(box.size));
            for (final words in [
              'Is it down?',
              'UCT hasn’t posted a problem',
              'Ridge looked at 10:20',
            ]) {
              final text = tester.getRect(find.text(words));
              final nearest = Offset(
                sun.dx.clamp(text.left, text.right),
                sun.dy.clamp(text.top, text.bottom),
              );
              expect(
                (sun - nearest).distance - SkyArt.sunRadius,
                greaterThanOrEqualTo(8),
                reason: '$hour:$minute, $width wide, "$words"',
              );
            }
          }
        }
      }
    });

    testWidgets('it isn’t asked about anybody else, or about an answer', (
      tester,
    ) async {
      final pages = StatusPages(news: [amathubaDown]);
      await pump(
        tester,
        store(pages),
        const Column(
          children: [
            RidgePosted(Trouble.noAnswer, who: 'the weather forecast'),
            RidgePosted(AmathubaException.of(Trouble.signIn)),
            RidgePosted(AmathubaException.of(Trouble.changed)),
            RidgePosted(MailConnectionRequired()),
          ],
        ),
      );
      expect(pages.asked, isEmpty);
      expect(find.byType(RidgePress), findsNothing);
    });

    testWidgets('a toast has UCT’s word in place of its own', (tester) async {
      final campus = store(StatusPages(news: [amathubaDown]));
      await tester.runAsync(campus.status.look);
      late BuildContext inside;
      await pump(
        tester,
        campus,
        Builder(
          builder: (context) {
            inside = context;
            return const SizedBox.expand();
          },
        ),
      );
      showRidgeTrouble(inside, Trouble.noAnswer, who: 'Amathuba');
      await tester.pump();
      expect(
        find.text('Not updated. UCT posted a problem with Amathuba at 09:41.'),
        findsOneWidget,
      );
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('the page keeps two facts apart', (tester) async {
      seeReach(
        answered: {'graph.microsoft.com': DateTime.utc(2027, 3, 17, 8, 2)},
        failed: {'amathuba.uct.ac.za': DateTime.utc(2027, 3, 17, 8, 18)},
      );
      final campus = store(StatusPages());
      await pump(tester, campus, StatusPage(store: campus), page: true);
      expect(find.text('Amathuba gave no answer at 10:18'), findsOneWidget);
      expect(find.text('UCT hadn’t posted a problem at 10:20'), findsOneWidget);
      expect(find.text('Gave Ridge no answer'), findsOneWidget);
      expect(find.text('10:18'), findsOneWidget);
      // Mail, and the website that the notices came from.
      expect(find.text('Answered Ridge'), findsNWidgets(2));
      expect(find.text('10:02'), findsOneWidget);
      // Nobody has asked these today.
      expect(find.text('Library search'), findsNothing);
      expect(
        find.textContaining(RegExp('everything|works|working|fine')),
        findsNothing,
      );
    });

    testWidgets('a page that can’t be read says so, and where it is', (
      tester,
    ) async {
      final pages = StatusPages()
        ..instead['news-archive'] = () async =>
            http.Response('<p>New</p>', 200);
      final campus = store(pages);
      await pump(tester, campus, StatusPage(store: campus), page: true);
      expect(find.text('Ridge can’t see UCT’s notices'), findsOneWidget);
      expect(find.text('Open UCT’s page'), findsOneWidget);
    });

    testWidgets('the notices have it only while it lasts', (tester) async {
      final quiet = store(StatusPages());
      await tester.runAsync(quiet.status.look);
      await pump(tester, quiet, StatusNotice(store: quiet));
      expect(find.byType(RidgeRow), findsNothing);

      final down = store(StatusPages(news: [amathubaDown]));
      await tester.runAsync(down.status.look);
      await pump(tester, down, StatusNotice(store: down));
      expect(find.text('UCT posted a problem'), findsOneWidget);
      expect(find.text('With Amathuba at 09:41'), findsOneWidget);
    });

    testWidgets('search finds it in a student’s words', (tester) async {
      final campus = store(StatusPages());
      List<String> found(String query) => [
        for (final (_, page) in searchDestinations(campus, query)) page.title,
      ];
      for (final query in [
        'amathuba down',
        'amathuba not working',
        'wifi not working',
        'wi-fi broken',
        'is it down',
        'outlook offline',
        'maintenance',
        'eduroam problem',
      ]) {
        expect(found(query), contains('Is it down?'), reason: query);
      }
      // The services themselves come first when they are what was asked for.
      expect(found('amathuba').first, 'Amathuba');
      expect(found('mail').first, 'Mail');
    });
  });
}
