import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/status/status_alert.dart';
import 'package:ridge/data/status/status_reader.dart';
import 'package:ridge/data/status/status_time.dart';
import 'package:ridge/data/status/uct_service.dart';

import 'support/campus_info_fixtures.dart' show campusInfoNow, reply;
import 'support/status_fixtures.dart';

final _now = campusInfoNow;

LiveReply _reply(String html) =>
    reply(html, address: 'https://icts.uct.ac.za/news-archive');

List<StatusAlert> _news(List<NewsItem> items) =>
    parseStatusNews(_reply(newsPage(items)));

StatusAlert _one(String title, [String posted = 'Wed, 03/17/2027 - 09:41']) =>
    _news([(title, posted)]).single;

void main() {
  group('The news of ICTS', () {
    test('without anything about a service is no alert', () {
      expect(_news([quietNews]), isEmpty);
    });

    test('has a problem, with its time and its page', () {
      final alert = _one('Problem affecting access to Amathuba');
      expect(alert.kind, AlertKind.problem);
      expect(alert.posted, DateTime.utc(2027, 3, 17, 9, 41));
      expect(alert.services, [UctService.amathuba]);
      expect(
        '${alert.page}',
        'https://icts.uct.ac.za/articles/problem-affecting-access-to-amathuba',
      );
      expect(alert.at(_now), AlertState.now);
    });

    test('has several, in their order', () {
      final alerts = _news([amathubaDown, quietNews, olderProblem]);
      expect(alerts.map((alert) => alert.title), [
        'Problem affecting access to Amathuba',
        'Problem affecting external mail',
      ]);
      expect(alerts.map((alert) => alert.at(_now)), [
        AlertState.now,
        AlertState.over,
      ]);
    });

    test('says that something is over', () {
      for (final title in [
        'Resolved: Problem affecting eduroam',
        'RESOLVED - Problem affecting eduroam',
        'Update: resolved problem affecting eduroam',
      ]) {
        expect(_one(title).at(_now), AlertState.over, reason: title);
      }
      expect(
        _one('Resolved: Problem affecting eduroam').title,
        'Problem affecting eduroam',
      );
      expect(
        _one('Update: problem affecting eduroam').at(_now),
        AlertState.now,
      );
    });

    test('a problem that nobody called over is claimed for a day', () {
      final alert = _one(
        'Problem affecting eduroam',
        'Tue, 03/16/2027 - 10:21',
      );
      expect(alert.at(_now), AlertState.now);
      expect(alert.at(_now.add(const Duration(minutes: 1))), AlertState.unsaid);
    });

    test('has planned work, and work without a date', () {
      final planned = _one(
        'PeopleSoft unavailable from 19 March 18:00 to 20 March 08:00',
      );
      expect(planned.kind, AlertKind.maintenance);
      expect(planned.at(_now), AlertState.planned);
      expect(planned.from, DateTime.utc(2027, 3, 19, 18));
      expect(planned.at(DateTime.utc(2027, 3, 20)), AlertState.now);
      expect(planned.at(DateTime.utc(2027, 3, 20, 8)), AlertState.over);

      final vague = _one('Emergency maintenance on PaperCut');
      expect(vague.kind, AlertKind.maintenance);
      expect(vague.at(_now), AlertState.unknown);
    });

    test('work that was called off is no work', () {
      final alert = _one('Scheduled maintenance on 28 March postponed');
      expect(alert.kind, AlertKind.news);
      expect(callsOff(alert), isTrue);
      expect(alert.at(_now), AlertState.unknown);
    });

    test('changes that need nobody to wait are not problems', () {
      for (final title in [
        'MFA change coming 1st April 2027',
        'Changes to the eduroam certificate may affect you',
        'New Microsoft 365 colours',
      ]) {
        final alert = _one(title);
        expect(alert.kind, AlertKind.news, reason: title);
        expect(alert.services, isEmpty, reason: title);
      }
    });

    test('is read with the month first, checked by the day of the week', () {
      final alert = _one(
        'Problem affecting eduroam',
        'Fri, 03/12/2027 - 07:13',
      );
      expect(alert.posted, DateTime.utc(2027, 3, 12, 7, 13));
      expect(
        () => _news([('Problem affecting eduroam', 'Mon, 03/17/2027 - 09:41')]),
        throwsFormatException,
      );
    });

    test('is cut to its newest articles', () {
      final page = newsPage([
        amathubaDown,
        for (var i = 0; i < 90; i++) ('Problem $i with eduroam', quietNews.$2),
      ]);
      final cut = cutStatusNews(utf8.encode(page));
      expect(cut.length, lessThan(page.length ~/ 2));
      final alerts = parseStatusNews(_reply(utf8.decode(cut)));
      expect(alerts.first.services, [UctService.amathuba]);
      expect(alerts, hasLength(40));
    });

    test('is not mistaken for a changed page or nonsense', () {
      for (final page in [
        '',
        'not a page',
        '<html><body><main><h1>News</h1><p>Moved.</p></main></body></html>',
        newsPage([]),
        newsPage([('Problem affecting eduroam', 'yesterday')]),
      ]) {
        expect(() => parseStatusNews(_reply(page)), throwsFormatException);
      }
      expect(
        () => cutStatusNews(utf8.encode('nothing')),
        throwsFormatException,
      );
    });
  });

  group('The board "Service status"', () {
    test('can be empty', () {
      expect(parseStatusBoard(_reply(boardPage())), isEmpty);
    });

    test('has days without a time', () {
      final alert = parseStatusBoard(
        _reply(
          boardPage([
            (
              title: 'Library search unavailable',
              from: '2027-03-17',
              until: '2027-03-18',
              text: 'Primo will be unavailable while it is upgraded.',
            ),
          ]),
        ),
      ).single;
      expect(alert.wholeDays, isTrue);
      expect(alert.services, [UctService.library]);
      expect(alert.at(_now), AlertState.now);
      expect(alert.at(DateTime.utc(2027, 3, 18, 23)), AlertState.now);
      expect(alert.at(DateTime.utc(2027, 3, 19)), AlertState.over);
    });

    test('that has changed is not an empty one', () {
      for (final page in [
        '<html><body><main><p>No upcoming notices.</p></main></body></html>',
        boardPage().replaceFirst('view-empty', 'something-else'),
        '',
      ]) {
        expect(() => parseStatusBoard(_reply(page)), throwsFormatException);
      }
    });
  });

  group('The page of an article', () {
    test('says when it was posted and changed', () {
      final detail = parseStatusDetail(_reply(amathubaArticle));
      expect(detail.posted, DateTime.utc(2027, 3, 17, 9, 41, 6));
      expect(detail.changed, DateTime.utc(2027, 3, 17, 10, 5));
      expect(detail.touched.services, {UctService.amathuba});
      expect(detail.text, startsWith('ICTS is aware of a problem'));
    });

    test('"when it has been resolved" does not say that it is over', () {
      expect(parseStatusDetail(_reply(amathubaArticle)).resolved, isFalse);
    });

    test('says that it is over above the older message', () {
      final detail = parseStatusDetail(
        _reply(
          articlePage('Problem affecting eduroam', [
            'The problem affecting eduroam has been resolved.',
            'Previous message: 17th March at 9.23 a.m.',
            'ICTS is aware of a problem affecting eduroam.',
          ]),
        ),
      );
      expect(detail.resolved, isTrue);
    });

    test('that was over once can be open again', () {
      final detail = parseStatusDetail(
        _reply(
          articlePage('Problem affecting eduroam', [
            'Eduroam is unavailable again on Upper Campus.',
            'Previous message sent at 1:33 p.m.',
            'The problem affecting eduroam has been resolved.',
          ]),
        ),
      );
      expect(detail.resolved, isFalse);
    });
  });

  group('The Sundays for maintenance', () {
    test('are read with what they touch and what they spare', () {
      final plan = parseMaintenancePlan(_reply(planPage()));
      final next = plan.slots[1];
      expect(next.from, DateTime.utc(2027, 3, 28, 9));
      expect(next.until, DateTime.utc(2027, 3, 28, 17));
      expect(next.touches(UctService.peopleSoft), isTrue);
      expect(next.touches(UctService.mobile), isTrue);
      expect(next.touches(UctService.amathuba), isFalse);
      expect(next.touches(UctService.mail), isFalse);
    });

    test('are only read where the day of the week is right', () {
      // The table of one year under the heading of another.
      expect(
        () => parseMaintenancePlan(_reply(planPage(planSundays, 2026))),
        throwsFormatException,
      );
      expect(
        () => parseMaintenancePlan(_reply('<html><body></body></html>')),
        throwsFormatException,
      );
    });
  });

  group('What a sentence touches', () {
    Set<UctService> hit(String text) => touchedBy(text).services;

    test('is known by names that are certain', () {
      for (final (text, service) in [
        ('Problem affecting access to Amathuba', UctService.amathuba),
        ('Outlook is down', UctService.mail),
        ('Problem affecting external mail', UctService.mail),
        (
          'Some Microsoft 365 services may be unavailable',
          UctService.microsoft,
        ),
        ('Problem affecting WiFi on campus', UctService.wifi),
        ('Eduroam connectivity issues', UctService.wifi),
        ('Problem affecting internet access', UctService.network),
        ('PeopleSoft will be unavailable', UctService.peopleSoft),
        ('Emergency maintenance on PaperCut', UctService.printing),
        ('Problem affecting student cards', UctService.card),
        ('Primo is not working', UctService.library),
      ]) {
        expect(hit(text), {service}, reason: text);
      }
    });

    test('is nothing when the name could be something else', () {
      for (final text in [
        'Problem affecting some ICT systems and services',
        'Problem affecting phone calls to IT Helpdesk and MPS',
        'Problem affecting the Microsoft Teams client on Polycom handsets',
        'Problem affecting a shared drive',
        // Whoever has a problem is told where to go.
        'If you have problems, log a call in the UCT Mobile app.',
        'Please contact us by UCT email about any issues.',
      ]) {
        final touched = touchedBy(text);
        expect(touched.services, isEmpty, reason: text);
        expect(touched.everything, isFalse, reason: text);
      }
    });

    test('is not what UCT names as fine', () {
      for (final text in [
        'All ICT services, excluding Amathuba, ServiceNow, UCT email and '
            'Microsoft 365 services, will be unavailable from 09:00 to 17:00.',
        'All UCT services will be unavailable, except for Amathuba and UCT '
            'email.',
        'Amathuba and UCT email will not be impacted. However, all other UCT '
            'services will be unavailable.',
      ]) {
        final touched = touchedBy(text);
        expect(touched.services, isEmpty, reason: text);
        expect(touched.everything, isTrue, reason: text);
        expect(
          touched.spared,
          containsAll([UctService.amathuba, UctService.mail]),
          reason: text,
        );
      }
    });

    test('the headline is surer than the text under it', () {
      final touched = touchedBy('Problem affecting eduroam').explainedBy(
        touchedBy(
          'If you are already connected to eduroam, your connection is not '
          'affected.',
        ),
      );
      expect(touched.services, {UctService.wifi});
    });
  });

  group('When something happens', () {
    final posted = DateTime.utc(2027, 1, 6, 8);
    void reads(String text, DateTime? from, [DateTime? until]) {
      final when = periodIn(text, posted);
      expect((when?.from, when?.until), (from, until), reason: text);
    }

    test('is read when a sentence leaves no doubt', () {
      reads(
        'SAP unavailable from 8 January 12:00 to 13 January 08:00',
        DateTime.utc(2027, 1, 8, 12),
        DateTime.utc(2027, 1, 13, 8),
      );
      reads(
        'On Sunday, 10th January 2027 from 09:00 to 17:00',
        DateTime.utc(2027, 1, 10, 9),
        DateTime.utc(2027, 1, 10, 17),
      );
      reads(
        'Saturday 9 January, 6 p.m. - 1 a.m.',
        DateTime.utc(2027, 1, 9, 18),
        DateTime.utc(2027, 1, 10, 1),
      );
      reads('From 1 February', DateTime.utc(2027, 2));
      // The year turns between the two.
      expect(
        periodIn('Down on 2 January', DateTime.utc(2026, 12, 28))?.from,
        DateTime.utc(2027, 1, 2),
      );
    });

    test('is not guessed', () {
      reads('Overnight (10 p.m. - 1 a.m.)', null);
      reads('This Sunday from 09:00 to 17:00', null);
      reads('On 8, 9 January and 10 January at 09:00', null);
      reads('On 31 February', null);
      // 9 January 2027 is a Saturday.
      reads('On Sunday 9 January', null);
      expect(periodIn('On 9 January at 09:00', null), isNull);
    });
  });
}
