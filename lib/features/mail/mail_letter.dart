import 'dart:typed_data';

import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:html/dom.dart' as dom;
import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/common.dart' show openLink;
import '../../ui/ridge_components.dart';
import 'mail_colors.dart';

/// The plain-text version of a message.
class MailPlain extends StatelessWidget {
  const MailPlain(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      text.trim().isEmpty ? const MailNoText() : RidgeProse.structured(text);
}

class MailNoText extends StatelessWidget {
  const MailNoText({super.key});

  @override
  Widget build(BuildContext context) => Text(
    'This message has no text.',
    style: context.type.body.copyWith(color: context.rc.ink2),
  );
}

/// The HTML of a [MailLetter] in Ridge's own reading type.
class MailWritten extends StatelessWidget {
  const MailWritten(this.html, this.pictures, {super.key, this.quiet = false});

  final String html;
  final Map<String, Uint8List> pictures;

  /// For what is worth having but not what the message says.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final night = context.isNight;
    final line = mailCss(c.line);
    return RidgeWords(
      child: HtmlWidget(
        html,
        // Night and day keep different colours for the same author's.
        key: ValueKey(night),
        buildAsync: false,
        enableCaching: true,
        textStyle: quiet
            ? context.type.meta.copyWith(height: 1.5)
            : context.type.body.copyWith(height: 1.62),
        onTapUrl: (url) async {
          await openLink(context, url);
          return true;
        },
        onErrorBuilder: (_, _, _) => const SizedBox.shrink(),
        customStylesBuilder: (node) {
          final color = mailColor(node.attributes['data-color']);
          final mark = mailColor(node.attributes['data-mark']);
          final link = node.localName == 'a';
          final styles = <String, String>{
            if (link)
              'color': mailCss(c.link)
            else if (color != null)
              'color': mailCss(mailReadable(color, c.surface)),
            if (link) ...{'font-weight': '600', 'text-decoration': 'none'},
            if (mark != null) 'background-color': mailCss(c.washOf(mark)),
            if (node.attributes.containsKey('data-when')) 'font-weight': '600',
            ...switch (node.localName) {
              'h1' || 'h2' => {
                'font-size': '1.3em',
                'font-weight': 'bold',
                'margin': '1em 0 0.4em',
              },
              'h3' || 'h4' || 'h5' || 'h6' => {
                'font-size': '1.1em',
                'font-weight': 'bold',
                'margin': '1em 0 0.4em',
              },
              'blockquote' => {
                'margin': '0.6em 0',
                'padding': '0 0 0 14px',
                // design: the grey line of a quoted mail, as in every mail app
                'border-left': '2px solid $line',
              },
              'ul' || 'ol' => {
                'margin': '0.4em 0 0.9em',
                'padding-inline-start': '24px',
              },
              'li' => {'margin': '0 0 0.25em'},
              'table' => {'border-spacing': '0px', 'margin': '0.4em 0'},
              'th' || 'td' when !_signature(node) => {
                'padding': '9px 14px 9px 0',
                'border-bottom': '1px solid $line',
                'vertical-align': 'top',
              },
              'th' ||
              'td' => {'padding': '0 14px 0 0', 'vertical-align': 'middle'},
              _ => const <String, String>{},
            },
          };
          return styles.isEmpty ? null : styles;
        },
        customWidgetBuilder: (node) {
          if (node.localName != 'img') return null;

          final bytes = pictures[node.attributes['src']];
          if (bytes == null) return const SizedBox.shrink();
          return _Picture(
            bytes: bytes,
            label: node.attributes['alt'],
            width: double.tryParse(node.attributes['width'] ?? ''),
          );
        },
      ),
    );
  }

  /// A table that only lines up a logo with someone's details.
  static bool _signature(dom.Element cell) {
    for (var up = cell.parent; up != null; up = up.parent) {
      if (up.localName == 'table') return up.querySelector('img') != null;
    }
    return false;
  }
}

class _Picture extends StatelessWidget {
  const _Picture({required this.bytes, this.width, this.label});

  final Uint8List bytes;
  final double? width;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final pixels = MediaQuery.devicePixelRatioOf(context);
    final widest = MediaQuery.sizeOf(context).width;
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(RidgeRadius.tag),
      // Logos are drawn in dark ink on nothing, so at night they keep a piece
      // of paper behind them.
      child: ColoredBox(
        color: context.isNight ? Colors.white : Colors.transparent,
        child: Image.memory(
          bytes,
          width: width,
          fit: BoxFit.contain,
          semanticLabel: label,
          excludeFromSemantics: label == null,
          gaplessPlayback: true,
          cacheWidth: ((width ?? widest).clamp(1, widest) * pixels).round(),
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
          frameBuilder: (context, child, frame, immediate) => AnimatedOpacity(
            opacity: frame == null ? 0 : 1,
            duration: immediate || context.reduceMotion
                ? Duration.zero
                : RidgeMotion.standard,
            child: child,
          ),
        ),
      ),
    );
  }
}
