import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/features/amathuba/amathuba_updates_page.dart';
import 'package:ridge/features/amathuba/news/news_line.dart';
import 'package:ridge/features/amathuba/updates_seen.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/amathuba_fixtures.dart';

/// Ten past four in Cape Town.
final _now = DateTime.utc(2026, 10, 20, 14, 10);

Map<String, dynamic> _alert(
  String id,
  String message,
  Duration age, {
  int course = 1,
  bool opens = true,
}) => {
  'id': id,
  'message': message,
  'date': _now.subtract(age).toIso8601String(),
  'organization': {
    'id': graphId(course),
    'name': course == 1
        ? 'CSC2002S 2026 | Computer Science 2002'
        : 'STA2004F 2026 | Statistical Theory and Inference',
  },
  if (opens) 'announcementId': id,
};

final _alerts = [
  _alert('test', 'The test moves to Friday', const Duration(hours: 1)),
  _alert('notes', 'Notes are up', const Duration(hours: 2), course: 2),
  _alert(
    'content',
    'New content: Trees',
    const Duration(hours: 3),
    opens: false,
  ),
  _alert('tutor', 'A new tutor', const Duration(days: 1), course: 2),
];

void main() {
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 4)),
      );
    }
    await tester.pumpAndSettle();
  }

  /// [visited] is how long ago the student was here. Null for the first time.
  Future<void> show(
    WidgetTester tester, {
    required Duration? visited,
    List<Map<String, dynamic>>? alerts,
    String? next,
  }) async {
    SharedPreferences.setMockInitialValues({
      'amathuba.account.v1': '7',
      if (visited != null)
        'amathuba.updatesSeen.v2.7': jsonEncode({
          'since': _now.subtract(visited).toIso8601String(),
          'opened': <String>[],
        }),
    });
    tester.view
      ..physicalSize = const Size(412, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = (await tester.runAsync(
      () => learningClient((request) async {
        if (request.url.path != '/graphql') return learningResponse([]);
        final body = jsonDecode(request.body) as Map;
        return switch (body['operationName']) {
          'UpdateAlertsPage' => learningResponse({
            'data': {
              'updateAlertsPage': {'alerts': alerts ?? _alerts, 'next': next},
            },
          }),
          'Announcement' => learningResponse({
            'data': {
              'announcement': {
                'title': 'The test moves to Friday',
                'bodyHtml': '<p>Bring your student card.</p>',
              },
            },
          }),
          _ => http.Response('', 404),
        };
      }),
    ))!;
    final clock = CampusClock()..value = DateTime.utc(2026, 10, 20, 16, 10);
    addTearDown(clock.dispose);
    await tester.pumpWidget(
      ClockScope(
        clock: clock,
        child: MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: AmathubaUpdatesPage(client: client),
        ),
      ),
    );
    await settle(tester);
  }

  Future<String> since() async => (jsonDecode(
    (await SharedPreferences.getInstance()).getString(
      'amathuba.updatesSeen.v2.7',
    )!,
  ) as Map)['since'];

  /// The lines whose envelope is still sealed.
  Finder sealed() =>
      find.byWidgetPredicate((widget) => widget is NewsLine && widget.isNew);

  testWidgets('What is new comes first, and stays in its place once opened', (
    tester,
  ) async {
    await show(tester, visited: const Duration(hours: 5));
    expect(find.text('3 new'), findsOneWidget);
    expect(find.text('since your last visit'), findsOneWidget);
    expect(sealed(), findsNWidgets(3));
    expect(find.text('Yesterday'), findsOneWidget);
    final handle = tester.ensureSemantics();
    expect(
      find.bySemanticsLabel(
        'New. Announcement. The test moves to Friday. CSC2002S · Today',
      ),
      findsOneWidget,
    );
    handle.dispose();

    final line = find.byKey(const ValueKey('test'));
    final place = tester.getTopLeft(line);
    await tester.tap(find.text('The test moves to Friday'));
    await settle(tester);
    expect(
      find.textContaining('Bring your student card', findRichText: true),
      findsOneWidget,
    );
    await tester.pageBack();
    await settle(tester);
    expect(find.text('2 new'), findsOneWidget);
    expect(sealed(), findsNWidgets(2));
    expect(tester.getTopLeft(line), place);

    // Leaving the page is what makes all of it seen.
    expect(
      await since(),
      _now.subtract(const Duration(hours: 5)).toIso8601String(),
    );
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
    expect(
      DateTime.parse(await since()),
      _now.subtract(const Duration(hours: 1)),
    );
  });

  testWidgets('Once all of it is opened, it says so', (tester) async {
    await show(tester, visited: const Duration(minutes: 90));
    expect(find.text('1 new'), findsOneWidget);
    await tester.runAsync(
      () => UpdatesSeen.instance.markOpened(
        tester.widgetList<NewsLine>(sealed()).map((line) => line.update),
      ),
    );
    await settle(tester);
    expect(find.text('All read'), findsOneWidget);
    expect(find.text('since your last visit'), findsNothing);
  });

  testWidgets('Without anything new there are only the days', (tester) async {
    for (final visited in [const Duration(minutes: 5), null]) {
      await show(tester, visited: visited);
      expect(sealed(), findsNothing);
      expect(find.textContaining(RegExp(r'\d new')), findsNothing);
      expect(find.text('All read'), findsNothing);
      expect(find.byType(NewsLine), findsNWidgets(4));
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      // The day stands above, so a line only adds the time.
      expect(find.text('CSC2002S · 15:10'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    }
  });

  testWidgets('When there may be more on the next page, the count says so', (
    tester,
  ) async {
    await show(tester, visited: const Duration(days: 9), next: 'older');
    expect(find.text('4+ new'), findsOneWidget);
  });

  testWidgets('News without anything behind it can’t be opened', (
    tester,
  ) async {
    await show(tester, visited: null);
    for (final (id, opens) in [('test', true), ('content', false)]) {
      final line = tester.widget<NewsLine>(find.byKey(ValueKey(id)));
      expect(line.onOpen, opens ? isNotNull : isNull);
      expect(
        find.descendant(
          of: find.byKey(ValueKey(id)),
          matching: find.byType(Icon),
        ),
        opens ? findsOneWidget : findsNothing,
      );
    }
  });
}
