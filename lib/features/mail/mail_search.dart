import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

/// Grows out of the search button until it fills the bar next to Back. The
/// title and filters under it stay where they are, and say what is searched.
class MailSearchBar extends StatelessWidget {
  const MailSearchBar({
    super.key,
    required this.open,
    required this.hint,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClose,
  });

  /// The bar, and where the search button sits in it. See [RidgePage.actions].
  static const _bar = 56.0;
  static const _button = 44.0;
  static const _fromRight = (_button + RidgeSpace.s) * 2;

  final bool open;
  final String hint;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final gutters = ridgeGutters(context);
    final width = MediaQuery.sizeOf(context).width - gutters.horizontal + 8;
    final full = width - _button - RidgeSpace.s;
    // Taller for large text, as far as the bar goes.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    final field = scaler.scale(16) > 18 ? 54.0 : 48.0;
    return Positioned(
      top: MediaQuery.paddingOf(context).top,
      right: gutters.right - 4,
      width: full,
      height: _bar,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: open ? 1 : 0),
        duration: context.reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 340),
        curve: RidgeMotion.enter,
        builder: (context, t, _) {
          if (t == 0) return const SizedBox.shrink();
          final right = lerpDouble(_fromRight, 0, t)!;
          return Stack(
            children: [
              Positioned(
                top: (_bar - lerpDouble(_button, field, t)!) / 2,
                height: lerpDouble(_button, field, t),
                right: right,
                width: lerpDouble(_button, full, t),
                child: Material(
                  color: context.rc.surface,
                  clipBehavior: Clip.antiAlias,
                  shape: ridgeShape(
                    lerpDouble(_button / 2, RidgeRadius.control, t)!,
                  ),
                  child: OverflowBox(
                    minWidth: full,
                    maxWidth: full,
                    alignment: Alignment.centerLeft,
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(textScaler: scaler),
                      child: RidgeSearchField(
                        hint: hint,
                        controller: controller,
                        focusNode: focusNode,
                        onChanged: onChanged,
                        onSubmitted: onSubmitted,
                        trailing: RidgeRoundButton(
                          icon: PhosphorIconsRegular.x,
                          label: 'Close mail search',
                          background: Colors.transparent,
                          onTap: onClose,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
