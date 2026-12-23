import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/hub/hub_services.dart';
import 'package:ridge/features/practical/guide_text.dart';
import 'package:ridge/features/services/service_navigation.dart';
import 'package:ridge/features/student/alert_detail_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/common.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_viewer.dart';

import 'gallery/hub_gallery_test.dart' show hubStore;
import 'support/notices_fixtures.dart';

/// The arrow pointing out says that a tap leaves Ridge, and nothing else does.
void main() {
  test('only what Ridge cannot show itself leaves it', () {
    for (final (link, leaves) in [
      ('https://www.uct.ac.za/files/form.pdf', false),
      ('https://uct.ac.za/media/819597', false),
      ('https://www.uct.ac.za/students', false),
      ('https://amathuba.uct.ac.za/d2l/home', true),
      ('https://example.test/form.pdf', true),
      // The same words, but nobody at UCT put the file there.
      ('https://uct.ac.za.example.test/form.pdf', true),
      ('http://www.uct.ac.za/files/form.pdf', true),
      ('mailto:help@example.test', true),
    ]) {
      expect(linkLeaves(Uri.parse(link)), leaves, reason: link);
    }
  });

  test('a service or a guide leaves Ridge for files and apps only', () {
    for (final (link, leaves) in [
      ('https://www.uct.ac.za/students', false),
      ('https://example.test/services', false),
      ('https://www.uct.ac.za/files/form.pdf', false),
      ('/campusm/form', false),
      ('https://example.test/form.pdf', true),
      ('https://wa.me/27000000000', true),
      ('campusm://openurl?url=https%3A%2F%2Fwa.me%2F27000000000', true),
      ('campusm://openurl?url=https%3A%2F%2Fexample.test', false),
      ('campusm://launchapp?android_app_url=https%3A%2F%2Fwa.me%2F1', true),
      ('campusm://menu?menucode=1', false),
      ('tel:0210000000', false),
      ('', false),
    ]) {
      expect(serviceLinkLeaves(link), leaves, reason: link);
    }
    expect(guideLinkLeaves(Uri.parse('https://example.test/a.docx')), isTrue);
    expect(guideLinkLeaves(Uri.parse('https://uct.ac.za/a.docx')), isFalse);
    expect(guideLinkLeaves(Uri.parse('https://uct.ac.za/fees')), isFalse);
  });

  test('the Hub marks a chat, and not what opens in Ridge', () async {
    final store = await hubStore();
    UctFeature named(String title) =>
        store.content.features.singleWhere((f) => f.title == title);
    expect(featureLeaves(store.content, named('UCT Chatbot')), isTrue);
    for (final title in [
      'UCT Libraries',
      'UCT Radio',
      'Clubs',
      'UCT news',
      'Student Wellness',
      'Quick polls',
    ]) {
      expect(featureLeaves(store.content, named(title)), isFalse);
    }
    store.dispose();

    // Without UCT's catalogue its website opens over Ridge instead.
    final bare = await hubStore(catalogue: false);
    bool leaves(String id) =>
        hubService(bare.content, id)!.external(bare.content);
    expect(leaves('careers'), isTrue);
    expect(leaves('wellness'), isFalse);
    bare.dispose();
  });

  testWidgets('a notice shows its own files, and marks what leaves', (
    tester,
  ) async {
    final launched = <String>[];
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, (
      call,
    ) async {
      launched.add('${call.arguments}');
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        launcher,
        null,
      ),
    );
    final desk = (await tester.runAsync(NoticesDesk.open))!;
    final alert = CampusAlert.fromJson({
      'code': 'a1',
      'title': 'Example notice',
      'message':
          '<p>Please read '
          '<a href="https://www.uct.ac.za/files/parking.pdf">the rules</a> and '
          '<a href="https://example.test/survey.pdf">the survey</a>.</p>',
      'read': 'Y',
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: AlertDetailPage(alert: alert, portal: desk.portal),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    Finder arrow(String title) => find.descendant(
      of: find.widgetWithText(RidgeRow, title),
      matching: find.byIcon(PhosphorIconsRegular.arrowUpRight),
    );
    expect(arrow('The rules'), findsNothing);
    expect(arrow('The survey'), findsOneWidget);

    await tester.tap(find.widgetWithText(RidgeRow, 'The rules'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final viewer = tester.widget<RidgeViewer>(find.byType(RidgeViewer));
    expect(viewer.title, 'The rules');
    expect(launched, isEmpty, reason: 'nothing outside Ridge was opened');
    await tester.pumpWidget(const SizedBox());
  });
}
