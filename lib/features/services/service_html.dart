import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';

/// Published UCT text, set like an article in the current appearance.
///
/// Scripts, handlers and the author's own colours and fonts are removed, so
/// that a page written for white paper is readable at night.
class ServiceHtml extends StatefulWidget {
  const ServiceHtml(this.source, {super.key, required this.onLink});

  final String source;

  /// Receives every link and embedded page.
  final ValueChanged<String> onLink;

  @override
  State<ServiceHtml> createState() => _ServiceHtmlState();
}

class _ServiceHtmlState extends State<ServiceHtml> {
  late String body = publishedHtml(widget.source);

  @override
  void didUpdateWidget(covariant ServiceHtml old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source) body = publishedHtml(widget.source);
  }

  @override
  Widget build(BuildContext context) =>
      PublishedText(body, onLink: widget.onLink);
}

/// What [publishedHtml] made of a page, or a part of it, without a surface.
///
/// Steps become a numbered trail and a table becomes rows, because both are
/// too wide or too quiet as running text on a phone.
class PublishedText extends StatelessWidget {
  const PublishedText(this.body, {super.key, required this.onLink});

  final String body;
  final ValueChanged<String> onLink;

  static String _css(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  static Map<String, String>? _style(dom.Element element, RidgeColors c) {
    final top = _top(element);
    final first = top && element.previousElementSibling == null;
    // The surface it stands on brings its own space.
    final last = top && element.nextElementSibling == null;
    return switch (element.localName) {
      'h1' || 'h2' => {
        'font-family': RidgeType.serif,
        'font-size': '21px',
        'font-weight': '600',
        'line-height': '1.25',
        'margin': '${first ? 0 : 28}px 0 8px 0',
      },
      'h3' || 'h4' || 'h5' || 'h6' => {
        'font-size': '16px',
        'font-weight': '600',
        'line-height': '1.35',
        'margin': '${first ? 0 : 22}px 0 5px 0',
      },
      'p' => {'margin': '0 0 ${last ? 0 : 12}px 0'},
      'ul' ||
      'ol' => {'margin': '0 0 ${last ? 0 : 12}px 0', 'padding-left': '20px'},
      'li' => {
        'margin': '0 0 ${element.nextElementSibling == null ? 0 : 6}px 0',
      },
      'a' => {'color': _css(c.link), 'text-decoration': 'underline'},
      'blockquote' => {
        'margin': '4px 0 ${last ? 0 : 14}px 0',
        'padding': '12px 14px',
        'background-color': _css(c.canvas),
        'border-radius': '${RidgeRadius.tile.round()}px',
      },
      'table' => {
        'margin': '4px 0 ${last ? 0 : 18}px 0',
        'border-collapse': 'collapse',
      },
      'th' || 'td' => {
        'padding': '9px 10px 9px 0',
        'border-bottom': '1px solid ${_css(c.line)}',
        'vertical-align': 'top',
        if (element.localName == 'th') 'font-weight': '600',
        if (element.localName == 'th') 'text-align': 'left',
      },
      'hr' => {
        'margin': '20px 0',
        'border-bottom': '1px solid ${_css(c.line)}',
      },
      'img' => {'margin': '4px 0 14px 0'},
      _ => null,
    };
  }

  /// Not inside anything else. The text is parsed as a piece of a page, whose
  /// outermost elements have no element around them.
  static bool _top(dom.Element element) =>
      element.parent == null || element.parent!.localName == 'body';

  static String _embedLabel(String source) {
    final uri = Uri.tryParse(source);
    final host = uri?.host ?? '', path = uri?.path ?? '';
    if (host.contains('youtu') || host.contains('vimeo')) {
      return 'Watch the video';
    }
    if (path.contains('/spreadsheets')) return 'Open the spreadsheet';
    if (path.contains('/maps')) return 'Open the map';
    if (path.contains('/forms')) return 'Open the form';
    return 'Open embedded page';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return HtmlWidget(
      body,
      baseUrl: Uri.parse(portalOrigin),
      textStyle: context.type.body,
      rebuildTriggers: [c],
      customStylesBuilder: (element) => _style(element, c),
      onLoadingBuilder: (_, _, _) => const ArticleSkeleton(),
      onTapUrl: (url) {
        onLink(url);
        return true;
      },
      customWidgetBuilder: (element) {
        final last = _top(element) && element.nextElementSibling == null;
        final below = EdgeInsets.only(top: 2, bottom: last ? 0 : 14);
        switch (element.localName) {
          case 'iframe':
            final source = element.attributes['src'];
            if (source == null) return const SizedBox.shrink();
            return Padding(
              padding: below,
              child: RidgeButton(
                label: _embedLabel(source),
                icon: PhosphorIconsRegular.globeSimple,
                variant: RidgeButtonStyle.tonal,
                small: true,
                onPressed: () => onLink(source),
              ),
            );
          case 'ol':
            final steps = _steps(element);
            return steps == null
                ? null
                : Padding(
                    padding: below,
                    child: _Steps(steps, onLink: onLink),
                  );
          case 'table':
            final rows = _rows(element);
            return rows == null
                ? null
                : Padding(padding: below, child: _TableRows(rows));
        }
        return null;
      },
    );
  }

  /// The items of a list that says in which order to do things. Null for one
  /// that continues another, or that counts in letters.
  static List<String>? _steps(dom.Element list) {
    final items = list.children;
    if (items.length < 2 ||
        items.any((item) => item.localName != 'li') ||
        items.any((item) => item.attributes.containsKey('value')) ||
        (list.attributes['type'] ?? '1') != '1' ||
        (list.attributes['start'] ?? '1') != '1') {
      return null;
    }
    return [for (final item in items) item.innerHtml.trim()];
  }

  /// The cells of a table that is only text, the names of its columns first.
  /// Null when it holds links, pictures or cells that span others.
  static List<List<String>>? _rows(dom.Element table) {
    if (table.querySelector(
          'a, img, iframe, ul, ol, table table, [colspan], [rowspan]',
        ) !=
        null) {
      return null;
    }
    final rows = [
      for (final row in table.querySelectorAll('tr'))
        [
          for (final cell in row.children)
            cell.text.replaceAll(RegExp(r'[\s\u00a0]+'), ' ').trim(),
        ],
    ];
    if (rows.length < 2 || rows.first.length < 2) return null;
    if (rows.any((row) => row.length != rows.first.length)) return null;
    return rows;
  }
}

/// Things to do in their order, each with a number of its own.
class _Steps extends StatelessWidget {
  const _Steps(this.steps, {required this.onLink});

