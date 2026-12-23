import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

/// Stands where a student's next class would be, and asks once.
class TodayInvitation extends StatelessWidget {
  const TodayInvitation({
    super.key,
    required this.onSignIn,
    this.ended = false,
  });

  final VoidCallback onSignIn;

  /// UCT said that the session is over.
  final bool ended;

  @override
  Widget build(BuildContext context) => RidgeSignIn.section(
    title: 'See your next class here',
    message: ended
        ? 'Sign in again to see your classes and notices.'
        : 'With your exams, notices and mail.',
    ended: ended,
    onSignIn: onSignIn,
  );
}

class TodayFindPlace extends StatelessWidget {
  const TodayFindPlace({super.key, required this.store, required this.onOpen});

  final CampusStore store;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store.content,
    builder: (context, _) => RidgeRow(
      title: 'Find a place',
      // Without UCT's map there is only its public list of buildings.
      subtitle: store.content.positions.isEmpty
          ? 'Buildings and offices'
          : 'Buildings, lecture venues and offices',
      icon: PhosphorIconsDuotone.mapPin,
      color: context.rc.protea,
      onTap: onOpen,
    ),
  );
}

class TodayServices extends StatelessWidget {
  const TodayServices({super.key, required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => RidgeRow(
    title: 'UCT services',
    subtitle: 'Libraries, fees, support and campus life',
    icon: PhosphorIconsDuotone.squaresFour,
    color: context.rc.erica,
    onTap: onOpen,
  );
}
