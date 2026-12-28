import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

/// The way into a page that holds many answers. [line] is what is behind it
/// right now, and stays away when there is nothing true to say.
typedef HubDoor = ({
  String title,
  String? line,
  IconData icon,
  RidgeHue hue,
  VoidCallback onTap,
});

/// Doors stand next to each other where both keep a readable line.
class HubDoors extends StatelessWidget {
  const HubDoors(this.doors, {super.key});

  final List<HubDoor> doors;

  @override
  Widget build(BuildContext context) => RidgeColumns(
    minWidth: 260,
    gap: RidgeSpace.m,
    runGap: RidgeSpace.m,
    children: [for (final door in doors) _door(context, door)],
  );

  Widget _door(BuildContext context, HubDoor door) => RidgeCard(
    padding: const EdgeInsets.fromLTRB(20, 16, 18, 18),
    onTap: door.onTap,
    child: Row(
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(door.title, style: context.type.heading),
              if (door.line case final line?) ...[
                const SizedBox(height: RidgeSpace.xs),
                Text(line, style: context.type.meta),
              ],
            ],
          ),
        ),
        const SizedBox(width: RidgeSpace.m),
        RidgeGlyph(door.icon, size: 48, color: context.rc.paint(door.hue).tone),
      ],
    ),
  );
}
