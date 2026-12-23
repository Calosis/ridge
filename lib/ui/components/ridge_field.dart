import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../theme/ridge_theme.dart';
import 'ridge_buttons.dart';
import 'ridge_press.dart';

/// Search. Either a live field, or (with [onTap]) a launcher that looks the
/// same and opens a search page.
class RidgeSearchField extends StatefulWidget {
  const RidgeSearchField({
    super.key,
    required this.hint,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.autofocus = false,
    this.trailing,
    this.icon = PhosphorIconsRegular.magnifyingGlass,
    this.color,
  });

  final String hint;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final bool autofocus;
  final IconData icon;

  /// Shown while the field is empty. A clear button replaces it.
  final Widget? trailing;

  /// Defaults to the surface colour. Use `sunk` when the field is on a card.
  final Color? color;

  @override
  State<RidgeSearchField> createState() => _RidgeSearchFieldState();
}

class _RidgeSearchFieldState extends State<RidgeSearchField> {
  TextEditingController? _own;

  TextEditingController get controller =>
      widget.controller ?? (_own ??= TextEditingController());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final fill = widget.color ?? c.surface;
    if (widget.onTap != null) {
      return RidgePress(
        onTap: widget.onTap,
        depth: .985,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
          decoration: ShapeDecoration(
            color: fill,
            shape: ridgeShape(RidgeRadius.control),
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 20, color: c.ink2),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  widget.hint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.body.copyWith(color: c.ink2),
                ),
              ),
              ?widget.trailing,
            ],
          ),
        ),
      );
    }
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) => TextField(
        controller: controller,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        textInputAction: TextInputAction.search,
        style: context.type.body,
        decoration: InputDecoration(
          hintText: widget.hint,
          fillColor: fill,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
          prefixIcon: Icon(widget.icon, size: 20, color: c.ink2),
          prefixIconConstraints: const BoxConstraints(minWidth: 46),
          suffixIcon: value.text.isEmpty
              ? widget.trailing
              : RidgeRoundButton(
                  icon: PhosphorIconsFill.xCircle,
                  label: 'Clear search',
                  color: c.ink3,
                  background: Colors.transparent,
                  onTap: () {
                    controller.clear();
                    widget.onChanged?.call('');
                  },
                ),
          suffixIconConstraints: const BoxConstraints(minWidth: 44),
        ),
      ),
    );
  }
}

/// A labelled text input for forms and replies.
class RidgeTextField extends StatelessWidget {
  const RidgeTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.helper,
    this.error,
    this.onChanged,
    this.onSubmitted,
    this.minLines,
    this.maxLines = 1,
    this.maxLength,
    this.enabled = true,
    this.autofocus = false,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.color,
    this.obscure = false,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? helper;
  final String? error;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int? minLines;
  final int? maxLines;
  final int? maxLength;
  final bool enabled;
  final bool autofocus;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final Color? color;

  /// For a password. Wrap the page in a `PrivateScreen` too.
  final bool obscure;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ExcludeSemantics(child: Text(label, style: context.type.label)),
      const SizedBox(height: 7),
      Semantics(
        label: label,
        child: TextField(
          controller: controller,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          minLines: minLines,
          maxLines: maxLines,
          maxLength: maxLength,
          enabled: enabled,
          autofocus: autofocus,
          obscureText: obscure,
          enableSuggestions: !obscure,
          autocorrect: !obscure,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          inputFormatters: inputFormatters,
          style: context.type.body,
          decoration: InputDecoration(
            hintText: hint,
            helperText: helper,
            helperStyle: context.type.meta,
            errorText: error,
            errorStyle: context.type.meta.copyWith(color: context.rc.signal),
            fillColor: color,
          ),
        ),
      ),
    ],
  );
}
