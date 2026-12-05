import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import 'content_status.dart';
import 'service_navigation.dart';

class ServiceDirectoryPage extends StatelessWidget {
  const ServiceDirectoryPage({super.key, required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store.content,
    builder: (context, _) => RidgePage(
      title: 'All UCT services',
      actions: [
        IconButton(
          tooltip: store.content.gridView ? 'List view' : 'Grid view',
          icon: Icon(
            store.content.gridView ? Icons.view_list_outlined : Icons.grid_view,
          ),
          onPressed: () => store.content.setGridView(!store.content.gridView),
        ),
        IconButton(
          tooltip: 'Refresh UCT services',
          onPressed: () => store.content.refresh(force: true),
          icon: const Icon(Icons.refresh),
        ),
      ],
      children: [
        ContentStatus(content: store.content),
        const SizedBox(height: 16),
        if (store.content.features.isEmpty)
          RidgeButton(
            label: 'Open UCT services',
            onPressed: () => openLink(context, portalWebsite),
          )
        else if (store.content.gridView)
          LayoutBuilder(
            builder: (context, box) => Wrap(
              spacing: 10,
              runSpacing: 10,
              children: store.content.visibleFeatures
                  .map(
                    (f) => SizedBox(
                      width: (box.maxWidth - 10) / 2,
                      child: RidgePress(
                        onTap: () => openFeature(context, store, f),
                        child: RidgeCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    PhosphorIconsDuotone.squaresFour,
                                    color: context.rc.course(f.id),
                                  ),
                                  const Spacer(),
                                  FavoriteButton(
                                    store: store,
                                    id: 'service:${f.id}',
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                f.title,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          )
        else
          RidgeGroup(
            children: store.content.visibleFeatures
                .map(
                  (f) => RidgeRow(
                    title: f.title,
                    subtitle: 'UCT service',
                    icon: PhosphorIconsDuotone.squaresFour,
                    color: context.rc.course(f.id),
                    trailing: FavoriteButton(
                      store: store,
                      id: 'service:${f.id}',
                    ),
                    onTap: () => openFeature(context, store, f),
                  ),
                )
                .toList(),
          ),
        const RidgeSection('Personalise your services'),
        RidgeButton(
          label: 'Show, hide & reorder',
          variant: RidgeButtonStyle.tonal,
          onPressed: () =>
              ridgePush(context, PersonaliseServicesPage(store: store)),
        ),
      ],
    ),
  );
}

class PersonaliseServicesPage extends StatelessWidget {
  const PersonaliseServicesPage({super.key, required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Your services')),
    body: ListenableBuilder(
      listenable: store.content,
      builder: (context, _) {
        final content = store.content;
        final features = content.orderedFeatures;
        return ReorderableListView.builder(
          itemCount: features.length,
          onReorderItem: (a, b) {
            final order = features.map((f) => f.id).toList();
            order.insert(b, order.removeAt(a));
            content.reorder(order);
          },
          itemBuilder: (context, i) {
            final f = features[i];
            return SwitchListTile(
              key: ValueKey(f.id),
              title: Text(f.title),
              value: !content.hidden.contains(f.id),
              onChanged: f.canHide
                  ? (show) => content.setHidden(f.id, !show)
                  : null,
            );
          },
        );
      },
    ),
  );
}
