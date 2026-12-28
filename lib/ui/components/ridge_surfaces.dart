import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../theme/ridge_theme.dart';
import '../landscape/icons/icon_painter.dart';
import '../ridge_arrival.dart';
import '../ridge_motion.dart';
import 'ridge_buttons.dart';
import 'ridge_press.dart';

/// A surface. Plain for information, painted ([paint]) for something that
/// belongs to the student: a course, a route, a booked thing.
///
/// Cards never nest. Their hairline and soft shadow come from here only.
class RidgeCard extends StatelessWidget {
  const RidgeCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(RidgeSpace.l),
    this.onTap,
    this.onLongPress,
    this.color,
    this.paint,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final RidgePaint? paint;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final paint = this.paint;
    Widget content = Padding(padding: padding, child: child);
    if (paint != null) {
      content = IconTheme.merge(
        data: IconThemeData(color: paint.onSolid),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: paint.onSolid),
          child: content,
        ),
      );
    }
    final surface = AnimatedContainer(
      duration: context.motion(RidgeMotion.standard),
      clipBehavior: Clip.antiAlias,
      decoration: _surface(context, color: color ?? paint?.solid),
      child: content,
    );
    if (onTap == null && onLongPress == null) return surface;
    return RidgePress(
      onTap: onTap,
      onLongPress: onLongPress,
      label: semanticLabel,
      depth: .98,
      focusRadius: RidgeRadius.card,
      child: surface,
    );
  }
}

ShapeDecoration _surface(BuildContext context, {Color? color}) =>
    ShapeDecoration(
      color: color ?? context.rc.surface,
      shape: ridgeShape(
        RidgeRadius.card,
        side: color != null
            ? BorderSide.none
            : BorderSide(color: context.rc.line.withValues(alpha: .6)),
      ),
      shadows: context.isNight
          ? const []
          : [
              BoxShadow(
                color: context.rc.shadow.withValues(alpha: .05),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
    );

/// The tile at the start of a row: a small thing cut from paper, in the colour
/// that the page gives. An icon that nobody has painted yet stands on the same
/// tile as it is.
class RidgeGlyph extends StatelessWidget {
  const RidgeGlyph(
    this.icon, {
    super.key,
    required this.color,
    this.size = 38,
    this.solid,
  });

  final IconData icon;
  final Color color;
  final double size;

  /// Paint the tile in full colour, for pinned or primary services.
  final RidgePaint? solid;

  @override
  Widget build(BuildContext context) {
    final look = IconLook.of(context.rc, color, solid: solid?.solid);
    return Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(
        color: look.tile,
        shape: ridgeShape(size * .3),
      ),
      child: IconPainter.paints(icon)
          ? CustomPaint(painter: IconPainter(icon, look))
          : Icon(icon, size: size * .54, color: solid?.onSolid ?? look.stand),
    );
  }
}

/// Which course a row belongs to: the letters of its department in the colour
/// the course has everywhere. The code or title beside it says the rest, so a
/// screen reader skips it.
class RidgeCourseMark extends StatelessWidget {
  const RidgeCourseMark(this.course, {super.key, this.size = 40});

  /// "CSC2002S". A name without a code gives its first letter.
  final String course;
  final double size;

  @override
  Widget build(BuildContext context) {
    final paint = context.rc.coursePaint(course);
    final letters = RegExp(r'^[A-Za-z]{3}(?=\d)').stringMatch(course.trim());
    final first = course.trim().isEmpty ? '' : course.trim().characters.first;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: ShapeDecoration(
          color: paint.wash,
          shape: ridgeShape(size * .3),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            (letters ?? first).toUpperCase(),
            textScaler: TextScaler.noScaling,
            style: context.type.label.copyWith(color: paint.tone),
          ),
        ),
      ),
    );
  }
}

/// The only list row. Use inside [RidgeGroup], or alone inside a card.
class RidgeRow extends StatelessWidget {
  const RidgeRow({
    super.key,
    required this.title,
    this.icon,
    this.color,
    this.subtitle,
    this.onTap,
    this.onLongPress,
    this.leading,
    this.trailing,
    this.value,
    this.external = false,
    this.titleLines = 2,
    this.subtitleLines = 2,
    this.selected = false,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? color;

  /// Open beside the list. See [RidgeListDetail.selected].
  final bool selected;

  /// Replaces the glyph: an avatar, a time, a route number.
  final Widget? leading;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Replaces the chevron.
  final Widget? trailing;

  /// A short current value before the chevron, such as "System" or "3".
  final String? value;

  /// Leaves Ridge for a browser or another app.
  final bool external;
  final int titleLines;
  final int subtitleLines;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final start =
        leading ??
        (icon == null ? null : RidgeGlyph(icon!, color: color ?? c.ink2));
    final content = Container(
      constraints: const BoxConstraints(minHeight: 62),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          if (start != null) ...[start, const SizedBox(width: 14)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: titleLines,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.lead.copyWith(fontSize: 15.5),
                ),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      subtitle!,
                      maxLines: subtitleLines,
                      overflow: TextOverflow.ellipsis,
                      style: context.type.meta,
                    ),
                  ),
              ],
            ),
          ),
          if (value != null) ...[
            const SizedBox(width: 10),
            Text(value!, style: context.type.meta),
          ],
          if (trailing != null) ...[
            const SizedBox(width: 10),
            trailing!,
          ] else if (onTap != null) ...[
            const SizedBox(width: 8),
            Icon(
              external
                  ? PhosphorIconsRegular.arrowUpRight
                  : PhosphorIconsRegular.caretRight,
              size: 16,
              color: c.ink3,
            ),
          ],
        ],
      ),
    );
    // One stop for a screen reader, and no more than this row: what stands
    // above it in the same list item would otherwise be part of the button.
    if (onTap == null && onLongPress == null) {
      return Semantics(container: true, child: content);
    }
    return Semantics(
      container: true,
      selected: selected ? true : null,
      child: RidgePress(
        onTap: onTap,
        onLongPress: onLongPress,
        depth: .985,
        child: AnimatedContainer(
          duration: context.motion(RidgeMotion.quick),
          decoration: ShapeDecoration(
            color: c.neutralFill.withValues(
              alpha: selected ? c.neutralFill.a : 0,
            ),
            shape: ridgeShape(RidgeRadius.control),
          ),
          child: content,
        ),
      ),
    );
  }
}

