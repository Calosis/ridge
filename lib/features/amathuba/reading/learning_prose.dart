import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:html/dom.dart' as dom;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../data/amathuba/course_address.dart';
import '../../../data/documents/ridge_document.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/common.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_skeleton.dart';
import '../assignments/learning_file_row.dart';
import '../learning_content.dart';
import 'lecturer_html.dart';
import 'lecturer_picture.dart';
import 'lecturer_table_view.dart';
import 'open_course_file.dart';

/// Everything a lecturer or a student wrote on Amathuba is read through this:
/// roomy paragraphs, real headings and lists, tables that fit the width, and
/// links and files on rows of their own. The text can be selected.
///
/// It has no surface of its own. Put it on a `RidgeCard` or in `RidgeReading`.
class LearningProse extends StatefulWidget {
  const LearningProse(this.html, {super.key, this.known = '', this.client});

  final String html;

  /// What stands above it already, such as the title of the page.
  final String known;

  /// Whose sign-in brings the pictures and files.
  final AmathubaClient? client;

  @override
  State<LearningProse> createState() => _LearningProseState();
}

class _LearningProseState extends State<LearningProse> {
  late String body = tidyLecturerHtml(widget.html, known: widget.known);

  AmathubaClient get client => widget.client ?? AmathubaClient.instance;

  @override
  void initState() {
    super.initState();
    client.courseFiles.hold(this);
  }

  @override
  void dispose() {
    client.courseFiles.release(this);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant LearningProse old) {
    super.didUpdateWidget(old);
    if (old.client != widget.client) {
      (old.client ?? AmathubaClient.instance).courseFiles.release(this);
      client.courseFiles.hold(this);
    }
    if (old.html != widget.html || old.known != widget.known) {
      body = tidyLecturerHtml(widget.html, known: widget.known);
    }
  }

  static String _css(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  static LecturerInk? _named(String? name) =>
      LecturerInk.values.where((ink) => ink.name == name).firstOrNull;

  static Map<String, String>? _style(dom.Element element, RidgeColors c) {
    final name = element.localName;
    final parent = element.parent?.localName;
    final last = element.nextElementSibling == null;
    final first = element.previousElementSibling == null && parent == 'body';
    final look = {
      if (_named(element.attributes[inkAttribute]) case final ink?)
        'color': _css(inkTone(c, ink)),
      if (_named(element.attributes[markAttribute]) case final ink?)
        'background-color': _css(c.washOf(inkTone(c, ink))),
    };
    final shape = switch (name) {
      'h3' => {
        'font-family': RidgeType.serif,
        'font-size': '19px',
        'font-weight': '600',
        'line-height': '1.28',
        'margin': first ? '0 0 8px 0' : '26px 0 8px 0',
      },
      'h4' => {
        'font-size': '15.5px',
        'font-weight': '600',
        'line-height': '1.35',
        'margin': first ? '0 0 4px 0' : '20px 0 4px 0',
      },
      'p' => {
        'margin': switch (parent) {
          'li' => '0 0 6px 0',
          // The quote has a margin of its own.
          'blockquote' when last => '0',
          _ => '0 0 14px 0',
        },
      },
      'ul' || 'ol' => {
        'margin': parent == 'li' ? '6px 0 0 0' : '0 0 16px 0',
        'padding-left': '22px',
      },
      'li' => {'margin': last ? '0' : '0 0 7px 0'},
      'a' => {
        'color': _css(c.link),
        'text-decoration': 'underline',
        'text-decoration-color': _css(c.link),
      },
      // Somebody else's words, in another voice: set back, and in the serif.
      'blockquote' => {
        'margin': '2px 0 16px 0',
        'padding-left': '22px',
        'font-family': RidgeType.serif,
        'line-height': '1.55',
      },
      'pre' || 'code' => {'font-size': '13.5px'},
      'hr' => {
        'margin': '20px 0',
        'border-bottom': '1px solid ${_css(c.line)}',
      },
      _ => null,
    };
    return shape == null && look.isEmpty ? null : {...?shape, ...look};
  }

  Widget _picture(PictureInText picture) {
    final shown = LecturerPicture(
      picture,
      client: client,
      onOpenLink: (url) => openLecturerLink(
        context,
        '${learningOrigin.resolve(url)}',
        client: client,
      ),
    );
    return picture.inline
        ? InlineCustomWidget(
            alignment: PlaceholderAlignment.middle,
            child: shown,
          )
        : Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Align(
              alignment: Alignment.topLeft,
              heightFactor: 1,
              child: shown,
            ),
          );
  }

  Widget _prose(String html, TextStyle style) {
    final c = context.rc;
    return HtmlWidget(
      html,
      textStyle: style,
      baseUrl: learningOrigin,
      rebuildTriggers: [c],
      onLoadingBuilder: (_, _, _) => const _Arriving(),
      customStylesBuilder: (element) => _style(element, c),
      customWidgetBuilder: (element) => switch (element.localName) {
        'img' => _picture(PictureInText.of(element)),
        'table' => Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 16),
          child: LecturerTableView(LecturerTable.of(element), rich: _prose),
        ),
        linkRowsTag => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _LinkRows(client, [
            for (final link in element.children)
              (
                link.text.trim(),
                learningOrigin.resolve(link.attributes['href'] ?? ''),
              ),
          ]),
        ),
        _ => null,
      },
      onTapUrl: (url) => openLecturerLink(context, url, client: client),
    );
  }

  @override
  Widget build(BuildContext context) =>
      RidgeWords(child: _prose(body, context.type.body.copyWith(height: 1.6)));
}

