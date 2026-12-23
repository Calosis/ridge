import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ridge/data/amathuba/amathuba_exception.dart';
import 'package:ridge/data/freshness.dart';
import 'package:ridge/data/portal/portal_exception.dart';

void main() {
  group('Is it worth saying?', () {
    final now = DateTime.utc(2026, 10, 21, 14, 14);
    Standing stand({
      Duration? age,
      Duration goodFor = GoodFor.plans,
      bool loading = false,
      bool failed = false,
      bool asked = false,
    }) => standingOf(
      readAt: age == null ? null : now.subtract(age),
      now: now,
      goodFor: goodFor,
      loading: loading,
      failed: failed,
      asked: asked,
    );

    test('loading is not failing', () {
      expect(stand(), Standing.waiting);
      expect(stand(loading: true), Standing.waiting);
      expect(stand(loading: true, failed: true), Standing.waiting);
      expect(stand(failed: true), Standing.missing);
    });

    test('a good copy needs no words, whatever Ridge tried by itself', () {
      const age = Duration(hours: 20);
      expect(stand(age: age), Standing.fine);
      expect(stand(age: age, failed: true), Standing.fine);
      expect(stand(age: age, failed: true, asked: true), Standing.notNewer);
      expect(stand(age: age, asked: true), Standing.fine);
    });

    test('an old copy says so, and not while a newer one is coming', () {
      const age = Duration(days: 2, minutes: 1);
      expect(stand(age: const Duration(days: 2)), Standing.fine);
      expect(stand(age: age), Standing.old);
      expect(stand(age: age, loading: true), Standing.fine);
      expect(stand(age: age, goodFor: GoodFor.weeks), Standing.fine);
      expect(stand(age: age, goodFor: GoodFor.today), Standing.old);
    });

    test('its age takes the fewest words that are true', () {
      String when(Duration age) => readWhen(now.subtract(age), now);
      expect(when(Duration.zero), '14:14');
      expect(when(const Duration(hours: 14)), '00:14');
      expect(when(const Duration(hours: 15)), 'yesterday');
      expect(when(const Duration(days: 3)), '3 days ago');
      expect(when(const Duration(days: 9)), '12 October');
      // A phone whose clock was set back.
      expect(when(const Duration(hours: -1)), '15:14');
      expect(updatedWords(now, now), 'Updated 14:14');
      expect(
        oldWords(now.subtract(const Duration(days: 3)), now),
        'Last updated 3 days ago. It may have changed since.',
      );
    });
  });

  group('What went wrong', () {
    test('is known from whatever was thrown', () {
      for (final (error, trouble) in [
        (http.ClientException('Connection closed'), Trouble.offline),
        (const SocketException('Failed host lookup'), Trouble.offline),
        (TimeoutException('Slow'), Trouble.noAnswer),
        (const FormatException('Not JSON'), Trouble.noAnswer),
        (StateError('Anything'), Trouble.noAnswer),
        (Trouble.changed, Trouble.changed),
        (const PortalException.of(Trouble.busy), Trouble.busy),
        (const AmathubaException.of(Trouble.gone), Trouble.gone),
      ]) {
        expect(troubleOf(error), trouble, reason: '$error');
      }
    });

    test('is said in two short sentences, by who it was', () {
      for (final trouble in Trouble.values) {
        for (final who in ['UCT', 'Amathuba', 'Outlook', 'the library']) {
          final words = trouble.words(who);
          expect('. '.allMatches(words).length, 1, reason: words);
          expect(words.length, lessThan(100), reason: words);
          expect(words, startsWith(trouble.brief(who)));
        }
      }
      expect(
        Trouble.noAnswer.words('the library'),
        'The library isn’t answering right now. Try again in a few minutes.',
      );
      expect(Trouble.signIn.brief('Outlook'), 'Your Outlook sign-in ended.');
    });

    test('never brings the words of a developer to a page', () {
      const error = AmathubaException.of(
        Trouble.noAnswer,
        detail: 'courses: 503',
      );
      expect('$error', isNot(contains('503')));
      expect(troubleWords(error), Trouble.noAnswer.words('Amathuba'));
      expect(
        troubleWords(const FormatException('Bad JSON')),
        Trouble.noAnswer.words(),
      );
    });

    test('says first what did not happen', () {
      expect(
        undoneWords('Not sent', http.ClientException('x'), who: 'Outlook'),
        'Not sent. Ridge can’t reach Outlook right now.',
      );
      expect(
        undoneWords('Not sent', const PortalException('Choose an answer.')),
        'Not sent. Choose an answer.',
      );
    });
  });
}