/// A row with a switch. The whole row toggles.
class RidgeSwitchRow extends StatelessWidget {
  const RidgeSwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.icon,
    this.color,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? color;

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    // Beside the switch, very large text needs the room of the icon.
    final roomy =
        MediaQuery.sizeOf(context).width /
            MediaQuery.textScalerOf(context).scale(1) >=
        230;
    return MergeSemantics(
      child: RidgeRow(
        title: title,
        subtitle: subtitle,
        // Nobody should turn on half a sentence.
        titleLines: 4,
        subtitleLines: 8,
        icon: roomy ? icon : null,
        color: color,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        trailing: Switch(value: value, onChanged: onChanged),
      ),
    );
  }
}

/// Related rows on one surface, separated by hairlines inset to the text.
class RidgeGroup extends StatelessWidget {
  const RidgeGroup({super.key, required this.children, this.inset = 68});

  final List<Widget> children;

  /// Where the hairline starts. Use 16 for rows without a leading glyph.
  final double inset;

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0)
            Divider(
              indent: inset,
              color: context.rc.line.withValues(alpha: .7),
            ),
          RidgeEntrance(order: i, child: children[i]),
        ],
      ],
    ),
  );
}

/// [RidgeGroup] for a long or growing list, as a sliver: the same surface, with
/// rows that are only built when they come into view.
class RidgeSliverGroup extends StatefulWidget {
  const RidgeSliverGroup({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.inset = 68,
    this.findChildIndex,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  /// Where the hairline starts. Use 16 for rows without a leading glyph.
  final double inset;

  /// Keeps the state of keyed rows when the list changes.
  final ChildIndexGetter? findChildIndex;

  @override
  State<RidgeSliverGroup> createState() => _RidgeSliverGroupState();
}

class _RidgeSliverGroupState extends State<RidgeSliverGroup> {
  /// What the first frame shows arrives together. Rows built later are simply
  /// there when somebody scrolls to them, or back to them.
  bool _arrived = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _arrived = true);
  }

  Widget _row(BuildContext context, int index) {
    final row = widget.itemBuilder(context, index);
    return RidgeEntrance(
      // Not the key itself: a global key may not be in the tree twice.
      key: row.key == null ? null : ValueKey<Key>(row.key!),
      order: index,
      settled: _arrived,
      child: row,
    );
  }

  @override
  Widget build(BuildContext context) => SliverArrival(
    sliver: DecoratedSliver(
      decoration: _surface(context),
      sliver: SliverList.separated(
        itemCount: widget.itemCount,
        findItemIndexCallback: switch (widget.findChildIndex) {
          final find? => (key) => key is ValueKey<Key> ? find(key.value) : null,
          null => null,
        },
        separatorBuilder: (context, _) => Divider(
          indent: widget.inset,
          color: context.rc.line.withValues(alpha: .7),
        ),
        itemBuilder: _row,
      ),
    ),
  );
}

/// The only section heading. Its text sits about 32 px below what came before.
class RidgeSection extends StatelessWidget {
  const RidgeSection(
    this.title, {
    super.key,
    this.action,
    this.onAction,
    this.trailing,
    this.first = false,
  });

  final String title;
  final String? action;
  final VoidCallback? onAction;

  /// A count or small control in place of [action].
  final Widget? trailing;

  /// Drops the space above when the section opens a page.
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      top: first ? 0 : 20,
      // Large text fills the row, so it needs room of its own underneath.
      bottom:
          2 +
          8 * (MediaQuery.textScalerOf(context).scale(10) / 10 - 1).clamp(0, 1),
    ),
    // The row is a full tap target tall, so the action needs no extra space.
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Expanded(
            // Of its own, or all of the list item it stands in is a heading.
            child: Semantics(
              container: true,
              header: true,
              child: Text(title, style: context.type.heading),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: RidgeSpace.m),
            trailing!,
          ],
          // Often there only once the content under it has loaded.
          AnimatedSwitcher(
            duration: RidgeMotion.standard,
            child: action == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(left: RidgeSpace.m),
                    child: RidgeButton(
                      label: action!,
                      variant: RidgeButtonStyle.quiet,
                      small: true,
                      onPressed: onAction,
                    ),
                  ),
          ),
        ],
      ),
    ),
  );
}

/// A short status or category. Never tappable: use [RidgeChip] for that.
class RidgeTag extends StatelessWidget {
  const RidgeTag(
    this.label, {
    super.key,
    this.color,
    this.icon,
    this.now = false,
  });

  final String label;

  /// A hue tone from `context.rc`. Neutral when omitted.
  final Color? color;
  final IconData? icon;

  /// Something happening at this moment, in the sun colour.
  final bool now;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final foreground = now ? c.onSun : color ?? c.ink2;
    final background = now
        ? c.sun
        : color == null
        ? c.neutralFill
        : c.washOf(color!);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: ShapeDecoration(
        color: background,
        shape: ridgeShape(RidgeRadius.tag),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: foreground),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.type.micro.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}