/// Holds the place of the lines of a very long text.
class _Arriving extends StatelessWidget {
  const _Arriving();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 13,
    children: [
      for (var i = 0; i < 6; i++)
        FractionallySizedBox(
          widthFactor: i % 3 == 2 ? .6 : .97,
          child: const SkeletonBlock(),
        ),
    ],
  );
}

/// Opens a web or mail address out of a text. Answers false for any other.
///
/// A file of the course opens here, with the student's own sign-in. A browser
/// would ask for that again. [label] is what the text calls it.
Future<bool> openLecturerLink(
  BuildContext context,
  String url, {
  AmathubaClient? client,
  String label = '',
}) async {
  final uri = Uri.tryParse(url);
  if (uri?.scheme != 'https' && uri?.scheme != 'mailto') return false;

  if (courseFileName(uri!, label) case final name?) {
    final api = client ?? AmathubaClient.instance;
    await openCourseFile(
      context,
      client: api,
      title: label.isEmpty || label.startsWith('http') ? name : label,
      load: () async {
        final file = await api.courseFiles.file(url);
        return RidgeDocument(
          bytes: file.bytes,
          name: name,
          contentType: file.type,
        );
      },
    );
    return true;
  }
  await openLink(context, url);
  return true;
}

/// What a file of the course is called, or null when [uri] is no such file but
/// a page or something on another site.
String? courseFileName(Uri uri, String label) {
  switch (CourseAddress('$uri').kind) {
    case CourseAddressKind.courseFile ||
        CourseAddressKind.storedFile ||
        CourseAddressKind.fileLink:
      final names = [
        if (uri.pathSegments.isNotEmpty) uri.pathSegments.last,
        ?uri.queryParameters['fileId']?.split('/').last,
        label.trim(),
      ];
      return names.where(_fileName.hasMatch).firstOrNull;
    case _:
      return null;
  }
}

final _fileName = RegExp(
  r'\.(pdf|docx?|odt|rtf|txt|xlsx?|csv|ods|pptx?|odp|zip|rar|7z|gz|tar|png|jpe?g|gif|webp|bmp|heic|java|py|c|cpp|js|r|sql|ipynb)$',
  caseSensitive: false,
);

/// Links and files that stood on lines of their own, large enough to tap and
/// saying where they lead.
class _LinkRows extends StatelessWidget {
  const _LinkRows(this.client, this.links);

  final AmathubaClient client;
  final List<(String, Uri)> links;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, (label, uri)) in links.indexed) ...[
        if (index > 0)
          Divider(indent: 48, color: context.rc.line.withValues(alpha: .7)),
        _LinkRow(client, label, uri),
      ],
    ],
  );
}

class _LinkRow extends StatelessWidget {
  const _LinkRow(this.client, this.label, this.uri);

  final AmathubaClient client;
  final String label;
  final Uri uri;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final host = uri.host.replaceFirst(RegExp(r'^www\.'), '');
    final site = host == learningOrigin.host ? 'Amathuba' : host;
    final mail = uri.scheme == 'mailto';
    final file = [
      label,
      if (uri.pathSegments.isNotEmpty) uri.pathSegments.last,
    ].where(_fileName.hasMatch).firstOrNull;
    final (icon, tone) = switch (host) {
      _ when mail => (PhosphorIconsDuotone.envelopeSimple, c.link),
      _ when file != null => switch (learningFileLook(file)) {
        (final icon, final hue) => (icon, c.paint(hue).tone),
      },
      'youtube.com' ||
      'm.youtube.com' ||
      'youtu.be' ||
      'vimeo.com' => (PhosphorIconsDuotone.playCircle, c.disa),
      'forms.office.com' ||
      'forms.cloud.microsoft' ||
      'forms.gle' => (PhosphorIconsDuotone.clipboardText, c.erica),
      _ => (PhosphorIconsDuotone.globeSimple, c.link),
    };

    // An address is no name. Its site is, and the rest can stand below it.
    final bare = label.startsWith(
      RegExp(r'(https?://|www\.)', caseSensitive: false),
    );
    final rest = '${uri.path}${uri.hasQuery ? '?${uri.query}' : ''}';
    final detail = switch (file) {
      _ when mail => label.contains('@') ? null : uri.path,
      _ when bare => rest.length > 1 ? rest : null,
      final file? => '${_fileName.firstMatch(file)![1]!.toUpperCase()} · $site',
      _ => label == site ? null : site,
    };
    return RidgePress(
      onTap: () =>
          openLecturerLink(context, '$uri', client: client, label: label),
      depth: .985,
      child: Semantics(
        link: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                RidgeGlyph(icon, color: tone, size: 34),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        bare ? site : label,
                        style: context.type.label.copyWith(color: c.link),
                      ),
                      if (detail != null)
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.type.meta,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: RidgeSpace.m),
                Icon(
                  // Course files and UCT's own pages open in Ridge.
                  courseFileName(uri, label) == null && linkLeaves(uri)
                      ? PhosphorIconsRegular.arrowUpRight
                      : PhosphorIconsRegular.caretRight,
                  size: 17,
                  color: c.ink3,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
