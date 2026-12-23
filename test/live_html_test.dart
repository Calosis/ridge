import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as html;
import 'package:ridge/data/live/live.dart';

final base = Uri.parse('https://www.uct.ac.za/students/parking');

List<LiveSection> read(String body, {bool boldHeadings = false}) => sections(
  html.parse('<body>$body</body>').body!,
  base,
  boldHeadings: boldHeadings,
);

void main() {
  test('a reply loses everything that runs, frames or asks', () {
    final document = LiveReply.text('''
<html><head><script>steal()</script><style>p{}</style></head><body>
<noscript>Turn on JavaScript</noscript><template>Later</template>
<iframe src="https://example.com">Frame</iframe><svg><text>Icon</text></svg>
<form><input name="q"><button>Search</button></form>
<object>Object</object><embed src="x"><p onclick="steal()">Hello</p>
</body></html>''').html();
    expect(plain(document.body!), 'Hello');
    expect(
      document.querySelectorAll('script, iframe, form, object, embed'),
      isEmpty,
    );
  });

  group('text', () {
    test('keeps words of separate blocks apart, and only real text', () {
      final body = html
          .parse(
            '<div>One<br>two</div><ul><li>three</li><li>fo\u00adur</li></ul>'
            '<p>fi<b>ve</b>\u200b \u202e six\u00a0seven</p>',
          )
          .body!;
      expect(plain(body), 'One two three four five six seven');
    });

    test('is decoded by what the bytes are, not what a header says', () {
      Uint8List bytes(List<int> values) => Uint8List.fromList(values);
      expect(decodeText(utf8.encode('Café “open”')), 'Café “open”');
      expect(
        decodeText(bytes([0x43, 0x61, 0x66, 0xe9, 0x20, 0x93, 0x6f, 0x94])),
        'Café “o”',
        reason: 'Windows-1252',
      );
      // One broken byte does not turn a UTF-8 page into gibberish.
      expect(
        decodeText(bytes([...utf8.encode('Café '), 0xff, 0x21])),
        'Café \ufffd!',
      );
      expect(
        () => decodeText(bytes([0xff, 0xfe, 0x41, 0x00])),
        throwsFormatException,
      );
      expect(decodeText(Uint8List(0)), '');
    });

    test('of an endless page ends', () {
      final body = html.parse('<p>${'word ' * 100000}</p>').body!;
      final section = sections(body, base).single;
      expect(section.text.length, lessThanOrEqualTo(20000));
      expect(plain(body).length, lessThanOrEqualTo(20000));
    });
  });

  test('only https, phone numbers and mail addresses can be opened', () {
    String? link(String? href) => safeLink(href, base)?.toString();

    expect(link('/fees'), 'https://www.uct.ac.za/fees');
    expect(link('discs#red'), 'https://www.uct.ac.za/students/discs#red');
    expect(link('https://www.gov.za/x'), 'https://www.gov.za/x');
    expect(link('http://www.uct.ac.za/x'), 'https://www.uct.ac.za/x');
    expect(link('tel:+27 (21) 000-0000'), 'tel:+27210000000');
    expect(link('tel:021%20000%200000'), 'tel:0210000000');
    expect(
      link('mailto:help@uct.ac.za?subject=Send&body=money'),
      'mailto:help@uct.ac.za',
    );
    for (final refused in [
      null,
      '',
      'javascript:alert(1)',
      ' JavaScript:alert(1)',
      'data:text/html,hello',
      'intent://x#Intent;end',
      'file:///etc/passwd',
      'http://example.com/',
      'http://notuct.ac.za/',
      'http://www.uct.ac.za:8080/',
      'https://www.uct.ac.za@example.com/',
      'https:///x',
      'tel:*21*0210000000#',
      'tel:12',
      'mailto:a@uct.ac.za,b@example.com',
      'mailto:nobody',
      'tel:%zz',
      'https://[::',
    ]) {
      expect(link(refused), isNull, reason: refused);
    }
    expect(link('/${'x' * 3000}'), isNull);
  });

  group('a UCT page', () {
    test('is its main part, with the aside and without the extras', () {
      final document = html.parse('''
<nav>Menu</nav><article class="node node--view-mode-hero"><h1>Parking</h1></article>
<article class="node node--view-mode-full full"><div class="node__content">
<section class="node__section"><p>Text</p></section>
<div class="field--name-field-toggle-open-closed">Closed</div>
<aside class="node__aside"><p>Contacts</p></aside>
<div class="rw-paragraph--feedback-form--wrapper">Was this page helpful?</div>
</div></article><footer>Footer</footer>''');
      final main = uctPage(document);
      expect(plain(main), 'Text Contacts');
      expect(main.querySelector('aside.node__aside'), isNotNull);
    });

    test('without a main part is not one', () {
      for (final other in ['', 'Access denied', '<main><p>New</p></main>']) {
        expect(
          () => uctPage(html.parse(other)),
          throwsFormatException,
          reason: other,
        );
      }
    });
  });

  group('sections', () {
    test('follow the headings, and forget empty ones', () {
      final found = read('''
<p>Before</p><h2>Discs <em>and</em> bays</h2><p>Red</p><div><p>Blue</p>loose</div>
<h2> </h2><h3>Visitors</h3><h2>Fines</h2><p>None</p>''');
      expect(
        [for (final s in found) (s.level, s.heading, s.text)],
        [
          (0, '', 'Before'),
          (2, 'Discs and bays', 'Red\nBlue\nloose'),
          (3, 'Visitors', ''),
          (2, 'Fines', 'None'),
        ],
      );
    });

    test('keep links, bold and line breaks', () {
      final text =
          read('''
<p>  Ask the <a href="/office">Traffic <b>office</b></a>.<br>
Open <strong>daily</strong><br><br><a href="javascript:x()">Map</a> </p>''')
                  .single
                  .blocks
                  .single
              as LiveText;
      expect(text.spans, [
        const LiveSpan('Ask the '),
        LiveSpan('Traffic ', link: Uri.parse('https://www.uct.ac.za/office')),
        LiveSpan(
          'office',
          link: Uri.parse('https://www.uct.ac.za/office'),
          strong: true,
        ),
        const LiveSpan('.\nOpen '),
        const LiveSpan('daily\n', strong: true),
        const LiveSpan('Map'),
      ]);
    });

    test('read an accordion as questions and answers', () {
      final found = read('''
<h2>Questions</h2><div class="uct-accordion">
<button class="uct-accordion__question">Who may park?</button>
<div class="uct-accordion__content"><p>Students</p></div>
<button class="uct-accordion__question">Where?</button>
<div class="uct-accordion__content"><p>Lower Campus</p></div></div>''');
      expect(
        [for (final s in found) (s.level, s.heading, s.text)],
        [
          (2, 'Questions', ''),
          (3, 'Who may park?', 'Students'),
          (3, 'Where?', 'Lower Campus'),
        ],
      );
    });

    test('take a short bold line as a heading only when asked', () {
      const body =
          '<h3>Discs</h3><p><strong>Red disc:</strong></p><p>Residences</p>'
          '<p><b>Note</b> that</p>';
      expect(read(body), hasLength(1));
      expect(
        [
          for (final s in read(body, boldHeadings: true))
            (s.level, s.heading, s.text),
        ],
        [(3, 'Discs', ''), (4, 'Red disc', 'Residences\nNote that')],
      );
    });

    test('mark what the page sets apart', () {
      final blocks = read('''
<p>Plain</p><div class="alert alert-info"><p>Closed today</p></div>
<p class="note">Bring a card</p><p>Plain</p>''').single.blocks;
      expect(
        [for (final b in blocks.cast<LiveText>()) (b.text, b.notice)],
        [
          ('Plain', false),
          ('Closed today', true),
          ('Bring a card', true),
          ('Plain', false),
        ],
      );
    });

    test('keep steps, and the lists inside them', () {
      final list =
          read('''
<ol><li>Open <a href="tel:0210000000">the app</a>
<ul><li>Android</li><li><p>iPhone</p><p>iPad</p></li></ul></li>
<li><div><ol><li>First</li></ol></div></li><li> </li></ol>''')
                  .single
                  .blocks
                  .single
              as LiveList;
      expect(list.numbered, isTrue);
      expect(list.items, hasLength(2));
      expect(list.items.first.spans.last.link, Uri.parse('tel:0210000000'));
      expect(list.items.first.nested!.numbered, isFalse);
      expect(
        [for (final item in list.items.first.nested!.items) item.text],
        ['Android', 'iPhone\niPad'],
      );
      expect(list.items.last.nested!.items.single.text, 'First');
    });

    test('keep the columns of a table straight', () {
      final table =
          read('''
<table><thead><tr><th>Day</th><th>Opens</th><th>Closes</th></tr></thead><tbody>
<tr><td rowspan="2">Weekdays</td><td>08:00</td><td>22:00</td></tr>
<tr><td colspan="2">By appointment</td></tr>
<tr><td></td><td> </td><td></td></tr>
<tr><td>Sunday</td><td rowspan="999">Closed</td></tr></tbody></table>''')
                  .single
                  .blocks
                  .single
              as LiveTable;
      expect(table.rows, [
        ['Day', 'Opens', 'Closes'],
        ['Weekdays', '08:00', '22:00'],
        ['Weekdays', 'By appointment', 'By appointment'],
        ['Sunday', 'Closed'],
      ]);
    });

    test('read a table that only does layout as what is in it', () {
      final found = read(
        '<table><tr><td><h2>Left</h2><p>One</p></td><td><p>Two</p></td></tr></table>',
      );
      expect((found.single.heading, found.single.text), ('Left', 'One\nTwo'));
    });

    test('survive markup that is broken or nested very deeply', () {
      expect(
        read('<p>One<li>Two<table><p>Three').map((s) => s.text),
        isNotEmpty,
      );
      final deep = '${'<div>' * 400}Deep${'</div>' * 400}';
      expect(read(deep).single.text, 'Deep');
    });
  });
}
