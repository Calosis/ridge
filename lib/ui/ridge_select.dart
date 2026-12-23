import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../theme/ridge_theme.dart';
import 'ridge_components.dart';

class RidgeOption<T extends Object> {
  const RidgeOption(
    this.value,
    this.label, {
    this.icon,
    this.destructive = false,
  });

  final T value;
  final String label;
  final IconData? icon;
  final bool destructive;
}

/// A controlled selection field. The caller owns the value.
///
/// [compact] is the size and shape of a [RidgeChip], so it can sit among
/// filters. Otherwise it is a labelled field for forms.
class RidgeSelect<T extends Object> extends StatefulWidget {
  const RidgeSelect({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.sheetTitle,
    this.icon,
    this.compact = false,
  });

  final String label;
  final T? value;
  final List<RidgeOption<T>> options;
  final ValueChanged<T>? onChanged;
  final String? sheetTitle;
  final IconData? icon;
  final bool compact;

  @override
  State<RidgeSelect<T>> createState() => _RidgeSelectState<T>();
}

class _RidgeSelectState<T extends Object> extends State<RidgeSelect<T>> {
  bool open = false;

  Future<void> _choose() async {
    if (open) return;

    setState(() => open = true);
    try {
      final choice = await showRidgeOptions(
        context,
        title: widget.sheetTitle ?? widget.label,
        options: widget.options,
        selected: widget.value,
      );
      if (mounted &&
          choice != null &&
          widget.options.any((option) => option.value == choice)) {
        widget.onChanged?.call(choice);
      }
    } finally {
      if (mounted) setState(() => open = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final enabled = widget.onChanged != null && widget.options.isNotEmpty;
    final selected = widget.options
        .where((option) => option.value == widget.value)
        .firstOrNull;
    final value = selected?.label ?? 'Choose one';
    final color = enabled && selected != null ? c.ink : c.ink2;
    final caret = AnimatedRotation(
      turns: open ? .5 : 0,
      duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
      curve: RidgeMotion.curve,
      child: Icon(
        PhosphorIconsBold.caretDown,
        size: widget.compact ? 12 : 14,
        color: c.ink3,
      ),
    );
    final field = Semantics(
      container: true,
      button: true,
      enabled: enabled,
      expanded: open,
      label: widget.label,
      value: value,
      onTap: enabled ? _choose : null,
      excludeSemantics: true,
      child: RidgePress(
        onTap: enabled ? _choose : null,
        depth: widget.compact ? .97 : .985,
        focusRadius: widget.compact ? 20 : RidgeRadius.control,
        child: AnimatedContainer(
          duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
          constraints: BoxConstraints(minHeight: widget.compact ? 40 : 56),
          padding: widget.compact
              ? const EdgeInsets.fromLTRB(15, 9, 12, 9)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: enabled ? c.surface : c.canvas,
            borderRadius: BorderRadius.circular(
              widget.compact ? 20 : RidgeRadius.control,
            ),
            border: Border.all(color: open ? c.link : c.line),
          ),
          child: widget.compact
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.icon case final icon?) ...[
                      Icon(icon, size: 17, color: color),
                      const SizedBox(width: 7),
                    ],
                    Flexible(
                      child: Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.type.label.copyWith(color: color),
                      ),
                    ),
                    const SizedBox(width: 7),
                    caret,
                  ],
                )
              : Row(
                  children: [
                    if (widget.icon case final icon?) ...[
                      Icon(icon, size: 20, color: c.ink2),
                      const SizedBox(width: 13),
                    ],
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.label, style: context.type.micro),
                          const SizedBox(height: 1),
                          Text(
                            value,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.type.lead.copyWith(color: color),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    caret,
                  ],
                ),
        ),
      ),
    );
    if (!widget.compact) return field;

    // Hugs its value, also in a column that stretches its children.
    return Align(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: 1,
      heightFactor: 1,
      child: field,
    );
  }
}

/// An icon trigger for commands presented in the same sheet as selections.
class RidgeActionMenu<T extends Object> extends StatelessWidget {
  const RidgeActionMenu({
    super.key,
    required this.label,
    required this.options,
    required this.onSelected,
    this.icon = PhosphorIconsBold.dotsThree,
  });

