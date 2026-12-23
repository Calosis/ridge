import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/campus/uct_content.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'campus_kind.dart';

List<BoxShadow> _lift(BuildContext context) => [
  BoxShadow(
    color: context.rc.shadow,
    blurRadius: 14,
    offset: const Offset(0, 4),
  ),
];

/// The one search field of the Campus tab. It never moves: results open in the
/// sheet under it, and [onBack] slides in beside it when there is a way back.
class CampusSearchBar extends StatelessWidget {
  const CampusSearchBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    this.hint = 'Where do you need to go?',
    this.onBack,
    this.backLabel = 'Back',
    this.floating = true,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final String hint;
  final VoidCallback? onBack;
  final String backLabel;

  /// Over the map, rather than on the panel beside it.
  final bool floating;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      RidgeResize(
        curve: RidgeMotion.enter,
        alignment: Alignment.centerRight,
        clipBehavior: Clip.none,
        child: onBack == null
            ? const SizedBox(height: 48)
            : Padding(
                padding: const EdgeInsets.only(right: RidgeSpace.s),
                child: RidgeRoundButton(
                  icon: PhosphorIconsRegular.arrowLeft,
                  label: backLabel,
                  size: 48,
                  floating: floating,
                  background: floating ? null : context.rc.neutralFill,
                  onTap: onBack,
                ),
              ),
      ),
      Expanded(
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: ridgeShape(RidgeRadius.control),
            shadows: floating ? _lift(context) : null,
          ),
          child: RidgeSearchField(
            hint: hint,
            controller: controller,
            focusNode: focusNode,
            color: floating ? context.rc.raised : context.rc.neutralFill,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
          ),
        ),
      ),
    ],
  );
}

/// Which campus and what kind of place, in one strip. The marks are the ones
/// on the map, so the filters are also its key.
class CampusFilterStrip extends StatefulWidget {
  const CampusFilterStrip({
    super.key,
    required this.map,
    required this.category,
    required this.stops,
    required this.onChooseCampus,
    required this.onCategory,
    required this.onStops,
    this.showStops = false,
    this.padding = const EdgeInsets.symmetric(horizontal: RidgeSpace.gutter),
  });

  final UctMap map;
  final String? category;

  /// Whether only Jammie stops are shown.
  final bool stops;

  /// Off when no stop locations are published.
  final bool showStops;
  final EdgeInsets padding;
  final VoidCallback onChooseCampus;
  final ValueChanged<CampusCategory?> onCategory;
  final ValueChanged<bool> onStops;

  @override
  State<CampusFilterStrip> createState() => _CampusFilterStripState();
}

class _CampusFilterStripState extends State<CampusFilterStrip> {
  final strip = ScrollController();
  Size? _window;

  /// By place in the strip, with the stops last.
  final _chips = <int, GlobalKey>{};

  UctMap get map => widget.map;

  int get _chosen => widget.stops
      ? map.categories.length
      : map.categories.indexWhere((c) => c.id == widget.category);

  GlobalKey _key(int index) => _chips.putIfAbsent(index, GlobalKey.new);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final window = MediaQuery.sizeOf(context);
    if (window == _window) return;

    _window = window;
    _reveal(jump: true);
  }

  @override
  void didUpdateWidget(CampusFilterStrip old) {
    super.didUpdateWidget(old);
    if (widget.category != old.category ||
        widget.stops != old.stops ||
        widget.map.id != old.map.id) {
      _reveal();
    }
  }

  @override
  void dispose() {
    strip.dispose();
    super.dispose();
  }

  /// The filter that is on is always in view, also when the page opened with
  /// it or the device was turned. Taking it off brings back the start.
  void _reveal({bool jump = false}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !strip.hasClients) return;

        final position = strip.position;
        final chip = _chips[_chosen]?.currentContext?.findRenderObject();
        final target = chip == null
            ? position.minScrollExtent
            : RenderAbstractViewport.of(chip)
                  .getOffsetToReveal(chip, .5)
                  .offset
                  .clamp(position.minScrollExtent, position.maxScrollExtent);
        if (jump || context.reduceMotion) {
          position.jumpTo(target);
        } else {
          position.animateTo(
            target,
            duration: RidgeMotion.standard,
            curve: RidgeMotion.curve,
          );
        }
      });

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    controller: strip,
    scrollDirection: Axis.horizontal,
    clipBehavior: Clip.none,
    padding: widget.padding,
    child: Row(
      spacing: RidgeSpace.s,
      children: [
        _FloatingChip(
          label: shortCampusName(map.name),
          semantics: 'Campus, ${shortCampusName(map.name)}',
          trailing: PhosphorIconsBold.caretDown,
          onTap: widget.onChooseCampus,
        ),
        for (final (index, item) in map.categories.indexed)
          // The stops have one filter for every campus, at the end.
          if (item.positionIds.isNotEmpty &&
              !(widget.showStops &&
                  !item.live &&
                  CampusKind.of(item.name) == CampusKind.stop))
            _FloatingChip(
              key: _key(index),
              label: shortCategoryName(item.name),
              semantics:
                  '${shortCategoryName(item.name)}, ${item.positionIds.length} places',
              kind: CampusKind.of(item.name),
              selected: widget.category == item.id,
              onTap: () =>
                  widget.onCategory(widget.category == item.id ? null : item),
            ),
        if (widget.showStops)
          _FloatingChip(
            key: _key(map.categories.length),
            label: 'Jammie stops',
            semantics: 'Jammie stops',
            kind: CampusKind.stop,
            selected: widget.stops,
            onTap: () => widget.onStops(!widget.stops),
          ),
      ],
    ),
  );
}

