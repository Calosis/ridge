import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/practical/guide_article.dart';
import 'package:ridge/data/practical/guide_outline.dart';
import 'package:ridge/data/practical/guide_shapes.dart';

import 'support/practical_fixtures.dart';

GuideArticle _article(String body, {String aside = ''}) =>
    readGuide(practicalReply(uctTemplate(body, aside: aside)));

/// The shapes of a page that is one section.
List<GuideShape> _shapes(String body) => [
  for (final section in _article('<h3>Subject</h3>$body$_filler').sections)
    if (section.heading == 'Subject') ...shapesOf(section.blocks),
];

/// A page needs some length to count as one.
const _filler =
    '<h3>Rest</h3><p>Enough words to be a page and not an error, because a '
    'very short one is taken for a notice about maintenance and refused.</p>';

String _said(List<LiveSpan> spans) => spans.map((span) => span.text).join();

void main() {
  group('a link in a text', () {
    test('that is all there is becomes a row', () {
      final shape = _shapes(
        '<p>See the <a href="https://example.org/a">opening hours</a>.</p>',
      ).single;
      expect(shape, isA<WaysShape>());
      final way = (shape as WaysShape).ways.single;
      expect(way.label, 'See the opening hours');
      expect(way.link, Uri.parse('https://example.org/a'));
    });

    test('stays a link in the text when there is more to say', () {
      for (final text in [
        'Complete the <a href="https://example.org/f">application form</a> by '
            'Friday 26 March 2027. You will be asked for a sketch.',
        'Complete the <a href="https://example.org/f">form</a> by 26 March.',
      ]) {
        final shape = _shapes('<p>$text</p>').single;
        expect(shape, isA<TextShape>(), reason: text);
        final spans = (shape as TextShape).spans;
        expect(_said(spans), endsWith('.'));
        expect(spans.where((span) => span.link != null), hasLength(1));
        expect(
          spans.firstWhere((span) => span.link != null).text,
          isNot(contains('March')),
        );
      }
    });

    test('of a warning stays in the warning', () {
      final shape = _shapes(
        '<div class="alert"><p>The cash desk is closed. See the '
        '<a href="https://example.org/a">other ways</a>.</p></div>',
      ).single;
      expect(shape, isA<NoticeShape>());
      expect(_said((shape as NoticeShape).spans), contains('is closed'));
    });
  });

  test('bold names in a list are cases, with the price or "free"', () {
    final shape = _shapes(
      '<ul><li><strong>Lost cards:</strong> A new one costs R145.</li>'
      '<li><strong>Worn cards:</strong> Replaced free of charge.</li></ul>',
    ).single;
    final [lost, worn] = (shape as CasesShape).cases;
    expect((lost.name, lost.cost, lost.free), ('Lost cards', 'R145', false));
    expect((worn.name, worn.cost, worn.free), ('Worn cards', null, true));
  });

  test('a list under a warning is part of it', () {
    final shape = _shapes(
      '<div class="alert"><p>Students who owe money will:</p></div>'
      '<ul><li>not graduate</li><li>not get results</li></ul>',
    ).single;
    expect(
      _said((shape as NoticeShape).spans),
      'Students who owe money will:\n• not graduate\n• not get results',
    );
  });

  test('a short form in a price list is written out', () {
    final prices = shapesOf([
      for (final section in readGuide(practicalReply(pricesPage)).sections)
        ...section.blocks,
    ]).whereType<PricesShape>().single;
    expect(
      prices.boards.expand((board) => board.columns),
      containsAll(['single sided', 'double sided']),
    );
    expect(
      '${prices.boards.map((board) => board.rows)}',
      allOf(contains('R0.91'), contains('R2.13'), contains('R0.17')),
    );
  });

  group('the outline', () {
    GuideOutline outline(String body, {Uri? apart}) {
      final article = _article(body);
      return outlineOf(article.sections, links: article.links, apart: apart);
    }

    test('puts what only introduces the service last', () {
      final page = outline(
        '<p>We are proud to serve a vibrant campus community every day.</p>'
        '<h3>How to apply</h3><p>Apply at the desk.</p>$_filler',
      );
      expect(page.opening, isEmpty);
      expect(page.about, hasLength(1));
      expect(page.chapters.single.subjects.first.title, 'How to apply');
    });

    test('keeps a warning in sight', () {
      final page = outline(
        '<div class="alert"><p>The office is closed this week.</p></div>'
        '<h3>How to apply</h3><p>Apply at the desk.</p>$_filler',
      );
      expect(_said(page.notices.single.spans), contains('is closed'));
    });

    test('gives a link with a button of its own no row as well', () {
      const body =
          '<h3>Pay</h3><p><a href="https://example.org/pay">Pay online</a></p>'
          '<p><a href="https://example.org/help">Get help</a></p>$_filler';
      List<String> rows(GuideOutline page) => [
        for (final shape in page.chapters.single.subjects.first.shapes)
          if (shape is WaysShape)
            for (final way in shape.ways) way.label,
      ];
      expect(rows(outline(body)), ['Pay online', 'Get help']);
      expect(rows(outline(body, apart: Uri.parse('https://example.org/pay'))), [
        'Get help',
      ]);
    });

    test('loses no row that has no link', () {
      final page = outline(
        '<h3>Contact</h3><ul>'
        '<li><a href="https://example.org/a">Portal</a></li>'
        '<li><a href="https://example.org/b">Chat</a></li>'
        '<li>Ask at the front desk</li></ul>$_filler',
      );
      final ways = page.chapters.single.subjects.first.shapes.single;
      expect((ways as WaysShape).ways.map((way) => way.label), [
        'Portal',
        'Chat',
        'Ask at the front desk',
      ]);
    });

    test('turns a wall of paragraphs into points', () {
      final page = outline(
        '<h3>Register</h3><p>Come to the office.</p><p>Bring your card.</p>'
        '<p>Speak to a member of staff.</p>$_filler',
      );
      final shape = page.chapters.single.subjects.first.shapes.single;
      expect((shape as PointsShape).items.map((item) => item.text), [
        'Come to the office.',
        'Bring your card.',
        'Speak to a member of staff.',
      ]);
    });
  });

  test('short answers come from the page or not at all', () {
    final article = readGuide(practicalReply(wifiPage('phone')));
    expect(article.find(r'(username@[\w.]*\w)'), 'username@wf.example.ac.za');
    expect(article.find(r'opens at (\d+)'), isNull);
  });

  test('a link with one word says what it is about', () {
    final article = _article(
      _filler,
      aside:
          '<h3>See also</h3><ul><li>New here '
          '(<a href="https://example.org/1">staff</a> | '
          '<a href="https://example.org/2">students</a>)</li></ul>',
    );
    expect(article.links.map((link) => link.label), [
      'New here: staff',
      'New here: students',
    ]);
  });
}
