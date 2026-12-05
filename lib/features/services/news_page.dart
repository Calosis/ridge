import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import 'service_navigation.dart';

class NewsPage extends StatefulWidget {
  const NewsPage({super.key, required this.store, required this.feature});

  final CampusStore store;
  final UctFeature feature;

  @override
  State<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends State<NewsPage> {
  late Future<List<({String title, String url, String description})>> data =
      widget.store.studentPortal.news(
        widget.feature.feeds.first.url,
        menuCode: widget.feature.id,
      );

  @override
  Widget build(BuildContext context) => RidgePage(
    title: 'From UCT',
    children: [
      FutureBuilder(
        future: data,
        builder: (context, s) {
          if (s.hasError) {
            return RidgeNote(
              'News didn’t load.',
              action: 'Retry',
              onAction: () => setState(
                () => data = widget.store.studentPortal.news(
                  widget.feature.feeds.first.url,
                  menuCode: widget.feature.id,
                ),
              ),
            );
          }
          if (!s.hasData) return const Center(child: RidgeLoader());
          return RidgeGroup(
            children: s.data!
                .map(
                  (n) => RidgeRow(
                    title: n.title,
                    subtitle: n.description,
                    icon: PhosphorIconsDuotone.newspaper,
                    color: context.rc.atlantic,
                    onTap: () => openServiceLink(
                      context,
                      widget.store,
                      n.url,
                      title: n.title,
                    ),
                  ),
                )
                .toList(),
          );
        },
      ),
    ],
  );
}
