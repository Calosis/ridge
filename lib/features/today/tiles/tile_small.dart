import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import 'tile_frame.dart';

/// Unread mail.
class MailTile extends StatelessWidget {
  const MailTile({
    super.key,
    required this.unread,
    required this.onTap,
    this.at,
    this.half = false,
  });

  final int unread;

  /// When Outlook said so, if it is a while ago.
  final String? at;
  final VoidCallback onTap;
  final bool half;

  @override
  Widget build(BuildContext context) => FigureTile(
    name: 'Mail',
    figure: '$unread',
    detail: ['unread', ?at].join(' '),
    picture: RidgeGlyph(
      PhosphorIconsDuotone.envelopeSimple,
      size: SmallTile.glyph,
      color: context.rc.link,
    ),
    half: half,
    onTap: onTap,
  );
}

/// Study time this week.
class StudyTile extends StatelessWidget {
  const StudyTile({
    super.key,
    required this.minutes,
    required this.onTap,
    this.half = false,
  });

  final int minutes;
  final VoidCallback onTap;
  final bool half;

  @override
  Widget build(BuildContext context) {
    final hours = minutes ~/ 60, rest = minutes % 60;
    return FigureTile(
      name: 'Study time',
      figure: [
        if (hours > 0) '$hours hr',
        if (rest > 0 || hours == 0) '$rest min',
      ].join(' '),
      detail: 'this week',
      picture: RidgeGlyph(
        PhosphorIconsDuotone.timer,
        size: SmallTile.glyph,
        color: context.rc.erica,
      ),
      half: half,
      onTap: onTap,
    );
  }
}

/// Something this part of the year asks for.
class GuideTile extends StatelessWidget {
  const GuideTile({
    super.key,
    required this.title,
    required this.why,
    required this.icon,
    required this.hue,
    required this.onTap,
  });

  final String title;
  final String why;

  /// Those of the guide it leads to.
  final IconData icon;
  final RidgeHue hue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SmallTile(
    name: 'Good to know',
    spoken: '$title. $why',
    picture: RidgeGlyph(
      icon,
      size: SmallTile.glyph,
      color: context.rc.paint(hue).tone,
    ),
    onTap: onTap,
    child: TileWords(title, detail: why),
  );
}
