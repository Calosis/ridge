import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../data/campus/building.dart';
import '../../ui/common.dart';

class PlacesPage extends StatefulWidget {
  const PlacesPage({super.key, required this.store});

  final CampusStore store;

  @override
  State<PlacesPage> createState() => _PlacesPageState();
}

class _PlacesPageState extends State<PlacesPage> {
  String query = '';
  String? campus;

  @override
  Widget build(BuildContext context) {
    final campuses =
        widget.store.buildings.map((b) => b.campus).toSet().toList()..sort();
    final buildings = widget.store.buildings
        .where(
          (b) => b.matches(query) && (campus == null || b.campus == campus),
        )
        .toList();
    return PageBody(
      children: [
        Text(
          'A place for everything.',
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        const Text('Find buildings, departments and offices across UCT.'),
        const SizedBox(height: 24),
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Search a building, department or map grid',
          ),
          onChanged: (v) => setState(() => query = v),
        ),
        const SizedBox(height: 18),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: const Text('All campuses'),
                  selected: campus == null,
                  onSelected: (_) => setState(() => campus = null),
                ),
              ),
              ...campuses.map(
                (name) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(name),
                    selected: campus == name,
                    onSelected: (_) => setState(() => campus = name),
                  ),
                ),
              ),
            ],
          ),
        ),
        SectionTitle(
          '${buildings.length} places',
          trailing: TextButton(
            onPressed: () => openLink(context, mapsWebsite),
            child: const Text('Campus maps ↗'),
          ),
        ),
        if (buildings.isEmpty)
          const EmptyState(
            title: 'No places found',
            message: 'Try another name or choose a different campus.',
          ),
        ...buildings.map((b) => BuildingTile(building: b, store: widget.store)),
        const SizedBox(height: 12),
        const Text(
          'Directory: UCT’s published buildings, departments and offices list. Map grid references refer to the official campus maps.',
        ),
      ],
    );
  }
}

class BuildingTile extends StatelessWidget {
  const BuildingTile({super.key, required this.building, required this.store});

  final Building building;
  final CampusStore store;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: Icon(
        Icons.location_on_outlined,
        color: Theme.of(context).colorScheme.primary,
      ),
      title: Text(
        building.name,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text('${building.campus}  ·  ${building.grid}'),
      ),
      trailing: FavoriteButton(store: store, id: building.id),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    building.campus.toUpperCase(),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      letterSpacing: 1.4,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    building.name,
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 20),
                  Notice(
                    'Campus map reference: ${building.grid}\nUse the official campus map to locate the building precisely.',
                  ),
                  FilledButton.icon(
                    onPressed: () => openLink(sheetContext, mapsWebsite),
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Open official campus maps'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => openLink(
                      sheetContext,
                      Uri.https('www.google.com', '/maps/search/', {
                        'api': '1',
                        'query':
                            '${building.name}, University of Cape Town, South Africa',
                      }).toString(),
                    ),
                    icon: const Icon(Icons.directions_outlined),
                    label: const Text('Search in Google Maps'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
