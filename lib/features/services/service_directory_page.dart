import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../data/live/official_pages.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';
import 'content_status.dart';
import 'service_look.dart';
import 'service_navigation.dart';
import 'service_widgets.dart';

/// Everything UCT publishes, set like the index at the back of a book.
class ServiceDirectoryPage extends StatefulWidget {
  const ServiceDirectoryPage({super.key, required this.store});

  final CampusStore store;

  @override
  State<ServiceDirectoryPage> createState() => _ServiceDirectoryPageState();
}

class _ServiceDirectoryPageState extends State<ServiceDirectoryPage> {
  final query = TextEditingController();

  UctContent get content => widget.store.content;

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  List<UctFeature> get services {
    final words = query.text.toLowerCase().trim().split(RegExp(r'\s+'));
    final found = [
      for (final feature in content.visibleFeatures)
        if (serviceOpens(feature) &&
            words.every(
              '${serviceName(feature)} ${feature.title}'.toLowerCase().contains,
            ))
          feature,
    ];
    if (content.order.isEmpty) {
      found.sort(
        (a, b) =>
            serviceName(a)
                .toLowerCase()
                .compareTo(serviceName(b).toLowerCase()),
      );
    }
    return found;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      content,
      widget.store,
      widget.store.studentPortal,
    ]),
    builder: (context, _) {
      final found = services;
      final searching = query.text.trim().isNotEmpty;
      final hidden = content.orderedFeatures
          .where((f) => serviceOpens(f) && content.hidden.contains(f.id))
          .length;
      void arrange() =>
          ridgePush(context, PersonaliseServicesPage(store: widget.store));

      return ServicePanes(
        placeholder: const PanePlaceholder(title: 'Choose a service'),
        builder: (context, split) => RidgePage(
          title: 'All UCT services',
          onRefresh: contentRefresh(context, content),
          refreshLabel: 'Checking UCT’s services',
          actions: [
            if (content.features.isNotEmpty)
              RidgeRoundButton(
                icon: PhosphorIconsRegular.slidersHorizontal,
                label: 'Arrange services',
                onTap: arrange,
              ),
          ],
          pinnedHeight: searchHeaderHeight(context),
          pinned: content.features.isEmpty
              ? null
              : SearchHeader(
                  field: RidgeSearchField(
                    hint: 'Find a service',
                    controller: query,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
          slivers: [
            if (content.features.isEmpty)
              ServiceSliver(
                children: [
                  if (content.loading)
                    const _IndexSkeleton()
                  else if (content.needsAccount) ...[
                    ContentSignIn(
                      store: widget.store,
                      title: 'All of UCT’s services',
                      scene: DeskScene.services,
                      gives: const [
                        RidgeBenefit(
                          PhosphorIconsDuotone.magnifyingGlass,
                          'Find one by its name',
                          RidgeHue.atlantic,
                        ),
                        RidgeBenefit(
                          PhosphorIconsDuotone.phone,
                          'See who to call or write to',
                          RidgeHue.fynbos,
                        ),
                        RidgeBenefit(
                          PhosphorIconsDuotone.pushPin,
                          'Move the ones you use to the top',
                          RidgeHue.disa,
                        ),
                      ],
                      again: 'Sign in again to see UCT’s services.',
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: _website(context),
                    ),
                  ] else
                    RidgeTrouble(
                      content.trouble ?? Trouble.noAnswer,
                      what: 'the list of services',
                      onRetry: contentRefresh(context, content),
                      onOpen: () => _openWebsite(context),
                    ),
                ],
              )
            else if (found.isEmpty)
              ServiceSliver(
                children: [
                  RidgeEmpty(
                    title: searching
                        ? 'Nothing called “${query.text.trim()}”'
                        : 'Every service is hidden',
                    message: searching
                        ? 'Try one word, such as “card” or “writing”.'
                        : 'Turn on the ones you want to see here.',
                    action: searching
                        ? null
                        : RidgeButton(
                            label: 'Arrange services',
                            onPressed: arrange,
                          ),
                  ),
                ],
              )
            else if (content.gridView)
              _tiles(context, found)
            else
              _index(
                context,
                found,
                letters: !searching && content.order.isEmpty,
              ),
            if (hidden > 0)
              ServiceSliver(
                top: 14,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: RidgeButton(
                      label: hidden == 1
                          ? '1 hidden service'
                          : '$hidden hidden services',
                      variant: RidgeButtonStyle.quiet,
                      small: true,
                      onPressed: arrange,
                    ),
                  ),
                ],
              ),
            if (content.features.isNotEmpty)
              ServiceSliver(
                top: 0,
                children: [ContentStatus(content: content)],
              ),
          ],
        ),
      );
    },
  );

  void _openWebsite(BuildContext context) =>
      openLink(context, OfficialPage.uctMobile.address);

  Widget _website(BuildContext context) => RidgeButton(
    label: 'Open UCT services',
    icon: PhosphorIconsRegular.arrowUpRight,
    variant: RidgeButtonStyle.quiet,
    onPressed: () => _openWebsite(context),
  );

  Widget _index(
    BuildContext context,
    List<UctFeature> found, {
    required bool letters,
  }) {
    String letter(int i) => serviceName(found[i])[0].toUpperCase();
    return SliverPadding(
      padding: ridgeGutters(context).copyWith(top: 4),
      sliver: RidgeSliverGroup(
        inset: letters ? 56 : 50,
        itemCount: found.length,
        findChildIndex: (key) {
          final i = found.indexWhere((f) => ValueKey(f.id) == key);
          return i < 0 ? null : i;
        },
        itemBuilder: (context, i) => _IndexRow(
          key: ValueKey(found[i].id),
          store: widget.store,
          feature: found[i],
          letter: !letters
              ? null
              : i == 0 || letter(i - 1) != letter(i)
              ? letter(i)
              : '',
        ),
      ),
    );
  }

  Widget _tiles(BuildContext context, List<UctFeature> found) {
    final text = MediaQuery.textScalerOf(context).scale(13.5) * 1.38;
    final chosen = RidgeListDetail.selected(context);
    return SliverPadding(
      padding: ridgeGutters(context).copyWith(top: 10),
      sliver: RidgeSliverRoom(
        builder: (context, room) => SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: (room.width / (text > 24 ? 150 : 100))
                .floor()
                .clamp(2, 6),
            mainAxisExtent: 78 + text * 2,
            crossAxisSpacing: RidgeSpace.s,
            mainAxisSpacing: RidgeSpace.l,
          ),
          itemCount: found.length,
          itemBuilder: (context, i) {
            final feature = found[i];
            final paint = context.rc.paint(serviceLook(feature).hue);
            return RidgeEntrance(
              key: ValueKey(feature.id),
              order: i,
              child: RidgePress(
                onTap: () =>
                    openFeature(context, widget.store, feature, id: feature.id),
                onLongPress: () async {
                  final id = 'service:${feature.id}';
                  await widget.store.toggleFavorite(id);
                  if (!context.mounted) return;
                  showRidgeToast(
                    context,
                    widget.store.isFavorite(id)
                        ? '${serviceName(feature)} saved'
                        : '${serviceName(feature)} removed from saved',
                  );
                },
                child: Column(
                  children: [
                    RidgeGlyph(
                      serviceLook(feature).icon,
                      color: paint.tone,
                      solid: feature.id == chosen ? paint : null,
                      size: 58,
                    ),
                    const SizedBox(height: 9),
                    Text(
                      serviceName(feature),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: context.type.meta.copyWith(
                        color: context.rc.ink,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _IndexRow extends StatelessWidget {
  const _IndexRow({
    super.key,
    required this.store,
    required this.feature,
    required this.letter,
  });

  final CampusStore store;
  final UctFeature feature;

  /// The index letter, empty when the row above has the same one, or null for
  /// a list that is not alphabetical.
  final String? letter;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final id = 'service:${feature.id}';
    final leaves = featureLeaves(store.content, feature);
    final look = serviceLook(feature);
    final locked =
        serviceNeedsAccount(feature) &&
        switch (store.studentPortal.session) {
          StudentSession.visitor || StudentSession.ended => true,
          StudentSession.active || StudentSession.unconfirmed => false,
        };
    final chosen = RidgeListDetail.selected(context) == feature.id;
    final row = Row(
      children: [
        Expanded(
          child: Semantics(
            container: true,
            selected: chosen ? true : null,
            child: RidgePress(
              onTap: () => openFeature(context, store, feature, id: feature.id),
              depth: .985,
              child: Container(
                constraints: const BoxConstraints(minHeight: 54),
                alignment: AlignmentDirectional.centerStart,
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    RidgeGlyph(
                      look.icon,
                      size: 32,
                      color: c.paint(look.hue).tone,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: RidgeSpace.m,
                        children: [
                          Text.rich(
                            TextSpan(
                              text: serviceName(feature),
                              children: [
                                if (leaves) ...[
                                  // Keeps the mark on the line of the last word.
                                  const TextSpan(text: '\u00a0'),
                                  WidgetSpan(
                                    alignment: PlaceholderAlignment.middle,
                                    child: Padding(
                                      padding: const EdgeInsets.only(left: 2),
                                      child: Icon(
                                        PhosphorIconsBold.arrowUpRight,
                                        size: 13,
                                        color: c.ink3,
                                        semanticLabel: 'opens outside Ridge',
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            style: context.type.lead.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (locked)
                            Text(
                              'UCT account',
                              semanticsLabel: 'needs a UCT account',
                              style: context.type.meta,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Transform.translate(
          offset: const Offset(10, 0),
          child: SaveButton(
            saved: store.isFavorite(id),
            onTap: () => store.toggleFavorite(id),
          ),
        ),
      ],
    );
    final letter = this.letter;
    return ChosenRow(
      chosen: chosen,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: letter == null
            ? row
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 40,
                    child: letter.isEmpty
                        ? null
                        : Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: ExcludeSemantics(
                              child: MediaQuery.withClampedTextScaling(
                                maxScaleFactor: 1.2,
                                child: Text(
                                  letter,
                                  style: RidgeType.figure(24, color: c.link),
                                ),
                              ),
                            ),
                          ),
                  ),
                  Expanded(child: row),
                ],
              ),
      ),
    );
  }
}

class _IndexSkeleton extends StatelessWidget implements RidgeStandIn {
  const _IndexSkeleton();

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: RidgeSkeleton(
      child: Column(
        children: [
          for (final width in const [.5, .34, .62, .4, .55, .3, .48, .6, .36])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Row(
                children: [
                  const SkeletonBlock(width: 18, height: 18),
                  const SizedBox(width: 26),
                  Expanded(
                    child: FractionallySizedBox(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: width,
                      child: const SkeletonBlock(height: 15),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

/// What the directory shows, and in which order.
class PersonaliseServicesPage extends StatelessWidget {
  const PersonaliseServicesPage({super.key, required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store.content,
    builder: (context, _) {
      final content = store.content;
      final features = [
        for (final feature in content.orderedFeatures)
          if (serviceOpens(feature)) feature,
      ];
      final sorted = content.order.isEmpty;
      if (sorted) {
        features.sort(
          (a, b) =>
              serviceName(a)
                  .toLowerCase()
                  .compareTo(serviceName(b).toLowerCase()),
        );
      }
      return RidgePage(
        title: 'Arrange services',
        subtitle: 'Drag to reorder. Switch off what you never use.',
        slivers: [
          ServiceSliver(
            children: [
              RidgeSegment<bool>(
                value: content.gridView,
                values: const {false: 'List', true: 'Tiles'},
                onChanged: content.setGridView,
              ),
              RidgeSection(
                sorted ? 'A to Z' : 'Your order',
                action: sorted ? null : 'Back to A to Z',
                onAction: () => content.reorder([]),
              ),
            ],
          ),
          SliverPadding(
            padding: ridgeGutters(context),
            sliver: DecoratedSliver(
              decoration: ShapeDecoration(
                color: context.rc.surface,
                shape: ridgeShape(RidgeRadius.card),
              ),
              sliver: SliverReorderableList(
                itemCount: features.length,
                onReorderItem: (from, to) {
                  final order = [for (final feature in features) feature.id];
                  order.insert(to, order.removeAt(from));
                  content.reorder(order);
                },
                proxyDecorator: (child, _, _) => Material(
                  color: context.rc.raised,
                  shape: ridgeShape(RidgeRadius.control),
                  child: child,
                ),
                itemBuilder: (context, i) {
                  final feature = features[i];
                  final shown = !content.hidden.contains(feature.id);
                  return _ArrangeRow(
                    key: ValueKey(feature.id),
                    index: i,
                    name: serviceName(feature),
                    shown: shown,
                    onChanged: feature.canHide
                        ? (show) => content.setHidden(feature.id, !show)
                        : null,
                  );
                },
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _ArrangeRow extends StatelessWidget {
  const _ArrangeRow({
    super.key,
    required this.index,
    required this.name,
    required this.shown,
    required this.onChanged,
  });

  final int index;
  final String name;
  final bool shown;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: index == 0
            ? null
            : Border(top: BorderSide(color: c.line.withValues(alpha: .7))),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            ReorderableDragStartListener(
              index: index,
              child: SizedBox(
                width: 44,
                height: 58,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Icon(
                    PhosphorIconsBold.dotsSixVertical,
                    size: 20,
                    color: c.ink3,
                  ),
                ),
              ),
            ),
            Expanded(
              child: MergeSemantics(
                child: RidgePress(
                  onTap: onChanged == null ? null : () => onChanged!(!shown),
                  depth: .985,
                  child: Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: AnimatedDefaultTextStyle(
                            duration: context.motion(RidgeMotion.quick),
                            style: context.type.lead.copyWith(
                              fontWeight: FontWeight.w500,
                              color: shown ? c.ink : c.ink3,
                            ),
                            child: Text(name),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      if (onChanged == null)
                        Text('Always shown', style: context.type.meta)
                      else
                        Switch(value: shown, onChanged: onChanged),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
