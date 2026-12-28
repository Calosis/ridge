import 'package:material_ui/material_ui.dart';

/// Text in which no word is ever broken in the middle. With very large text a
/// long word such as "Supplementary" can be wider than a phone, and then all of
/// it shrinks until the word is in one piece.
class WholeWords extends StatelessWidget {
  const WholeWords(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final painter = TextPainter(
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      );
      var fits = style;
      // Letters don't shrink exactly with their size, so it is measured again.
      for (var i = 0; i < 4; i++) {
        painter
          ..text = TextSpan(text: text, style: fits)
          ..layout();
        final word = painter.minIntrinsicWidth;
        if (word <= box.maxWidth) break;
        fits = fits.copyWith(
          // design: a very long word shrinks until it stays in one piece
          fontSize: fits.fontSize! * box.maxWidth / word * .99,
        );
      }
      painter.dispose();
      return Text(text, style: fits);
    },
  );
}