  final List<String> steps;
  final ValueChanged<String> onLink;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, step) in steps.indexed)
          Padding(
            padding: EdgeInsets.only(top: index == 0 ? 0 : 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  constraints: const BoxConstraints(
                    minWidth: 26,
                    minHeight: 26,
                  ),
                  padding: const EdgeInsets.all(3),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.neutralFill,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${index + 1}',
                    style: context.type.figure(14, tabular: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: PublishedText(step, onLink: onLink),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A table as rows: what it is on the left and what it costs, or when it is, on
/// the right. With more columns every row names them.
class _TableRows extends StatelessWidget {
  const _TableRows(this.rows);

  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    final names = rows.first;
    final pairs = names.length == 2;
    final line = context.rc.line.withValues(alpha: .7);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (pairs)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _pair(
              context,
              names,
              left: context.type.micro,
              right: context.type.micro,
            ),
          ),
        for (final row in rows.skip(1)) ...[
          Divider(color: line),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: pairs
                ? _pair(
                    context,
                    row,
                    left: context.type.body,
                    right: row.last.length > 14
                        ? context.type.label
                        : context.type.figure(18, tabular: true),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(row.first, style: context.type.lead),
                      for (final (index, cell) in row.indexed.skip(1))
                        if (cell.isNotEmpty)
                          Text(
                            names[index].isEmpty
                                ? cell
                                : '${names[index]}: $cell',
                            style: context.type.meta,
                          ),
                    ],
                  ),
          ),
        ],
      ],
    );
  }

  Widget _pair(
    BuildContext context,
    List<String> row, {
    required TextStyle left,
    required TextStyle right,
  }) => MergeSemantics(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(flex: 3, child: Text(row.first, style: left)),
        const SizedBox(width: RidgeSpace.m),
        Expanded(
          flex: 2,
          child: Text(row.last, textAlign: TextAlign.end, style: right),
        ),
      ],
    ),
  );
}

const _droppedAttributes = {
  'style',
  'class',
  'color',
  'bgcolor',
  'background',
  'face',
  'align',
  'valign',
  'border',
  'cellpadding',
  'cellspacing',
};

/// Removes what an author added for a different page, and the empty paragraphs
/// that stood in for spacing.
String publishedHtml(String source, {String title = ''}) {
  final body = html.parse(source).body;
  if (body == null) return '';
  for (final element in body.querySelectorAll(
    'script,style,link,meta,object,embed',
  )) {
    element.remove();
  }
  for (final element in body.querySelectorAll('*')) {
    final name = element.localName;
    element.attributes.removeWhere(
      (key, _) =>
          key.toString().toLowerCase().startsWith('on') ||
          _droppedAttributes.contains(key) ||
          (key == 'size' && name == 'font') ||
          ((key == 'width' || key == 'height') && name != 'img'),
    );
  }
  String textOf(dom.Element element) =>
      element.text.replaceAll('\u00a0', ' ').trim();

  for (final element in body.querySelectorAll('p,div,h1,h2,h3,h4,h5,h6')) {
    final text = textOf(element);
    if (text.isEmpty && element.querySelector('img,iframe,hr') == null) {
      element.remove();
      continue;
    }
    // Many UCT pages use a bold paragraph as a heading.
    final only = element.children.length == 1 ? element.children.first : null;
    if (element.localName == 'p' &&
        only != null &&
        (only.localName == 'strong' || only.localName == 'b') &&
        only.querySelector('a,br,img') == null &&
        text.length < 80 &&
        textOf(only) == text) {
      element.replaceWith(dom.Element.tag('h3')..text = text);
    }
  }
  // A phone number stays on one line.
  for (final link in body.querySelectorAll('a[href^="tel:"]')) {
    if (link.children.isEmpty) {
      link.text = textOf(link).replaceAll(RegExp(r'\s+'), '\u00a0');
    }
  }
  final first = body.children.firstOrNull;
  if (title.isNotEmpty &&
      first != null &&
      RegExp(r'^h[1-6]$').hasMatch(first.localName ?? '') &&
      textOf(first).toLowerCase() == title.trim().toLowerCase()) {
    first.remove();
  }
  return body.innerHtml.trim();
}

/// Lines of text that have not arrived yet.
class ArticleSkeleton extends StatelessWidget implements RidgeStandIn {
  const ArticleSkeleton({super.key});

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final width in const [1.0, .94, .98, .6, 0.0, .97, 1.0, .72])
          Padding(
            padding: const EdgeInsets.only(bottom: 13),
            child: width == 0
                ? const SizedBox(height: 8)
                : FractionallySizedBox(
                    widthFactor: width,
                    child: const SkeletonBlock(),
                  ),
          ),
      ],
    ),
  );
}
