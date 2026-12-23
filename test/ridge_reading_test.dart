import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';

Future<Uint8List> _png() async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    const Rect.fromLTWH(0, 0, 90, 60),
    Paint()..color = const Color(0xFF2E7D5B),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(90, 60);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  test('initials cope with the names UCT services send', () {
    expect(RidgeAvatar.initials('Naledi Example'), 'NE');
    expect(RidgeAvatar.initials('Example, Naledi'), 'NE');
    expect(RidgeAvatar.initials('Example, Naledi (Dr)'), 'NE');
    expect(RidgeAvatar.initials('Dr Naledi Example'), 'NE');
    expect(RidgeAvatar.initials('Prof. T Example'), 'TE');
    expect(RidgeAvatar.initials('A/Prof Naledi Example'), 'NE');
    expect(RidgeAvatar.initials('Dr'), 'D');
    expect(RidgeAvatar.initials('Naledi van der Example'), 'NE');
    expect(RidgeAvatar.initials('Library'), 'L');
    expect(RidgeAvatar.initials('  émile  (staff) '), 'É');
    expect(RidgeAvatar.initials('+27 21 000 0000'), '');
    expect(RidgeAvatar.initials(''), '');
  });

  testWidgets('A small avatar keeps its initials inside the circle', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Center(
          child: Builder(
            builder: (context) => RidgeAvatar(
              'Wandile Mokoena',
              size: 20,
              paint: context.rc.paint(RidgeHue.fynbos),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(RidgeAvatar)), const Size.square(20));
    final text = tester.getRect(find.text('WM'));
    final circle = tester.getRect(find.byType(RidgeAvatar));
    expect(text.left, greaterThan(circle.left));
    expect(text.right, lessThan(circle.right));
    // The name is always written next to it.
    expect(find.bySemanticsLabel('WM'), findsNothing);
  });

  Future<void> pump(WidgetTester tester, ImageProvider? photo) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => RidgeByline(
              name: 'Naledi Example',
              detail: 'Yesterday, 16:40',
              paint: context.rc.paint(RidgeHue.protea),
              photo: photo,
            ),
          ),
        ),
      ),
    );
    if (photo != null) {
      // Decoding happens outside the test's fake clock.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
    }
    await tester.pumpAndSettle();
  }

  double photoOpacity(WidgetTester tester) => tester
      .widget<AnimatedOpacity>(
        find.descendant(
          of: find.byType(RidgeByline),
          matching: find.byType(AnimatedOpacity),
        ),
      )
      .opacity;

  testWidgets('A photo covers the initials once it has decoded', (
    tester,
  ) async {
    final bytes = (await tester.runAsync(_png))!;
    await pump(tester, MemoryImage(bytes));
    expect(photoOpacity(tester), 1);
    expect(tester.getSize(find.byType(Image)), const Size.square(42));
    expect(tester.takeException(), isNull);
  });

  testWidgets('A photo that cannot be read leaves the initials', (
    tester,
  ) async {
    await pump(tester, MemoryImage(Uint8List.fromList([1, 2, 3])));
    expect(tester.takeException(), isNull);
    expect(find.text('NE'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(RidgeByline),
        matching: find.byType(AnimatedOpacity),
      ),
      findsNothing,
    );
  });

  group('Plain text with a structure', () {
    /// One line for each block: "# heading", "- item", "= label | value".
    List<String> read(
      String text, {
      List<({String label, String url})> links = const [],
    }) => [
      for (final block in proseBlocks(text, links: links))
        ...switch (block) {
          ProseHeading(:final text) => ['# $text'],
          ProseParagraph(:final spans) => [spans.join()],
          ProseList(:final items) => [
            for (final item in items)
              '${'  ' * item.depth}${item.marker.isEmpty ? '-' : item.marker} '
                  '${item.spans.join()}',
          ],
          ProseFacts(:final facts) => [
            for (final fact in facts) '= ${fact.label} | ${fact.value.join()}',
          ],
        },
    ];

    test('finds paragraphs, headings and lists', () {
      expect(
        read(
          'Dear students\n\n\nThe office moves on Thursday, and it takes a whole day '
          'to carry everything across the road.\n\nWhat to bring\n\n'
          '• Your card\n• Proof of\nidentity\n\n• A pen\n\nHow it works:\n'
          '1. Queue\n2) Sign\n\nKind regards\nStudent Affairs',
        ),
        [
          'Dear students',
          'The office moves on Thursday, and it takes a whole day to carry '
              'everything across the road.',
          '# What to bring',
          '- Your card',
          '- Proof of identity',
          '- A pen',
          'How it works:',
          '1. Queue',
          '2. Sign',
          'Kind regards\nStudent Affairs',
        ],
      );
      expect(
        read('EXAM VENUES\nThe paper on Thursday moves to Jameson Hall.'),
        ['# EXAM VENUES', 'The paper on Thursday moves to Jameson Hall.'],
      );
    });

    test('leaves alone what is not certain', () {
      for (final text in [
        'Room 4\n1. floor',
        'The rate is - for now -\n- high',
        'Dr N Example\n\nDirector\n\nUniversity of Cape Town',
        'Please note: the office is closed on Friday.',
        'Subject to change: see the door',
        'On 01 02 2026 at 10:00 for 0123 people, ref 0098765432.',
        'Write to username@myuct.ac.za or fax 021 650 0000',
        'See http://example.test and ftp://uct.ac.za',
        '2026',
      ]) {
        expect(read(text).join('\n\n'), text, reason: text);
      }
      expect(read(''), isEmpty);
      expect(read(' \n \n'), isEmpty);
    });

    test('sets out facts and tables', () {
      expect(
        read(
          'Join us.\nDate: Thursday 22 October\nTime: 13:00 to 14:00\n\n'
          'Venue: Jameson Hall\nContact: events@uct.ac.za\n\nAll welcome.',
        ),
        [
          'Join us.',
          '= Date | Thursday 22 October',
          '= Time | 13:00 to 14:00',
          '= Venue | Jameson Hall',
          '= Contact | [events@uct.ac.za](mailto:events@uct.ac.za)',
          'All welcome.',
        ],
      );
      expect(read('Monday\t09:00\nTuesday\t10:00'), [
        '= Monday | 09:00',
        '= Tuesday | 10:00',
      ]);
    });

    test('finds addresses and numbers, and what follows them', () {
      expect(
        read(
          'Apply (https://www.uct.ac.za/students/fees/), or see '
          'www.lib.uct.ac.za. Ask help@uct.ac.za, 021 650 3595/6, '
          '+27 (0)21 650 1234 or (021) 650-1234.',
        ).single,
        'Apply ([uct.ac.za/students/fees](https://www.uct.ac.za/students/fees/)), '
        'or see [lib.uct.ac.za](https://www.lib.uct.ac.za). Ask '
        '[help@uct.ac.za](mailto:help@uct.ac.za), '
        '[021 650 3595](tel:+27216503595)/6, '
        '[+27 (0)21 650 1234](tel:+27216501234) or '
        '[(021) 650-1234](tel:+27216501234).',
      );
      expect(
        read('Library <https://lib.uct.ac.za/a(b)> 0800 24 25 26').single,
        'Library [lib.uct.ac.za/a(b)](https://lib.uct.ac.za/a(b)) '
        '[0800 24 25 26](tel:+27800242526)',
      );
      // UCT's own address without the s is safe to open with it.
      expect(
        read('http://www.uct.ac.za/x').single,
        '[uct.ac.za/x](https://www.uct.ac.za/x)',
      );
      expect(
        shortAddress(
          'https://www.uct.ac.za/students/fees-funding/2027/rules?a=1',
        ),
        'uct.ac.za/…/rules',
      );
    });

    test('gives running text its links on request', () {
      expect(
        proseSpans('Call 021 650 3595 or see uct.ac.za').join(),
        'Call [021 650 3595](tel:+27216503595) or see uct.ac.za',
      );
      expect(proseSpans('Nothing here').single.link, isNull);
      expect(proseSpans(''), isEmpty);
    });

    test('gives words their link back', () {
      expect(
        read(
          'There are two forms. Get the first here and the\nsecond form here.',
          links: [
            (label: 'here', url: 'https://uct.ac.za/1'),
            (label: 'gone', url: 'https://uct.ac.za/gone'),
            (label: 'second form', url: 'https://uct.ac.za/2'),
            (label: 'here', url: 'javascript:alert(1)'),
          ],
        ).single,
        'There are two forms. Get the first [here](https://uct.ac.za/1) and the\n'
        '[second form](https://uct.ac.za/2) here.',
      );
    });

    test('joins lines that a mail program broke', () {
      expect(
        read(
          'The Careers Service invites all final-year students to the annual\n'
          'employer evening in the Molly Blackburn Hall on Upper Campus. Dress\n'
          'is smart.\n\nCareers Service\nHoerikwaggo Building',
        ),
        [
          'The Careers Service invites all final-year students to the annual '
              'employer evening in the Molly Blackburn Hall on Upper Campus. '
              'Dress is smart.',
          'Careers Service\nHoerikwaggo Building',
        ],
      );
    });

    testWidgets('is read, tapped and wrapped like text', (tester) async {
      final opened = <String>[];
      for (final (width, scale) in [(420.0, 1.0), (240.0, 2.0)]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ridgeTheme(Brightness.light),
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: SizedBox(
                    width: width,
                    child: RidgeProse.structured(
                      'When and where it is\n\nDate: Thursday\nVenue: Jameson '
                      'Hall\n\n1. Bring your card\n2. Ask 021 650 3595 first'
                      '\n\nhttps://uct.ac.za/form',
                      onLink: (_, link) => opened.add('$link'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      }
      expect(
        tester.getSemantics(find.text('When and where it is')),
        isSemantics(isHeader: true),
      );
      await tester.ensureVisible(find.text('uct.ac.za/form'));
      await tester.tap(find.text('uct.ac.za/form'));
      await tester.ensureVisible(find.textContaining('021 650 3595'));
      await tester.tapOnText(find.textRange.ofSubstring('021 650 3595'));
      expect(opened, ['https://uct.ac.za/form', 'tel:+27216503595']);
    });

    testWidgets('changes nothing for plain RidgeProse', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: const Scaffold(body: RidgeProse('• One\n• Two\n\nuct.ac.za')),
        ),
      );
      expect(find.text('• One\n• Two'), findsOneWidget);
      expect(find.text('uct.ac.za'), findsOneWidget);
    });
  });
}
