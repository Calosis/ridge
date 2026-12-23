import 'package:material_ui/material_ui.dart';

import 'tile_frame.dart';

/// Unread mail.
class MailTile extends StatelessWidget {
  const MailTile({
    super.key,
    required this.unread,
    required this.onTap,
    this.at,
  });

  final int unread;

  /// When Outlook said so, if it is a while ago.
  final String? at;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FigureTile(
    name: 'Mail',
    figure: '$unread',
    detail: ['unread', ?at].join(' '),
    onTap: onTap,
  );
}

/// Study time this week.
class StudyTile extends StatelessWidget {
  const StudyTile({super.key, required this.minutes, required this.onTap});

  final int minutes;
  final VoidCallback onTap;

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
    required this.onTap,
  });

  final String title;
  final String why;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TileFrame(
    name: 'Good to know',
    spoken: '$title. $why',
    onTap: onTap,
    child: TileWords(title, detail: why),
  );
}
