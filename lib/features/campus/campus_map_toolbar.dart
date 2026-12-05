import 'package:material_ui/material_ui.dart';

import '../../data/campus/uct_content.dart';
import '../../theme/ridge_theme.dart';
import 'map_overlay_morph.dart';

IconData campusCategoryIcon(String? name) {
  final text = (name ?? '').toLowerCase();
  if (text.contains('lab')) return Icons.computer_outlined;
  if (text.contains('parking')) return Icons.local_parking;
  if (text.contains('housing')) return Icons.home_outlined;
  if (text.contains('medical')) return Icons.local_hospital_outlined;
  if (text.contains('building')) return Icons.apartment;

  return Icons.tune;
}

class CampusMapToolbar extends StatelessWidget {
  const CampusMapToolbar({
    super.key,
    required this.map,
    required this.category,
    required this.compact,
    required this.tilesUnavailable,
    required this.onSearch,
    required this.onChooseCampus,
    required this.onChooseCategory,
    required this.onCompactChanged,
    required this.onRetry,
  });

  final UctMap? map;
  final CampusCategory? category;
  final bool compact;
  final bool tilesUnavailable;
  final VoidCallback onSearch;
  final VoidCallback onChooseCampus;
  final VoidCallback onChooseCategory;
  final ValueChanged<bool> onCompactChanged;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: MapOverlayMorph(
          alignment: Alignment.topCenter,
          child: compact
              ? _compactToolbar(context)
              : Column(
                  key: const ValueKey('campus-expanded-toolbar'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Material(
                      color: c.surface,
                      elevation: 3,
                      shadowColor: Colors.black26,
                      borderRadius: BorderRadius.circular(20),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          InkWell(
                            onTap: onSearch,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                15,
                                12,
                                15,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.search,
                                    color: c.primary,
                                    size: 23,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'Where do you need to go?',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w500,
                                        color: c.ink,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Condense map controls',
                                    onPressed: () => onCompactChanged(true),
                                    icon: const Icon(
                                      Icons.unfold_less,
                                      size: 20,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Map marker key',
                                    icon: const Icon(
                                      Icons.info_outline,
                                      size: 19,
                                    ),
                                    onPressed: () => _showLegend(context),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Divider(
                            height: 1,
                            indent: 16,
                            endIndent: 16,
                            color: c.line,
                          ),
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: _toolbarButton(
                                  context,
                                  label: (map?.name ?? 'Choose campus')
                                      .replaceFirst('UCT ', ''),
                                  icon: Icons.map_outlined,
                                  onTap: onChooseCampus,
                                ),
                              ),
                              Container(width: 1, height: 20, color: c.line),
                              Expanded(
                                flex: 2,
                                child: _toolbarButton(
                                  context,
                                  label: _shortCategory(category?.name),
                                  icon: campusCategoryIcon(category?.name),
                                  onTap: onChooseCategory,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (tilesUnavailable)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Material(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Map unavailable · directory still works',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: c.ink2,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: onRetry,
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _compactToolbar(BuildContext context) => ConstrainedBox(
    key: const ValueKey('campus-compact-toolbar'),
    constraints: const BoxConstraints(maxWidth: 360),
    child: Material(
      color: context.rc.surface,
      elevation: 3,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: 'Search campus places',
              child: InkWell(
                onTap: onSearch,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.search, size: 21, color: context.rc.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          (map?.name ?? 'Search campus').replaceFirst(
                            'UCT ',
                            '',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (category case final cat?) ...[
                        const SizedBox(width: 8),
                        Tooltip(
                          message: cat.name,
                          child: Icon(campusCategoryIcon(cat.name), size: 18),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Expand map controls',
            onPressed: () => onCompactChanged(false),
            icon: const Icon(Icons.unfold_more, size: 20),
          ),
          const SizedBox(width: 4),
        ],
      ),
    ),
  );

  static String _shortCategory(String? name) => switch (name) {
    null => 'All places',
    'Computer labs' => 'Labs',
    'Student Housing - Residences' => 'Residences',
    'Medical Facilities' => 'Medical',
    _ => name,
  };

  Widget _toolbarButton(
    BuildContext context, {
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
      child: Row(
        children: [
          Icon(icon, size: 17, color: context.rc.ink2),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          const Icon(Icons.keyboard_arrow_down, size: 17),
        ],
      ),
    ),
  );

  void _showLegend(BuildContext context) {
    final c = context.rc;
    final markers = [
      (Icons.apartment, c.primary, 'Buildings'),
      (Icons.computer, c.atlantic, 'Computer labs'),
      (Icons.home, c.protea, 'Residences'),
      (Icons.local_parking, c.amber, 'Parking'),
      (Icons.local_hospital, c.signal, 'Medical facilities'),
      (Icons.directions_bus, c.fynbos, 'Jammie pickup / drop-off'),
    ];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                title: Text(
                  'Map marker key',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              for (final (icon, color, label) in markers)
                ListTile(
                  leading: Icon(icon, color: color),
                  title: Text(label),
                ),
              ListTile(
                leading: Icon(Icons.location_searching, color: c.amber),
                title: const Text('Approximate shuttle area'),
                subtitle: const Text(
                  'Nearby landmark; confirm the actual boarding point.',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
