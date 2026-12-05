import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../ui/common.dart';
import '../../ui/ridge_navigation.dart';
import '../campus/live_campus_page.dart';
import '../campus/places_page.dart';
import '../services/service_pages.dart';
import '../shuttles/shuttles_page.dart';

class SavedPage extends StatelessWidget {
  const SavedPage({super.key, required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([store, store.content]),
    builder: (context, _) {
      final routes = store.routes
          .where((r) => store.isFavorite(r.favoriteId))
          .toList();
      final buildings = store.buildings
          .where((b) => store.isFavorite(b.id))
          .toList();
      final services = store.content.features
          .where((f) => store.isFavorite('service:${f.id}'))
          .toList();
      final positions = store.content.positions.values
          .where((p) => store.isFavorite('position:${p.id}'))
          .toList();
      return PageBody(
        children: [
          Text(
            'Your regulars, right here.',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          const Text(
            'Saved on this device. Online services need a connection.',
          ),
          if (routes.isEmpty &&
              buildings.isEmpty &&
              services.isEmpty &&
              positions.isEmpty)
            const EmptyState(
              title: 'Start your collection',
              message: 'Tap the bookmark beside a shuttle route or campus place to find it here.',
              icon: Icons.bookmarks_outlined,
            ),
          if (services.isNotEmpty) ...[
            const SectionTitle('UCT services'),
            ...services.map(
              (f) => Card(
                child: ListTile(
                  title: Text(f.title),
                  trailing: FavoriteButton(store: store, id: 'service:${f.id}'),
                  onTap: () => openFeature(context, store, f),
                ),
              ),
            ),
          ],
          if (positions.isNotEmpty) ...[
            const SectionTitle('Mapped places'),
            ...positions.map(
              (p) => Card(
                child: ListTile(
                  title: Text(p.name),
                  trailing: FavoriteButton(
                    store: store,
                    id: 'position:${p.id}',
                  ),
                  onTap: () => ridgePush(
                    context,
                    Scaffold(
                      appBar: AppBar(title: Text(p.name)),
                      body: LiveCampusPage(store: store, initialPosition: p.id),
                    ),
                  ),
                ),
              ),
            ),
          ],
          if (routes.isNotEmpty) ...[
            const SectionTitle('Shuttle routes'),
            ...routes.map((r) => RouteTile(route: r, store: store)),
          ],
          if (buildings.isNotEmpty) ...[
            const SectionTitle('Campus places'),
            ...buildings.map((b) => BuildingTile(building: b, store: store)),
          ],
        ],
      );
    },
  );
}
