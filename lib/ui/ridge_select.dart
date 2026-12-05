import 'package:material_ui/material_ui.dart';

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
    this.searchHint,
    this.filterGroups = const [],
    this.selectedFilters = const {},
    this.onFiltersChanged,
  });

  final String label;
  final T? value;
  final List<RidgeOption<T>> options;
  final ValueChanged<T>? onChanged;
  final String? sheetTitle;
  final IconData? icon;
  final bool compact;
  final String? searchHint;

  /// Each group allows one active filter. Groups combine with each other.
  final List<Map<String, bool Function(T)>> filterGroups;
  final Map<int, String> selectedFilters;
  final ValueChanged<Map<int, String>>? onFiltersChanged;

  @override
  State<RidgeSelect<T>> createState() => _RidgeSelectState<T>();
}

class _RidgeSelectState<T extends Object> extends State<RidgeSelect<T>> {
  bool open = false;

  Future<void> _choose() async {
    if (open) return;

    setState(() => open = true);
    try {
      final choice = await _showOptions(
        context,
        title: widget.sheetTitle ?? widget.label,
        options: widget.options,
        selected: widget.value,
        searchHint: widget.searchHint,
        filterGroups: widget.filterGroups,
        selectedFilters: widget.selectedFilters,
        onFiltersChanged: widget.onFiltersChanged,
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
    final value = selected?.label ?? 'Choose an option';
    final color = enabled && selected != null ? c.ink : c.ink2;
    return Semantics(
      button: true,
      enabled: enabled,
      expanded: open,
      label: widget.label,
      value: value,
      onTap: enabled ? _choose : null,
      excludeSemantics: true,
      child: Material(
        color: enabled ? c.surface : c.canvas,
        shape: ridgeShape(
          16,
          side: BorderSide(color: open ? c.fynbos : c.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? _choose : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: widget.compact ? 8 : 11,
              ),
              child: Row(
                mainAxisSize: widget.compact
                    ? MainAxisSize.min
                    : MainAxisSize.max,
                children: [
                  if (widget.icon case final icon?) ...[
                    Container(
                      width: 36,
                      height: 36,
                      decoration: ShapeDecoration(
                        color: c.fynbos.withValues(alpha: .10),
                        shape: ridgeShape(11),
                      ),
                      child: Icon(
                        icon,
                        size: 18,
                        color: enabled ? c.fynbos : c.ink2,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Flexible(
                    fit: widget.compact ? FlexFit.loose : FlexFit.tight,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!widget.compact)
                          Text(
                            widget.label,
                            style: TextStyle(fontSize: 12, color: c.ink2),
                          ),
                        Text(
                          value,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: widget.compact ? 13 : 15,
                            fontWeight: FontWeight.w600,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  AnimatedRotation(
                    turns: open ? .5 : 0,
                    duration: context.reduceMotion
                        ? Duration.zero
                        : RidgeMotion.quick,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: c.ink2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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
    this.icon = Icons.more_vert_rounded,
  });

  final String label;
  final List<RidgeOption<T>> options;
  final ValueChanged<T> onSelected;
  final IconData icon;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    icon: Icon(icon, size: 22),
    onPressed: options.isEmpty
        ? null
        : () async {
            final choice = await _showOptions(
              context,
              title: label,
              options: options,
            );
            if (context.mounted && choice != null) onSelected(choice);
          },
  );
}

Future<T?> _showOptions<T extends Object>(
  BuildContext context, {
  required String title,
  required List<RidgeOption<T>> options,
  T? selected,
  String? searchHint,
  List<Map<String, bool Function(T)>> filterGroups = const [],
  Map<int, String> selectedFilters = const {},
  ValueChanged<Map<int, String>>? onFiltersChanged,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: context.rc.surface,
  constraints: Theme.of(context).platform == TargetPlatform.android
      ? null
      : const BoxConstraints(maxWidth: 500),
  sheetAnimationStyle: context.reduceMotion
      ? AnimationStyle.noAnimation
      : const AnimationStyle(
          duration: RidgeMotion.standard,
          reverseDuration: RidgeMotion.exit,
        ),
  builder: (_) => _RidgeOptionsSheet<T>(
    title: title,
    options: options,
    selected: selected,
    searchHint: searchHint,
    filterGroups: filterGroups,
    selectedFilters: selectedFilters,
    onFiltersChanged: onFiltersChanged,
  ),
);

class _RidgeOptionsSheet<T extends Object> extends StatefulWidget {
  const _RidgeOptionsSheet({
    required this.title,
    required this.options,
    required this.selected,
    required this.searchHint,
    required this.filterGroups,
    required this.selectedFilters,
    required this.onFiltersChanged,
  });

  final String title;
  final List<RidgeOption<T>> options;
  final T? selected;
  final String? searchHint;
  final List<Map<String, bool Function(T)>> filterGroups;
  final Map<int, String> selectedFilters;
  final ValueChanged<Map<int, String>>? onFiltersChanged;

  @override
  State<_RidgeOptionsSheet<T>> createState() => _RidgeOptionsSheetState<T>();
}

class _RidgeOptionsSheetState<T extends Object>
    extends State<_RidgeOptionsSheet<T>> {
  String query = '';
  late final activeFilters = {
    for (final entry in widget.selectedFilters.entries)
      if (entry.key >= 0 &&
          entry.key < widget.filterGroups.length &&
          widget.filterGroups[entry.key].containsKey(entry.value))
        entry.key: entry.value,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final options = widget.options.where((option) {
      return option.label.toLowerCase().contains(query) &&
          activeFilters.entries.every(
            (entry) =>
                widget.filterGroups[entry.key][entry.value]!(option.value),
          );
    }).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: CustomScrollView(
          primary: false,
          shrinkWrap: true,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(start: 8),
                        child: Semantics(
                          header: true,
                          child: Text(
                            widget.title,
                            style: RidgeType.display(27, color: c.ink),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close picker',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
              ),
            ),
            if (widget.searchHint != null || widget.options.length >= 12)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: widget.searchHint ?? 'Search options',
                      prefixIcon: const Icon(Icons.search_rounded),
                    ),
                    onChanged: (value) =>
                        setState(() => query = value.trim().toLowerCase()),
                  ),
                ),
              ),
            if (widget.filterGroups.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final (index, group) in widget.filterGroups.indexed)
                        for (final label in group.keys)
                          RidgeChip(
                            label,
                            selected: activeFilters[index] == label,
                            onSelected: () {
                              setState(() {
                                if (activeFilters[index] == label) {
                                  activeFilters.remove(index);
                                } else {
                                  activeFilters[index] = label;
                                }
                              });
                              widget.onFiltersChanged?.call(
                                Map.of(activeFilters),
                              );
                            },
                          ),
                    ],
                  ),
                ),
              ),
            if (options.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'No options match',
                    style: TextStyle(color: c.ink2),
                  ),
                ),
              ),
            SliverList.separated(
              itemCount: options.length,
              separatorBuilder: (_, _) =>
                  const Divider(indent: 14, endIndent: 14, height: 5),
              itemBuilder: (context, index) {
                final option = options[index];
                final selected = option.value == widget.selected;
                return Semantics(
                  selected: widget.selected == null ? null : selected,
                  button: true,
                  child: Material(
                    color: selected
                        ? Color.alphaBlend(
                            c.fynbos.withValues(alpha: .12),
                            c.surface,
                          )
                        : Colors.transparent,
                    shape: ridgeShape(13),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.pop(context, option.value),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 23),
                          child: Row(
                            children: [
                              if (option.icon case final icon?) ...[
                                Icon(
                                  icon,
                                  color: option.destructive ? c.signal : c.ink2,
                                  size: 19,
                                ),
                                const SizedBox(width: 10),
                              ],
                              Expanded(
                                child: Text(
                                  option.label,
                                  style: TextStyle(
                                    color: c.ink,
                                    fontSize: 15,
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                              if (widget.selected != null) ...[
                                const SizedBox(width: 12),
                                SizedBox(
                                  width: 20,
                                  child: selected
                                      ? Icon(
                                          Icons.check_rounded,
                                          size: 20,
                                          color: c.fynbos,
                                        )
                                      : null,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