  final String label;
  final List<RidgeOption<T>> options;
  final ValueChanged<T> onSelected;
  final IconData icon;

  @override
  Widget build(BuildContext context) => RidgeRoundButton(
    icon: icon,
    label: label,
    onTap: options.isEmpty
        ? null
        : () async {
            final choice = await showRidgeOptions(
              context,
              title: label,
              options: options,
            );
            if (context.mounted && choice != null) onSelected(choice);
          },
  );
}

/// The sheet behind [RidgeSelect] and [RidgeActionMenu], for a row or button
/// that needs to ask the same kind of question.
///
/// Long lists get a search field and open at the current choice.
Future<T?> showRidgeOptions<T extends Object>(
  BuildContext context, {
  required String title,
  required List<RidgeOption<T>> options,
  T? selected,
}) => showRidgeSheet<T>(
  context,
  title: title,
  scrollable: false,
  builder: (_) => _RidgeOptions<T>(options: options, selected: selected),
);

class _RidgeOptions<T extends Object> extends StatefulWidget {
  const _RidgeOptions({required this.options, required this.selected});

  final List<RidgeOption<T>> options;
  final T? selected;

  @override
  State<_RidgeOptions<T>> createState() => _RidgeOptionsState<T>();
}

class _RidgeOptionsState<T extends Object> extends State<_RidgeOptions<T>> {
  /// Rows sit this far outside the text margin, so their fill has room.
  static const _outset = 12.0;
  static const _rowHeight = 50.0;

  String query = '';

  // Three rows of context above the current choice.
  late final scroll = ScrollController(
    initialScrollOffset: ((_selectedIndex - 3) * _rowHeight).clamp(
      0,
      double.infinity,
    ),
  );

  bool get searchable => widget.options.length >= 12;

  int get _selectedIndex =>
      widget.options.indexWhere((option) => option.value == widget.selected);

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final options = widget.options
        .where((option) => option.label.toLowerCase().contains(query))
        .toList();
    final list = ListView.builder(
      controller: scroll,
      // A list that can be searched keeps its height, so the sheet stays still
      // under the keyboard.
      shrinkWrap: !searchable,
      padding: EdgeInsets.fromLTRB(
        RidgeSpace.gutter - _outset,
        0,
        RidgeSpace.gutter - _outset,
        RidgeSpace.l + MediaQuery.paddingOf(context).bottom,
      ),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: options.isEmpty ? 1 : options.length,
      itemBuilder: (context, index) => options.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: _outset,
                vertical: RidgeSpace.l,
              ),
              child: Text(
                'Nothing by that name',
                style: context.type.body.copyWith(color: c.ink2),
              ),
            )
          : _OptionRow(
              option: options[index],
              selected: widget.selected == null
                  ? null
                  : options[index].value == widget.selected,
              onTap: () => Navigator.pop(context, options[index].value),
            ),
    );
    if (!searchable) return list;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            RidgeSpace.gutter,
            0,
            RidgeSpace.gutter,
            RidgeSpace.m,
          ),
          child: RidgeSearchField(
            hint: 'Search',
            color: c.sunk,
            onChanged: (value) =>
                setState(() => query = value.trim().toLowerCase()),
          ),
        ),
        Flexible(child: list),
      ],
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final RidgeOption<Object> option;

  /// Null for commands, which have no current choice.
  final bool? selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final chosen = selected ?? false;
    final color = option.destructive ? c.signal : c.ink;
    return Semantics(
      container: true,
      selected: selected,
      child: RidgePress(
        haptic: true,
        depth: .985,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: chosen
              ? ShapeDecoration(
                  color: context.isNight ? c.line : c.sunk,
                  shape: ridgeShape(RidgeRadius.control),
                )
              : null,
          child: Row(
            children: [
              if (option.icon case final icon?) ...[
                Icon(
                  icon,
                  size: 21,
                  color: option.destructive ? c.signal : c.ink2,
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Text(
                  option.label,
                  style:
                      (selected == null || chosen
                              ? context.type.lead
                              : context.type.body)
                          .copyWith(color: color),
                ),
              ),
              if (chosen) ...[
                const SizedBox(width: 12),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: c.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    PhosphorIconsBold.check,
                    size: 13,
                    color: c.onPrimary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
