import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'content_status.dart';
import 'service_article.dart';
import 'service_look.dart';
import 'service_navigation.dart';
import 'service_widgets.dart';

/// The service a topic belongs to. Every page of one guide shares its pigment
/// and its stretch of the ridge.
({String name, IconData icon, RidgePaint paint, String seed}) _guide(
  BuildContext context,
  CampusStore store,
  List<GuideItem> items,
) {
  final id = items.firstOrNull?.menuId ?? '';
  final feature = store.content.feature(id);
  final look = feature == null ? null : serviceLook(feature);
  return (
    name: feature == null ? 'UCT' : serviceName(feature),
    icon: look?.icon ?? PhosphorIconsDuotone.article,
    paint: context.rc.paint(look?.hue ?? RidgeColors.hueFor(id)),
    seed: id,
  );
}

/// The topics of a published guide.
class GuideMenuPage extends StatelessWidget {
  const GuideMenuPage({
    super.key,
    required this.store,
    required this.title,
    required this.items,
  });

  final CampusStore store;
  final String title;
  final List<GuideItem> items;

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: store.content, builder: _page);

  Widget _page(BuildContext context, Widget? _) {
    final guide = _guide(context, store, items);
    return ServicePanes(
      placeholder: const PanePlaceholder(title: 'Choose a topic'),
      builder: (context, split) => RidgePage(
        title: title,
        longTitle: title.length > 48,
        paint: guide.paint,
        seed: guide.seed,
        onRefresh: contentRefresh(context, store.content),
        refreshLabel: 'Checking for changes',
        children: [
          const SizedBox(height: 12),
          _Topics(store: store, items: items),
          ContentStatus(content: store.content),
        ],
      ),
    );
  }
}

/// One topic, read like an article, with the topics under it at the end.
class GuidePage extends StatelessWidget {
  const GuidePage({super.key, required this.store, required this.item});

  final CampusStore store;
  final GuideItem item;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store.content,
    builder: (context, _) {
      final guide = _guide(context, store, [item]);
      return RidgePage(
        title: item.title,
        longTitle: true,
        paint: guide.paint,
        seed: guide.seed,
        header: RidgeByline(
          name: guide.name,
          detail: 'From UCT',
          icon: guide.icon,
        ),
        children: [
          const SizedBox(height: RidgeSpace.l),
          ServiceArticle(
            item.html,
            title: item.title,
            onLink: (url) =>
                openServiceLink(context, store, url, title: item.title),
          ),
          if (item.children.isNotEmpty) ...[
            const RidgeSection('More on this'),
            _Topics(store: store, items: item.children),
          ],
          ContentStatus(content: store.content),
        ],
      );
    },
  );
}

class _Topics extends StatelessWidget {
  const _Topics({required this.store, required this.items});

  final CampusStore store;
  final List<GuideItem> items;

  @override
  Widget build(BuildContext context) => RidgeGroup(
    inset: 16,
    children: [
      for (final item in items)
        RidgeRow(
          title: item.title,
          titleLines: 4,
          selected: RidgeListDetail.selected(context) == item.id,
          value: item.html.isEmpty && item.children.length > 1
              ? '${item.children.length}'
              : null,
          external:
              item.html.isEmpty &&
              item.children.isEmpty &&
              serviceLinkLeaves(item.url),
          onTap: item.html.isEmpty && item.children.isEmpty && item.url.isEmpty
              ? null
              : () => _open(context, item),
        ),
    ],
  );

  void _open(BuildContext context, GuideItem item) {
    if (item.html.isNotEmpty) {
      RidgeListDetail.open(
        context,
        GuidePage(store: store, item: item),
        id: item.id,
      );
    } else if (item.children.isNotEmpty) {
      RidgeListDetail.open(
        context,
        GuideMenuPage(store: store, title: item.title, items: item.children),
        id: item.id,
      );
    } else {
      openServiceLink(context, store, item.url, title: item.title, id: item.id);
    }
  }
}
