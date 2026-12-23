import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/features/today/today_way.dart';
import 'package:ridge/theme/ridge_theme.dart';

void main() {
  const from = 16.0, to = 336.0;

  /// Seven units a letter, about what the real type takes.
  List<WayName> names(
    double? today, {
    List<WayStop> stops = const [],
    String goal = 'Lectures',
    double letter = 7,
  }) => wayNames(
    today: today,
    goal: goal,
    stops: stops,
    x: (share) => from + (to - from) * share,
    from: from,
    to: to,
    measure: (words) => words.length * letter,
  );
  List<String> words(List<WayName> row) => [for (final name in row) name.words];
  const results = (at: .43, label: 'Results', date: '12 Jan');

  group('The names under the mountain', () {
    test('a stop on the way has its date where there is room', () {
      expect(
        words(names(.1, stops: const [results])),
        unorderedEquals(['Today', 'Results 12 Jan', 'Lectures']),
      );
      expect(
        words(names(.1, stops: const [results], letter: 11)),
        unorderedEquals(['Today', 'Results', 'Lectures']),
      );
    });

    test('the date goes before another stop loses its name', () {
      const stops = [
        (at: .35, label: 'Results', date: '12 Jan'),
        (at: .62, label: 'Registration', date: '25 Jan'),
      ];
      expect(
        words(names(0, stops: stops)),
        containsAll(['Results', 'Registration']),
      );
    });

    test('the less important one goes when two would meet', () {
      const late = (at: .95, label: 'Results', date: '5 Feb');
      expect(
        words(names(.1, stops: const [late])),
        unorderedEquals(['Today', 'Lectures']),
      );
      expect(words(names(.985)), ['Today'], reason: 'the last day');
      const now = (at: .44, label: 'Results', date: '12 Jan');
      expect(
        words(names(.43, stops: const [now])),
        unorderedEquals(['Today', 'Lectures']),
      );
    });

    test('a name moves a little rather than push one out', () {
      final row = names(.77);
      expect(words(row), unorderedEquals(['Today', 'Lectures']));
      final today = row.firstWhere((name) => name.words == 'Today');
      expect(today.mark, inInclusiveRange(today.left, today.right));
    });

    test('they never meet, on any day and with any size of text', () {
      for (final letter in [5.0, 7.0, 10.0, 14.0]) {
        for (var day = 0; day <= 100; day++) {
          for (var stop = day; stop <= 100; stop += 3) {
            final row = names(
              day / 100,
              letter: letter,
              stops: [
                (at: stop / 100, label: 'Results', date: '12 Jan'),
                (at: (stop + 100) / 200, label: 'Registration', date: '1 Feb'),
              ],
            )..sort((a, b) => a.left.compareTo(b.left));
            expect(words(row), contains('Today'));
            for (final name in row) {
              expect(name.left, greaterThanOrEqualTo(from));
              expect(name.right, lessThanOrEqualTo(to));
            }
            for (var i = 1; i < row.length; i++) {
              expect(row[i].left - row[i - 1].right, greaterThan(13.9));
              expect(row[i].mark - row[i - 1].mark, greaterThan(19.9));
            }
          }
        }
      }
    });
  });

  testWidgets('The card is as tall in every state, and fits large text', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    Future<double> show(
      TodayWay way, {
      double width = 352,
      double text = 1,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(text)),
            child: SingleChildScrollView(
              child: Center(
                child: SizedBox(width: width, child: way),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      return tester.getSize(find.byType(TodayWay)).height;
    }

    TodayWay way(int days, double gone, [List<WayStop> stops = const []]) =>
        TodayWay(
          days: days,
          words: 'to go',
          detail: 'Monday',
          gone: gone,
          stops: stops,
          goal: 'Lectures',
          onTap: () {},
        );
    final first = await show(way(47, .1, const [results]));
    expect(first, inInclusiveRange(180, 205));
    expect(await show(way(1, .985)), first);
    expect(await show(way(26, .43)), first);
    expect(find.bySemanticsLabel('26 days to go. Monday'), findsOneWidget);
    for (final (width, text) in [(288.0, 2.0), (288.0, 1.0), (720.0, 1.0)]) {
      await show(way(47, .1, const [results]), width: width, text: text);
    }
    semantics.dispose();
  });
}
