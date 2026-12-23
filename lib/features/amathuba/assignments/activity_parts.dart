import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/amathuba/assignment_deadline.dart';
import '../../../data/portal/student_models.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../learning_course_components.dart';

/// The narrowest column of sections. An opened foldable fits two.
const activityColumn = 290.0;

/// Whether a dial has to go above the words beside it, because either the page
/// is narrow or the words are large.
bool stacksDial(BuildContext context) =>
    largeText(context) || MediaQuery.sizeOf(context).width < 350;

/// The answer line of a course tool, with a search field that unfolds from its
/// button. Without [onSearch] there is nothing worth searching.
class SearchableAnswer extends StatefulWidget {
  const SearchableAnswer(
    this.answer, {
    super.key,
    required this.searchHint,
    required this.query,
    required this.onSearch,
    this.detail,
  });

  final String answer;
  final String? detail;
  final String searchHint;
  final String query;
  final ValueChanged<String>? onSearch;

  @override
  State<SearchableAnswer> createState() => _SearchableAnswerState();
}

class _SearchableAnswerState extends State<SearchableAnswer> {
  late final controller = TextEditingController(text: widget.query);
  late bool open = widget.query.isNotEmpty;

  @override
  void didUpdateWidget(covariant SearchableAnswer old) {
    super.didUpdateWidget(old);
    if (widget.query != controller.text) controller.text = widget.query;
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void toggle() {
    setState(() => open = !open);
    if (open) return;
    FocusScope.of(context).unfocus();
    if (widget.query.isNotEmpty) widget.onSearch?.call('');
  }

  @override
  Widget build(BuildContext context) {
    final searchable = widget.onSearch != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CourseAnswer(
          widget.answer,
          detail: widget.detail,
          trailing: searchable
              ? RidgeRoundButton(
                  icon: open
                      ? PhosphorIconsRegular.x
                      : PhosphorIconsRegular.magnifyingGlass,
                  label: open ? 'Close search' : widget.searchHint,
                  onTap: toggle,
                )
              : null,
        ),
        ActivityReveal(
          visible: searchable && open,
          child: Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.l),
            child: RidgeSearchField(
              hint: widget.searchHint,
              controller: controller,
              autofocus: true,
              onChanged: widget.onSearch,
            ),
          ),
        ),
      ],
    );
  }
}

/// Unfolds [child] in place, and folds it away again.
class ActivityReveal extends StatelessWidget {
  const ActivityReveal({super.key, required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) => RidgeResize(
    child: visible ? child : const SizedBox(width: double.infinity),
  );
}

/// Cross-fades to new content whenever [value] changes, and settles into its
/// height instead of jumping.
class ActivitySwitch extends StatelessWidget {
  const ActivitySwitch({super.key, required this.value, required this.child});

  final Object value;
  final Widget child;

  @override
  Widget build(BuildContext context) => RidgeResize(
    child: AnimatedSwitcher(
      duration: RidgeMotion.standard,
      switchInCurve: const Interval(.3, 1),
      switchOutCurve: const Interval(.5, 1),
      layoutBuilder: (current, previous) => Stack(
        alignment: AlignmentDirectional.topStart,
        children: [
          for (final child in previous)
            Positioned(top: 0, left: 0, right: 0, child: child),
          ?current,
        ],
      ),
      child: KeyedSubtree(
        key: ValueKey(value),
        child: SizedBox(width: double.infinity, child: child),
      ),
    ),
  );
}

/// One fact with a small mark, readable without its colour.
class ActivityFact extends StatelessWidget {
  const ActivityFact(this.text, {super.key, this.icon, this.color, this.style});

  final String text;
  final IconData? icon;

  /// Tints the mark only; the words stay in ink.
  final Color? color;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final style = this.style ?? context.type.meta;
    if (icon == null) return Text(text, style: style);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: MediaQuery.textScalerOf(context).scale(18.6),
          child: Icon(icon, size: 15, color: color ?? style.color),
        ),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: style)),
      ],
    );
  }
}

/// The time left as a ring that empties over [window].
class DeadlineDial extends StatelessWidget {
  const DeadlineDial({
    super.key,
    required this.until,
    required this.now,
    required this.color,
    this.window = const Duration(days: 7),
  });

  final DateTime until;
  final DateTime now;
  final Duration window;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final left = timeLeft(until, now);
    return Semantics(
      label: '${left.value} ${left.unit} left',
      excludeSemantics: true,
      child: RepaintBoundary(
        child: RidgeRing(
          size: 76,
          progress: window.inMinutes <= 0
              ? 0
              : uctTime(until).difference(now).inMinutes / window.inMinutes,
          color: color,
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RidgeCount(left.value, size: 25),
                  Text(left.unit, style: context.type.micro),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lets a row in a lazy list arrive once. Scrolling back to it later shows it
/// at rest.
class FirstSight extends StatefulWidget {
  const FirstSight({
    super.key,
    required this.id,
    required this.seen,
    required this.order,
    required this.child,
  });

  final String id;

  /// Owned by the page, and shared by all its rows.
  final Set<String> seen;
  final int order;
  final Widget child;

  @override
  State<FirstSight> createState() => _FirstSightState();
}

class _FirstSightState extends State<FirstSight> {
  late final bool arriving = widget.seen.add(widget.id) && widget.order < 8;

  @override
  Widget build(BuildContext context) => arriving
      ? RidgeEntrance(order: widget.order, child: widget.child)
      : widget.child;
}

/// A row that stays marked while what it opened is shown beside the list, for
/// rows [RidgeRow] is too plain for.
class SelectableRow extends StatelessWidget {
  const SelectableRow({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fill = context.rc.neutralFill;
    return Semantics(
      container: true,
      selected: selected ? true : null,
      child: RidgePress(
        onTap: onTap,
        depth: .985,
        child: AnimatedContainer(
          duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
          decoration: ShapeDecoration(
            color: fill.withValues(alpha: selected ? fill.a : 0),
            shape: ridgeShape(RidgeRadius.control),
          ),
          child: child,
        ),
      ),
    );
  }
}
