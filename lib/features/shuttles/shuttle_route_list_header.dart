import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../ui/ridge_components.dart';

/// The heading over the routes. Its search opens in place and filters the list
/// under it by route number, name or any stop on the way.
class ShuttleRouteListHeader extends StatelessWidget {
  const ShuttleRouteListHeader({
    super.key,
    required this.title,
    required this.search,
    required this.searching,
    required this.onSearch,
    required this.onToggle,
  });

  final String title;
  final TextEditingController search;
  final bool searching;
  final ValueChanged<String> onSearch;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RidgeSection(
        title,
        trailing: RidgeRoundButton(
          icon: searching
              ? PhosphorIconsRegular.x
              : PhosphorIconsRegular.magnifyingGlass,
          label: searching ? 'Close search' : 'Search routes and stops',
          onTap: onToggle,
        ),
      ),
      RidgeResize(
        child: searching
            ? Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 12),
                child: RidgeSearchField(
                  hint: 'Route or stop',
                  controller: search,
                  autofocus: true,
                  onChanged: onSearch,
                ),
              )
            : const SizedBox(width: double.infinity, height: 6),
      ),
    ],
  );
}
