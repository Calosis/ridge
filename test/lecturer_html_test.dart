import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as html;
import 'package:ridge/features/amathuba/reading/lecturer_html.dart';

import 'support/lecturer_texts.dart';

void main() {
  String tidy(String source, {String known = ''}) =>
      tidyLecturerHtml(source, known: known);

  /// The words, without markup or repeated space.
  String words(String source) {
    final root = html.parseFragment(source);
    for (final element in root.querySelectorAll('style,script,xml')) {
      element.remove();
    }
    return (root.text ?? '').replaceAll(RegExp(r'[\s\u00a0]+'), '');
  }

  group('structure', () {
    test('Word’s list paragraphs become one list with its levels', () {
      final list = html
          .parseFragment(tidy(wordAnnouncement))
          .querySelector('ul')!;
      expect(list.children, hasLength(3));
      expect(list.children.first.text, 'Your student card. No card, no test.');
      expect(
        list.children[1].querySelector('ul > li')!.text,
        'Printed or photocopied notes will be taken away',
      );
      expect(list.text, isNot(contains('·')));
    });

    test('bold lines over text become headings, warnings do not', () {
      final root = html.parseFragment(tidy(wordAnnouncement));
      expect(root.querySelectorAll('h3').map((h) => h.text), [
        'Venues and times:',
        'What to bring',
        'If you cannot write',
        'Past papers',
      ]);
      expect(
        tidy('<p><b>Bring your card!</b></p><p>And a pen.</p>'),
        isNot(contains('h3')),
      );
      expect(tidy('<p>Text</p><p><b>The end</b></p>'), isNot(contains('h3')));
    });

    test('typed bullets and numbers become lists, single ones stay text', () {
      expect(
        tidy('<p>- one<br>- two</p>'),
        '<ul><li>one</li><li>two</li></ul>',
      );
      expect(
        tidy('<div>3) three<br>4) <b>four</b></div>'),
        '<ol start="3"><li>three</li><li><b>four</b></li></ol>',
      );
      expect(
        tidy('<p>b. second<br>c. third</p>'),
        '<ol type="a" start="2"><li>second</li><li>third</li></ol>',
      );
      expect(tidy('<p>- 5 degrees</p>'), '<p>- 5 degrees</p>');
      expect(tidy('<p>2) only this</p>'), '<p>2) only this</p>');
      // Not counting on from each other.
      expect(tidy('<p>1) a<br>4) b</p>'), '<p>1) a<br>4) b</p>');
    });

    test('empty paragraphs go, line breaks stay', () {
      expect(
        tidy(
          '<p>&nbsp;</p><p>One<br>two</p><div><br></div><p>Three<br><br>four</p>',
        ),
        '<p>One<br>two</p><p>Three</p><p>four</p>',
      );
      expect(tidy('One\nTwo\n\nThree'), '<p>One<br>Two</p><p>Three</p>');
      expect(tidy('<p>&nbsp;</p><div><br></div>'), isEmpty);
    });

    test('a table keeps its rows, and a layout gives them up', () {
      final table = LecturerTable.of(
        html.parseFragment(tidy(wordAnnouncement)).querySelector('table')!,
      );
      expect(table.header, [
        'Surname',
        'Venue',
        'Arrive',
        'Invigilator to ask for',
      ]);
      expect(table.rows, hasLength(4));
      expect(table.rows.last.last.isEmpty, isTrue);
      expect(
        tidy('<table><tr><td><p>Only</p><p>text</p></td></tr></table>'),
        '<p>Only</p><p>text</p>',
      );
    });

    test('merged cells are written out where they apply', () {
      final table = LecturerTable.of(
        html
            .parseFragment(
              '<table><tr><th>Day</th><th>Slot</th><th>Room</th></tr>'
              '<tr><td colspan="3">Week 1</td></tr>'
              '<tr><td rowspan="2">Monday</td><td>1</td><td>A</td></tr>'
              '<tr><td>2</td><td>B</td></tr></table>',
            )
            .querySelector('table')!,
      );
      expect(LecturerTable.isDivider(table.rows.first), isTrue);
      expect(table.rows[2].map((cell) => cell.text), ['Monday', '2', 'B']);
      expect(table.rows[2].first.repeats, isTrue);
    });

    test('a title that the page shows already is left out', () {
      String first(String known) =>
          html.parseFragment(tidy(longBrief, known: known)).nodes.first.text!;
      expect(
        first('Assignment 2: Parallel terrain search'),
        startsWith('In this'),
      );
      expect(first('Assignment 2'), startsWith('CSC2002S Assignment 2'));
    });
  });

  group('content', () {
    test('no word is lost', () {
      for (final text in [
        wordAnnouncement,
        longFeedback,
        longPost,
        houseRules,
      ]) {
        final before = words(
          text.replaceAll(
            RegExp(r'<span style="mso-list:Ignore">.*?</span></span></span>'),
            '',
          ),
        );
        final after = words(tidy(text));
        // Addresses are shortened, and typed bullets are drawn.
        String bare(String value) => value
            .replaceAll(RegExp(r'https?://[^\s<]*'), '')
            .replaceAll(RegExp(r'(forms\.office\.com|example\.test)/…'), '')
            .replaceAll('-', '');
        if (!before.contains('http')) expect(bare(after), bare(before));
        expect(after.length, greaterThan(before.length * .7));
      }
    });

    test('links and pictures keep their addresses', () {
      Iterable<String?> all(String source, String tag, String key) => html
          .parseFragment(source)
          .querySelectorAll(tag)
          .map((element) => element.attributes[key]);
      expect(
        all(tidy(wordAnnouncement), 'a', 'href'),
        containsAll(all(wordAnnouncement, 'a', 'href')),
      );
      expect(
        all(tidy(wordAnnouncement), 'img', 'src'),
        all(wordAnnouncement, 'img', 'src'),
      );
    });

    test('scripts, styles, handlers and hidden text do not come through', () {
      const source =
          '<script>alert(1)</script><style>p{color:red}</style>'
          '<p onclick="x()" class="y" style="font-size:9pt">Seen'
          '<span style="display:none">hidden</span></p>'
          '<details onclick="x()"><script>alert(2)</script>'
          '<summary style="color:#000">More</summary></details>';
      expect(
        tidy(source),
        '<p>Seen</p><details><summary>More</summary></details>',
      );
    });

    test('colours keep their meaning and lose their shade', () {
      expect(
        tidy('<p><span style="color:#c00000">Late</span> work</p>'),
        '<p><span $inkAttribute="red">Late</span> work</p>',
      );
      expect(
        tidy(
          '<p><font color="black">A</font> <span style="color:rgb(51, 51, 51)">b</span></p>',
        ),
        '<p>A b</p>',
      );
      // Blue or underlined words that lead nowhere would look like links.
      expect(
        tidy('<p><u>One</u> and <span style="color:blue">two</span></p>'),
        '<p><strong>One</strong> and <strong>two</strong></p>',
      );
    });

    test('says when there is nothing to read', () {
      expect(lecturerHtmlIsEmpty(''), isTrue);
      expect(
        lecturerHtmlIsEmpty('<p>&nbsp;</p><style>p{}</style><br>'),
        isTrue,
      );
      expect(lecturerHtmlIsEmpty('<p><img src="a.png"></p>'), isFalse);
      expect(lecturerHtmlIsEmpty('0'), isFalse);
    });
  });

  group('links', () {
    test('links on lines of their own become rows', () {
      final rows = html
          .parseFragment(tidy(longBrief))
          .querySelector(linkRowsTag)!;
      expect(rows.children.map((link) => link.text), [
        'Fork and join tutorial',
        'example.test/amdahl',
        'sample report.docx',
      ]);
    });

    test('only addresses that Ridge opens become rows', () {
      for (final href in [
        'http://example.test',
        'tel:0210000000',
        'javascript:x()',
        '#top',
      ]) {
        expect(
          tidy('<p><a href="$href">Here</a></p>'),
          '<p><a href="$href">Here</a></p>',
          reason: href,
        );
      }
      expect(
        tidy('<p><a href="//example.test/a">Here</a></p>'),
        contains(linkRowsTag),
      );
      // A text cannot bring its own rows.
      expect(
        tidy(
          '<p>See <$linkRowsTag><a href="tel:1">x</a></$linkRowsTag> now</p>',
        ),
        '<p>See <a href="tel:1">x</a> now</p>',
      );
    });

    test('bare addresses open, without the punctuation around them', () {
      expect(
        tidy(
          '<p>See (https://example.test/a_(b)) or write to help@example.test.</p>',
        ),
        '<p>See (<a href="https://example.test/a_(b)">example.test/a_(b)</a>) '
        'or write to <a href="mailto:help@example.test">help@example.test</a>.</p>',
      );
      expect(
        tidy('<p>At http://example.test now</p>'),
        '<p>At http://example.test now</p>',
      );
    });

    test('long addresses are shown by their site', () {
      expect(shortAddress('https://www.example.test/'), 'example.test');
      expect(
        shortAddress(
          'https://forms.office.com/Pages/ResponsePage.aspx?id=123456789',
        ),
        'forms.office.com/…',
      );
    });
  });
}