class _FloatingChip extends StatelessWidget {
  const _FloatingChip({
    super.key,
    required this.label,
    required this.semantics,
    required this.onTap,
    this.kind,
    this.trailing,
    this.selected = false,
  });

  final String label;
  final String semantics;
  final CampusKind? kind;
  final IconData? trailing;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final ink = selected ? c.onPrimary : c.ink;
    final end = selected ? PhosphorIconsBold.x : trailing;
    return Semantics(
      container: true,
      selected: selected,
      child: RidgePress(
        label: semantics,
        haptic: true,
        focusRadius: 20,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: AnimatedContainer(
            duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
            curve: RidgeMotion.curve,
            constraints: const BoxConstraints(minHeight: 38),
            padding: EdgeInsets.fromLTRB(
              kind == null ? 14 : 7,
              6,
              end == null ? 14 : 11,
              6,
            ),
            decoration: ShapeDecoration(
              color: selected ? c.primary : c.raised,
              shape: const StadiumBorder(),
              shadows: _lift(context),
            ),
            child: Row(
              children: [
                if (kind case final kind?) ...[
                  KindMark(kind, size: 24),
                  const SizedBox(width: 7),
                ],
                Text(label, style: context.type.label.copyWith(color: ink)),
                RidgeResize(
                  duration: RidgeMotion.quick,
                  alignment: Alignment.center,
                  child: end == null
                      ? const SizedBox()
                      : Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Icon(
                            end,
                            size: 12,
                            color: selected ? c.onPrimary : c.ink2,
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The map could not load, but everything that ships with Ridge still works.
class CampusMapNotice extends StatelessWidget {
  const CampusMapNotice({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 2),
        decoration: ShapeDecoration(
          color: c.raised,
          shape: ridgeShape(RidgeRadius.control),
          shadows: _lift(context),
        ),
        child: Row(
          children: [
            Icon(PhosphorIconsFill.warning, size: 17, color: c.amber),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'The map didn’t load. You can still look up places.',
                style: context.type.meta.copyWith(color: c.ink),
              ),
            ),
            const SizedBox(width: 10),
            RidgeButton(
              label: 'Try again',
              variant: RidgeButtonStyle.quiet,
              small: true,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}

/// Zoom for anyone who cannot, or would rather not, pinch.
class MapZoomButtons extends StatelessWidget {
  const MapZoomButtons({super.key, required this.onZoom, required this.axis});

  /// Called with one step in or out.
  final ValueChanged<double> onZoom;

  /// Across where there is little height.
  final Axis axis;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    Widget step(double by, IconData icon, String label) => MergeSemantics(
      child: Tooltip(
        message: label,
        child: RidgePress(
          label: label,
          onTap: () => onZoom(by),
          focusRadius: 24,
          child: SizedBox.square(
            dimension: 48,
            child: Icon(icon, size: 21, color: c.ink),
          ),
        ),
      ),
    );
    final steps = [
      step(1, PhosphorIconsRegular.plus, 'Zoom in'),
      step(-1, PhosphorIconsRegular.minus, 'Zoom out'),
    ];
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: c.raised,
        shape: const StadiumBorder(),
        shadows: _lift(context),
      ),
      child: Flex(
        direction: axis,
        mainAxisSize: MainAxisSize.min,
        children: axis == Axis.vertical ? steps : steps.reversed.toList(),
      ),
    );
  }
}

/// The way from the map to the timetable.
class JammieTimesButton extends StatelessWidget {
  const JammieTimesButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => RidgePress(
    onTap: onTap,
    depth: .95,
    focusRadius: 24,
    child: Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.fromLTRB(9, 8, 17, 8),
      decoration: ShapeDecoration(
        color: context.rc.raised,
        shape: const StadiumBorder(),
        shadows: _lift(context),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const KindMark(CampusKind.stop, size: 30),
          const SizedBox(width: 9),
          Flexible(child: Text('Jammie times', style: context.type.label)),
        ],
      ),
    ),
  );
}
