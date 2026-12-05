import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../theme/ridge_theme.dart';

/// Platform glyph with a quiet breath at rest and expanding scan rings in use.
class BiometricGlyph extends StatefulWidget {
  const BiometricGlyph({
    super.key,
    required this.face,
    required this.busy,
    required this.success,
  });

  final bool face;
  final bool busy;
  final bool success;

  @override
  State<BiometricGlyph> createState() => _BiometricGlyphState();
}

class _BiometricGlyphState extends State<BiometricGlyph>
    with SingleTickerProviderStateMixin {
  late final AnimationController pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animate();
  }

  @override
  void didUpdateWidget(covariant BiometricGlyph old) {
    super.didUpdateWidget(old);
    if (old.busy != widget.busy || old.success != widget.success) _animate();
  }

  void _animate() {
    if (context.reduceMotion || widget.success) {
      pulse.stop();
      return;
    }

    pulse.duration = Duration(milliseconds: widget.busy ? 1400 : 3200);
    pulse.repeat();
  }

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 160,
    height: 160,
    child: AnimatedBuilder(
      animation: pulse,
      builder: (context, _) {
        final color = widget.success ? context.rc.fynbos : context.rc.primary;
        return Stack(
          alignment: Alignment.center,
          children: [
            if (widget.busy && !context.reduceMotion)
              for (final offset in [0.0, .5])
                Transform.scale(
                  scale: .85 + ((pulse.value + offset) % 1) * .5,
                  child: Container(
                    width: 128,
                    height: 128,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: color.withValues(
                          alpha: .3 * (1 - (pulse.value + offset) % 1),
                        ),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
            Opacity(
              opacity: widget.busy || widget.success || context.reduceMotion
                  ? 1
                  : 1 - .28 * math.sin(pulse.value * math.pi).abs(),
              child: AnimatedSwitcher(
                duration: RidgeMotion.emphasized,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: context.reduceMotion
                        ? const AlwaysStoppedAnimation(1)
                        : Tween(begin: .85, end: 1.0).animate(
                            CurvedAnimation(
                              parent: animation,
                              curve: Curves.easeOutBack,
                            ),
                          ),
                    child: child,
                  ),
                ),
                child: Icon(
                  widget.success
                      ? PhosphorIconsRegular.check
                      : widget.face
                      ? PhosphorIconsRegular.scanSmiley
                      : PhosphorIconsRegular.fingerprint,
                  key: ValueKey(widget.success),
                  size: 84,
                  color: color,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
