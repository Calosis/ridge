import 'package:material_ui/material_ui.dart';
import 'package:transition_lab/transition_lab.dart';

/// Opens a message out of its sender's avatar: the circle of pigment grows
/// until it is the page, whose header is that same pigment.
class MailRoute extends CircularRevealRoute<void> {
  MailRoute({
    required super.builder,
    required super.center,
    required this.pigment,
  }) : super(
         duration: const Duration(milliseconds: 440),
         reverseDuration: const Duration(milliseconds: 340),
       );

  final Color pigment;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => super.buildTransitions(
    context,
    animation,
    secondaryAnimation,
    Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: animation,
              builder: (context, _) {
                final cover =
                    1 - const Interval(.2, .7).transform(animation.value);
                return cover == 0
                    ? const SizedBox.shrink()
                    : ColoredBox(color: pigment.withValues(alpha: cover));
              },
            ),
          ),
        ),
      ],
    ),
  );
}
