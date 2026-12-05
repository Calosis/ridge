import 'package:material_ui/material_ui.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../data/services/uct_products.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import 'service_pages.dart';

class FinancialAidPage extends StatefulWidget {
  const FinancialAidPage({
    super.key,
    required this.store,
    this.productId = '28023',
    this.initialEntry,
  });

  final CampusStore store;
  final String productId;
  final String? initialEntry;

  @override
  State<FinancialAidPage> createState() => _FinancialAidPageState();
}

class _FinancialAidPageState extends State<FinancialAidPage> {
  String query = '';
  String category = 'All';
  late String? expanded = widget.initialEntry;
  bool saved = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.store.content.refresh(force: true);
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.store.content, widget.store]),
    builder: (context, _) {
      final product = object(
        object(widget.store.content.config['productContent'])[widget.productId],
      );
      final all = FaqEntry.parse(product), c = context.rc;
      final entries = all
          .where(
            (e) =>
                (category == 'All' || e.category == category) &&
                (!saved ||
                    widget.store.isFavorite(
                      'faq:${widget.productId}:${e.id}',
                    )) &&
                '${e.title} ${e.description}'.toLowerCase().contains(
                  query.toLowerCase(),
                ),
          )
          .toList();
      return RidgePage(
        title: 'Financial aid',
        subtitle: 'Answers from UCT',
        actions: [
          IconButton(
            tooltip: 'Refresh financial aid answers',
            onPressed: () => widget.store.content.refresh(force: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
        children: [
          TextField(
            onChanged: (v) => setState(() => query = v),
            decoration: const InputDecoration(
              hintText: 'Search questions and answers',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 16),
          RidgeSegment(
            value: saved,
            values: const {false: 'All answers', true: 'Saved'},
            onChanged: (v) => setState(() => saved = v),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final name in {'All', ...all.map((e) => e.category)})
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: RidgeChip(
                      name,
                      selected: category == name,
                      onSelected: () => setState(() => category = name),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (all.isEmpty)
            const RidgeEmpty(
              title: 'Answers haven’t loaded yet.',
              message:
                  'Refresh to retrieve UCT’s latest financial aid information.',
            ),
          if (all.isNotEmpty && entries.isEmpty)
            const RidgeEmpty(
              title: 'No matching answers.',
              message: 'Try another search or category.',
            ),
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: RidgeEntrance(
                child: RidgeCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.category,
                        style: RidgeType.mono(size: 10, color: c.kelp),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              button: true,
                              expanded: expanded == e.id,
                              child: RidgePress(
                                onTap: () => setState(
                                  () =>
                                      expanded = expanded == e.id ? null : e.id,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    e.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          FavoriteButton(
                            store: widget.store,
                            id: 'faq:${widget.productId}:${e.id}',
                          ),
                          IconButton(
                            tooltip: expanded == e.id
                                ? 'Collapse answer'
                                : 'Read answer',
                            onPressed: () => setState(
                              () => expanded = expanded == e.id ? null : e.id,
                            ),
                            icon: Icon(
                              expanded == e.id
                                  ? Icons.keyboard_arrow_up
                                  : Icons.keyboard_arrow_down,
                            ),
                          ),
                        ],
                      ),
                      AnimatedSize(
                        duration: context.reduceMotion
                            ? Duration.zero
                            : RidgeMotion.standard,
                        curve: RidgeMotion.enter,
                        alignment: Alignment.topCenter,
                        child: expanded == e.id
                            ? Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    HtmlWidget(
                                      e.description,
                                      textStyle: TextStyle(
                                        color: c.ink2,
                                        fontSize: 14,
                                        height: 1.6,
                                      ),
                                      onTapUrl: (url) async {
                                        await openServiceLink(
                                          context,
                                          widget.store,
                                          url,
                                          title: e.title,
                                        );
                                        return true;
                                      },
                                    ),
                                    for (final link in links(e))
                                      TextButton.icon(
                                        onPressed: () => openServiceLink(
                                          context,
                                          widget.store,
                                          link,
                                          title: e.title,
                                        ),
                                        icon: const Icon(
                                          PhosphorIconsRegular.arrowUpRight,
                                          size: 16,
                                        ),
                                        label: Text(
                                          Uri.tryParse(link)?.host ??
                                              'Related information',
                                        ),
                                      ),
                                  ],
                                ),
                              )
                            : const SizedBox(width: double.infinity),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 16),
          ContentStatus(content: widget.store.content),
        ],
      );
    },
  );

  Set<String> links(FaqEntry e) {
    final found = RegExp(r'(?:https?://|www\.)[^\s<>"\)]+')
        .allMatches(e.description)
        .map((m) => m[0]!.replaceFirst(RegExp(r'[.,;]+$'), ''));
    return {
          ...found.map((u) => u.startsWith('www.') ? 'https://$u' : u),
          if (e.url.startsWith('https:')) e.url,
        }
        .where((u) => Uri.tryParse(u)?.host.toLowerCase() != 'mydomain.com')
        .toSet();
  }
}
