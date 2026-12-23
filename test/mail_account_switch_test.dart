import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/features/mail/mail_glance.dart';
import 'package:ridge/features/mail/outlook_page.dart';
import 'package:ridge/theme/ridge_theme.dart';

import 'mail_fixture.dart';

const _phone = Size(400, 860);
const _tablet = Size(1200, 800);

/// The mailbox of one student, then of another, with different mail and a
/// different number of unread messages: 1, then 3.
class _Shared {
  _Shared() {
    box.add('a', subject: 'For the first')['body'] = {
      'contentType': 'text',
      'content': 'Text for the first',
    };
    box.intercept = (request) async {
      if (!holds(request)) return null;
      held++;
      // What the first mailbox says, as of now, and only later.
      final answer = box.handle(request);
      await late.future;
      return answer;
    };
  }

  final box = FakeMailbox();
  final late = Completer<void>();
  bool Function(http.Request request) holds = (_) => false;
  int held = 0;

  /// Every count that Today was told about.
  final counts = <int?>[];

  Future<void> open(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The portal has to be made inside runAsync. Made outside, it waits for the
    // clock of the test, which stands still in there.
    await tester.runAsync(() => box.portal.restore());
    final glance = MailGlance.of(box.portal);
    glance.addListener(() => counts.add(glance.value?.unread));
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: OutlookPage(portal: box.portal, client: box.client),
      ),
    );
    await settle(tester);
  }

  Future<void> switchAccount(WidgetTester tester) async {
    holds = (_) => false;
    box
      ..person = 456
      ..messages.clear();
    for (final id in ['x', 'y', 'z']) {
      box.add(id, subject: 'For the second $id');
    }
    box.requests.clear();
    counts.clear();
    await tester.runAsync(() => box.portal.restore());
    await settle(tester);
  }

  int? get unread => MailGlance.of(box.portal).value?.unread;

  void expectOnlySecond() {
    expect(find.textContaining('the first'), findsNothing);
    expect(counts, isNot(contains(1)));
    expect(unread, 3);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
    box.close();
  }

  static Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 700));
    }
  }
}

void main() {
  for (final (name, size) in [('phone', _phone), ('tablet', _tablet)]) {
    group('On a $name, after another student signs in,', () {
      testWidgets('a late list and late counts are dropped', (tester) async {
        final shared = _Shared()..holds = (_) => true;
        await shared.open(tester, size);
        expect(shared.held, greaterThanOrEqualTo(2));
        expect(find.textContaining('For the'), findsNothing);

        await shared.switchAccount(tester);
        expect(find.text('For the second x'), findsOneWidget);
        shared.expectOnlySecond();

        shared.late.complete();
        await _Shared.settle(tester);
        expect(find.text('For the second x'), findsOneWidget);
        shared.expectOnlySecond();
        await shared.close(tester);
      });

      testWidgets('a message that was still opening is dropped', (
        tester,
      ) async {
        final shared = _Shared();
        await shared.open(tester, size);
        expect(shared.unread, 1);
        shared.holds = (r) => r.url.path.endsWith('/messages/a');
        await tester.tap(find.text('For the first'));
        await _Shared.settle(tester);
        expect(shared.held, 1);

        await shared.switchAccount(tester);
        expect(find.text('Text for the first'), findsNothing);
        shared.late.complete();
        await _Shared.settle(tester);
        expect(find.text('Text for the first'), findsNothing);
        expect(shared.counts, isNot(contains(1)));
        expect(shared.unread, 3);
        // Nothing of the first student is asked for or changed any more.
        expect(
          shared.box.calls.where((call) => call.contains('/messages/a')),
          isEmpty,
        );
        await shared.close(tester);
      });

      testWidgets('a change accepted late does not touch the new counts', (
        tester,
      ) async {
        final shared = _Shared();
        await shared.open(tester, size);
        shared.holds = (r) => r.method == 'PATCH';
        await tester.tap(find.text('For the first'));
        await _Shared.settle(tester);
        expect(find.text('Text for the first'), findsOneWidget);
        expect(shared.held, 1);

        await shared.switchAccount(tester);
        expect(find.text('Text for the first'), findsNothing);
        expect(shared.unread, 3);
        shared.late.complete();
        await _Shared.settle(tester);
        // Unknown at the switch, then the new count, and nothing after that.
        expect(shared.counts, [null, 3]);
        expect(shared.unread, 3);
        expect(shared.box.writes, isEmpty);
        await shared.close(tester);
      });
    });
  }
}
