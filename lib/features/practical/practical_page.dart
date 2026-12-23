import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../services/service_navigation.dart';
import '../services/service_widgets.dart';
import 'practical_topics.dart';

/// "How do I", and everything that can finish the question.
class PracticalPage extends StatelessWidget {
  const PracticalPage({super.key, required this.store});

  final CampusStore store;

  /// UCT Mobile's own guide for first-years.
  static const _welcome = '3609';

  @override
  Widget build(BuildContext context) => ServicePanes(
    placeholder: const PanePlaceholder(title: 'Choose what you want to do'),
    builder: (context, split) => ListenableBuilder(
      listenable: store.content,
      builder: (context, _) => RidgePage(
        title: 'How do I',
        subtitle: 'Answers from UCT’s own pages',
        children: [
          const SizedBox(height: RidgeSpace.s),
          RidgeColumns(
            // Two beside each other on the smallest phone too.
            minWidth: 130,
            maxColumns: 4,
            children: [
              for (final topic in _in(PracticalGroup.everyday))
                _Tile(
                  topic,
                  selected: RidgeListDetail.selected(context) == topic.id,
                  onTap: () => _open(context, topic),
                ),
            ],
          ),
          for (final group in PracticalGroup.values)
            if (group != PracticalGroup.everyday) ...[
              RidgeSection(group.title),
              RidgeGroup(
                children: [
                  for (final topic in _in(group))
                    RidgeRow(
                      title: topic.title,
                      icon: topic.icon,
                      color: context.rc.paint(topic.hue).tone,
                      selected: RidgeListDetail.selected(context) == topic.id,
                      onTap: () => _open(context, topic),
                    ),
                ],
              ),
            ],
          if (store.content.feature(_welcome) case final welcome?) ...[
            const RidgeSection('New here'),
            RidgeGroup(
              children: [
                RidgeRow(
                  title: welcome.title,
                  icon: PhosphorIconsDuotone.handWaving,
                  color: context.rc.paint(RidgeHue.disa).tone,
                  selected: RidgeListDetail.selected(context) == _welcome,
                  onTap: () =>
                      openFeature(context, store, welcome, id: _welcome),
                ),
              ],
            ),
          ],
        ],
      ),
    ),
  );

  static Iterable<PracticalTopic> _in(PracticalGroup group) =>
      practicalTopics.where((topic) => topic.group == group);

  void _open(BuildContext context, PracticalTopic topic) =>
      RidgeListDetail.open(
        context,
        practicalTopicPage(store, topic, cardRow: topic.id == 'card'),
        id: topic.id,
      );
}

/// One of the things students ask for all the time, in the colour its guide
/// opens with.
class _Tile extends StatelessWidget {
  const _Tile(this.topic, {required this.selected, required this.onTap});

  final PracticalTopic topic;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final paint = context.rc.paint(topic.hue);
    return MergeSemantics(
      child: Semantics(
        selected: selected,
        child: Container(
          constraints: const BoxConstraints(minHeight: 124),
          // Open beside the list.
          foregroundDecoration: ShapeDecoration(
            shape: ridgeShape(
              RidgeRadius.card,
              side: selected
                  ? BorderSide(color: context.rc.ink, width: 2.5)
                  : BorderSide.none,
            ),
          ),
          child: RidgeCover(
            paint: paint,
            seed: topic.id,
            padding: const EdgeInsets.symmetric(
              horizontal: RidgeSpace.m,
              vertical: RidgeSpace.l,
            ),
            onTap: onTap,
            semanticLabel: topic.title,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(topic.icon, size: 30),
                const SizedBox(height: RidgeSpace.xl),
                Text(
                  topic.title,
                  style: context.type.heading.copyWith(color: paint.onSolid),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
