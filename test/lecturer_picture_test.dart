import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/features/amathuba/learning_content.dart';
import 'package:ridge/features/amathuba/reading/learning_prose.dart';
import 'package:ridge/features/amathuba/reading/lecturer_picture.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_viewer.dart';

import 'support/amathuba_fixtures.dart';
import 'support/course_pictures.dart';

const _source = '/content/enforced/12345-CSC2002S_2026/Image.png';

http.Response _picture() => http.Response.bytes(
  smallPicture,
  200,
  headers: {'content-type': 'image/png'},
);

void main() {
  Future<void> show(
    WidgetTester tester,
    AmathubaClient client,
    String body, {
    double width = 390,
    double text = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 1600);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(brightness),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: RidgeCard(child: LearningProse(body, client: client)),
          ),
        ),
      ),
    );
  }

  /// Reading how large a picture is happens outside of the test's clock.
  Future<void> arrive(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(tester.takeException(), isNull);
  }

  final shown = find.descendant(
    of: find.byType(LecturerPicture),
    matching: find.byType(Image),
  );

  testWidgets('a picture stands in the text in its own proportions', (
    tester,
  ) async {
    final client = await learningClient((r) async => _picture());
    // The lecturer's page squeezed it. Its own proportions count.
    await show(
      tester,
      client,
      '<p>Look:</p><p><img src="$_source" width="120" height="700"></p>'
      '<p>After it.</p>',
    );
    await arrive(tester);

    expect(tester.getSize(shown), const Size(120, 80));
    // And nothing but the usual space around it.
    final gap =
        tester.getTopLeft(find.text('After it.', findRichText: true)).dy -
        tester.getBottomLeft(shown).dy;
    expect(gap, inInclusiveRange(4, 28));
  });

  testWidgets('a wide picture fits the width of any screen', (tester) async {
    final client = await learningClient((r) async => _picture());
    for (final (width, text) in [(320.0, 2.0), (390.0, 1.0), (1000.0, 1.0)]) {
      await show(
        tester,
        client,
        '<p><img src="$_source" width="1240" alt="Map of the labs"></p>',
        width: width,
        text: text,
        brightness: Brightness.dark,
      );
      await arrive(tester);
      final size = tester.getSize(shown);
      expect(size.width, lessThan(width - 40));
      expect(size.width / size.height, closeTo(1.5, .01));
    }
  });

  testWidgets('what only pushed other things around is not asked for', (
    tester,
  ) async {
    final client = await learningClient((r) => fail('Asked for ${r.url}'));
    await show(
      tester,
      client,
      '<p>Text</p><img src="/content/spacer.gif" width="1" height="1">'
      '<img src="" alt="Nothing">',
    );
    await arrive(tester);
    expect(shown, findsNothing);
    expect(find.textContaining('didn’t load'), findsNothing);
  });

  testWidgets('one that does not come is a line, and all are asked again', (
    tester,
  ) async {
    var works = false;
    final client = await learningClient(
      (r) async => works ? _picture() : http.Response('', 500),
    );
    await show(
      tester,
      client,
      '<p><img src="$_source" width="1240" height="1800" alt="Image.png"></p>'
      '<p><img src="$_source?second" alt="Map of the labs"></p>',
    );
    await arrive(tester);

    // The name of a file says nothing to a student.
    expect(
      find.text(
        'A picture here didn’t load. Amathuba isn’t answering right now.',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('The picture “Map of the labs” didn’t load.'),
      findsOneWidget,
    );
    expect(find.textContaining('browser'), findsNothing);
    // No tall gap where it would have been.
    for (final missing in tester.widgetList(find.byType(LecturerPicture))) {
      expect(tester.getSize(find.byWidget(missing)).height, lessThan(140));
    }

    works = true;
    await tester.tap(find.text('Try again').first);
    await arrive(tester);
    expect(shown, findsNWidgets(2));
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('without the web sign-in the student can sign in again', (
    tester,
  ) async {
    final client = await learningClient(
      (r) async => http.Response(
        '',
        302,
        headers: {'location': '/d2l/login?sessionExpired=0'},
      ),
      webFiles: () => FakeWebFiles(
        (_) async =>
            webAnswer(Uri.parse('https://amathuba.uct.ac.za/d2l/login')),
      ),
    );
    await show(tester, client, '<p><img src="$_source"></p>');
    await arrive(tester);
    expect(find.text('Sign in to Amathuba again'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('a tap shows it large, or follows its link', (tester) async {
    final client = await learningClient((r) async => _picture());
    await show(
      tester,
      client,
      '<p><img src="$_source" width="300" alt="Map of the labs"></p>',
    );
    await arrive(tester);
    await tester.tap(shown);
    await arrive(tester);
    final viewer = tester.widget<RidgeViewer>(find.byType(RidgeViewer));
    expect(viewer.title, 'Map of the labs');
    final file = await viewer.load();
    expect(file.name, 'Image.png');
    expect(file.bytes, smallPicture);
  });

  testWidgets('it goes with the account', (tester) async {
    final client = await learningClient((r) async => _picture());
    await show(tester, client, '<p><img src="$_source" width="300"></p>');
    await arrive(tester);
    expect(shown, findsOneWidget);

    await client.disconnect();
    await arrive(tester);
    expect(shown, findsNothing);
    expect(find.text('Sign in to Amathuba again'), findsOneWidget);
  });

  test('a text says how a picture stands in it', () {
    PictureInText of(String source) =>
        PictureInText.of(html.parseFragment(source).querySelector('img')!);

    expect(of('<p>Let <img src="x.png"> be</p>').inline, isTrue);
    expect(of('<p><span><img src="x.png"></span></p>').inline, isFalse);
    expect(of('<img src="x.png" alt="Image1.png">').name, isNull);
    expect(of('<img src="x.png" alt="Lab map">').name, 'Lab map');
    expect(of('<img src="x.png" width="100%">').width, isNull);
    expect(of('<img src="x.png" width="40px">').width, 40);
    expect(
      of('<a href="https://example.org/join"><img src="x.png"></a>').link,
      'https://example.org/join',
    );
    // Only the same picture again, larger.
    expect(of('<a href="/content/x.png"><img src="x.png"></a>').link, isNull);
    expect(
      of('<img src="a/Lab%20map.png">').fileName('image/png'),
      'Lab map.png',
    );
    expect(
      of('<img src="/d2l/x?id=1" alt="Lab: map">').fileName('image/jpeg'),
      'Lab map.jpg',
    );
  });

  test('a file of the course is told from a page', () {
    String? name(String address, [String label = '']) =>
        courseFileName(learningOrigin.resolve(address), label);

    expect(name('/content/enforced/1-A/Week%201.pdf'), 'Week 1.pdf');
    expect(
      name(
        '/d2l/common/dialogs/quickLink/quickLink.d2l?ou=1&type=coursefile&fileId=Notes%2FWeek+2.docx',
      ),
      'Week 2.docx',
    );
    expect(name('/content/enforced/1-A/index.html'), isNull);
    expect(name('/d2l/home/1', 'Notes.pdf'), isNull);
    expect(name('https://example.org/Notes.pdf'), isNull);
  });
}
