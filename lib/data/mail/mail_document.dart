import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

export 'mail_image_data.dart';

String normaliseContentId(String value) {
  var id = value.trim();
  if (id.toLowerCase().startsWith('cid:')) id = id.substring(4);
  try {
    id = Uri.decodeComponent(id);
  } on FormatException {
    /* Keep literal IDs. */
  }
  return id.replaceAll(RegExp(r'^<|>$'), '');
}

class RenderedMail {
  const RenderedMail(this.document, this.missingImages);

  final String document;
  final int missingImages;
}

final _cssUrl = RegExp(
  r'''url\(\s*["']?([^\)"']+)["']?\s*\)''',
  caseSensitive: false,
);

bool _imageData(String value) =>
    RegExp(
      r'^data:image/(png|jpeg|jpg|gif|webp|bmp|avif|x-icon|vnd.microsoft.icon);base64,[a-zA-Z0-9+/=\s]+$',
      caseSensitive: false,
    ).hasMatch(value) &&
    value.length < 12 * 1024 * 1024;

Future<RenderedMail> renderMailHtml(
  String source, {
  required Future<String?> Function(String) loadImage,
  Map<String, String> inlineImages = const {},
}) =>
    prepareMailHtml(source)
        .render(loadImage: loadImage, inlineImages: inlineImages);

/// Collects image references and removes active elements once per message.
PreparedMail prepareMailHtml(String source) {
  // Word signatures often hide their browser fallback in !vml comments.
  source = source.replaceAllMapped(
    RegExp(r'<!--\[if\s+!vml\]>([\s\S]*?)<!\[endif\]-->', caseSensitive: false),
    (m) => m[1]!,
  );
  final document = html.parse(source);
  for (final vml in document.querySelectorAll('v\\:imagedata')) {
    final src = vml.attributes['src'];
    if (src != null) {
      final image = html.parseFragment('<img>').children.single;
      image.attributes['src'] = src;
      final shape = vml.parent;
      if (shape?.attributes['style'] != null) {
        image.attributes['style'] = shape!.attributes['style']!;
      }
      vml.replaceWith(image);
    }
  }
  for (final node in document.querySelectorAll(
    'script,iframe,frame,frameset,object,embed,applet,form,input,button,textarea,select,meta,base,link,svg,math,audio,video,source,track',
  )) {
    node.remove();
  }
  final references = <String>{};
  for (final node in document.querySelectorAll('*')) {
    for (final name in node.attributes.keys.toList()) {
      final key = name.toString().toLowerCase();
      if (key.startsWith('on') ||
          !{
            'style',
            'class',
            'id',
            'title',
            'alt',
            'width',
            'height',
            'align',
            'valign',
            'border',
            'cellpadding',
            'cellspacing',
            'colspan',
            'rowspan',
            'bgcolor',
            'color',
            'face',
            'size',
            'dir',
            'lang',
            'href',
            'src',
            'background',
          }.contains(key)) {
        node.attributes.remove(name);
      }
    }
    final href = node.attributes['href'];
    if (href != null) {
      final uri = Uri.tryParse(href);
      if (uri == null ||
          !{'https', 'http', 'mailto', 'tel'}.contains(uri.scheme)) {
        node.attributes.remove('href');
      }
    }
    for (final attr in ['src', 'background']) {
      final value = node.attributes[attr];
      if (value != null) references.add(value);
    }
    if (node.localName != 'img') node.attributes.remove('src');
    final style = node.attributes['style'];
    if (style != null) {
      references.addAll(_cssUrl.allMatches(style).map((m) => m[1]!.trim()));
    }
  }
  for (final style in document.querySelectorAll('style')) {
    references.addAll(_cssUrl.allMatches(style.text).map((m) => m[1]!.trim()));
  }
  return PreparedMail._(document, references.toList());
}

class PreparedMail {
  PreparedMail._(this._document, this._references);

  final dom.Document _document;
  final List<String> _references;

  bool get hasImages => _references.isNotEmpty;

  bool get hasInlineImages => _references.any(_isContentId);

  static bool _isContentId(String reference) =>
      reference.toLowerCase().startsWith('cid:');

  Future<RenderedMail> render({
    Future<String?> Function(String)? loadImage,
    Map<String, String> inlineImages = const {},
  }) async {
    String? cidImage(String ref) {
      final id = normaliseContentId(ref);
      if (inlineImages.containsKey(id)) return inlineImages[id];

      final exact = inlineImages.entries
          .where((e) => e.key.toLowerCase() == id.toLowerCase())
          .map((e) => e.value)
          .toSet();
      if (exact.length == 1) return exact.single;

      final filename = id.split('@').first.toLowerCase();
      final matches = inlineImages.entries
          .where((e) => e.key.split('@').first.toLowerCase() == filename)
          .map((e) => e.value)
          .toSet();
      return matches.length == 1 ? matches.single : null;
    }

    final resolved = <String, String>{};
    var missing = 0, total = 0;
    final refs = _references;
    for (var start = 0; start < refs.length; start += 4) {
      final batch = refs.skip(start).take(4).toList();
      final values = await Future.wait(
        batch.map((ref) async {
          if (_isContentId(ref)) {
            return cidImage(ref);
          }
          if (_imageData(ref)) return ref;
          if (start >= 100 || total >= 40 * 1024 * 1024) return null;
          try {
            return await loadImage?.call(ref);
          } catch (_) {
            return null;
          }
        }),
      );
      for (var index = 0; index < batch.length; index++) {
        final data = values[index];
        if (data != null &&
            _imageData(data) &&
            total + data.length <= 40 * 1024 * 1024) {
          resolved[batch[index]] = data;
          total += data.length;
        } else {
          missing++;
        }
      }
    }
    String css(String value) => value
        .replaceAll(RegExp(r'@import\s+[^;]+;?', caseSensitive: false), '')
        .replaceAllMapped(
          _cssUrl,
          (m) => 'url("${resolved[m[1]!.trim()] ?? ''}")',
        );
    final document = _document.clone(true);
    for (final node in document.querySelectorAll('*')) {
      for (final attr in ['src', 'background']) {
        final value = node.attributes[attr];
        if (value != null) {
          if (resolved.containsKey(value)) {
            node.attributes[attr] = resolved[value]!;
          } else {
            node.attributes.remove(attr);
          }
        }
      }
      final style = node.attributes['style'];
      if (style != null) node.attributes['style'] = css(style);
    }
    final styles = document
        .querySelectorAll('style')
        .map((s) => css(s.text))
        .join('\n');
    for (final style in document.querySelectorAll('style')) {
      style.remove();
    }
    return RenderedMail(
      '''<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta name="referrer" content="no-referrer"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'; font-src 'none'; script-src 'none'; frame-src 'none'; object-src 'none'; connect-src 'none'; form-action 'none'; base-uri 'none'"><style>html{background:#fff;color:#222;color-scheme:light}body{margin:16px;font:16px/1.5 sans-serif;overflow-wrap:break-word}img{max-width:100%;height:auto}pre{white-space:pre-wrap}a{color:#005ea8}table{max-width:100%}$styles
html,body{height:auto!important;max-height:none!important;overflow-y:visible!important;position:static!important}
body{min-height:0!important}img{max-width:100%!important}
</style></head><body>${document.body?.innerHtml ?? ''}</body></html>''',
      missing,
    );
  }
}
