import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:material_ui/material_ui.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../course_labels.dart';
import 'learning_prose.dart';

/// [LearningProse] inside a card that is about more than this text. A long one
/// shows its opening and "Read more", so that one essay does not push the rest
/// away.
class FoldedProse extends StatefulWidget {
  const FoldedProse(this.html, {super.key, this.action, this.client});

  final String html;

  /// Under the words, next to the control that unfolds them.
  final Widget? action;
  final AmathubaClient? client;

  @override
  State<FoldedProse> createState() => _FoldedProseState();
}

class _FoldedProseState extends State<FoldedProse> {
  /// About seven lines.
  static const _height = 176.0;

  late bool long = _isLong();
  bool open = false;

  /// Clearly more than those lines on any screen: two hidden lines are not
  /// worth a button.
  bool _isLong() => discussionPreview(widget.html).length > 620;

  @override
  void didUpdateWidget(covariant FoldedProse old) {
    super.didUpdateWidget(old);
    if (old.html != widget.html) long = _isLong();
  }

  @override
  Widget build(BuildContext context) {
    final prose = LearningProse(widget.html, client: widget.client);
    final surface = context.rc.surface;
    final limit = MediaQuery.textScalerOf(context).scale(_height / 10) * 10;
    if (!long) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [prose, ?widget.action],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RidgeResize(
          alignment: Alignment.topLeft,
          child: open
              ? prose
              : ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: limit),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ClipRect(
                        child: OverflowBox(
                          fit: OverflowBoxFit.deferToChild,
                          alignment: Alignment.topLeft,
                          minHeight: 0,
                          maxHeight: double.infinity,
                          child: prose,
                        ),
                      ),
                      // One further than the clip: where both end between two
                      // pixels, the tops of the next line showed as dots.
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: -1,
                        height: limit * .32,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                // Covers the line that is cut in half.
                                stops: const [0, .8],
                                colors: [surface.withValues(alpha: 0), surface],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
        Wrap(
          spacing: RidgeSpace.xl,
          children: [
            RidgeButton(
              label: open ? 'Show less' : 'Read more',
              variant: RidgeButtonStyle.quiet,
              small: true,
              onPressed: () => setState(() => open = !open),
            ),
            ?widget.action,
          ],
        ),
      ],
    );
  }
}
