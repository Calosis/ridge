import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';

/// The status bar and the navigation bar over a sky whose words are [ink].
SystemUiOverlayStyle statusBarOver(Color ink) =>
    (ink.computeLuminance() > .5
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark)
        .copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
        );

/// The line in the sky, set in the lines it was written in. A narrow screen
/// makes it smaller before it would break a line or a word.
class ArrivalTitle extends StatelessWidget {
  const ArrivalTitle(
    this.title, {
    super.key,
    required this.ink,
    this.small = false,
  });

  final String title;
  final Color ink;

  /// The size of a phone, whatever the window.
  final bool small;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topLeft,
        child: Text(
          title,
          style: context.window.expanded && !context.window.short && !small
              ? RidgeType.figure(56, color: ink)
              : context.type.hero.copyWith(color: ink),
        ),
      ),
    ),
  );
}

/// The door to an app with a lock: a greeting in the sky, and under it that it
/// is locked, what opens it, and the one thing to do.
///
/// The sky takes the room the actions leave, so the mountain and the first
/// action are on screen together at every size. With more width than height
/// the sky fills the window and the actions stand beside the mountain.
class ArrivalPage extends StatefulWidget {
  const ArrivalPage({
    super.key,
    required this.date,
    required this.title,
    required this.action,
    required this.onAction,
    required this.other,
    required this.onOther,
    required this.state,
    required this.message,
    this.onMark,
    this.campusLight = true,
  });

  /// The hour the sky shows.
  final DateTime date;
  final String title;

  /// What is the matter, such as "Ridge is locked".
  final String state;

  /// What to do about it, or why that did not work.
  final String message;
  final String action;
  final VoidCallback? onAction;

  /// Null when there is only one thing to do.
  final String? other;
  final VoidCallback? onOther;

  /// For a tap on the lock itself, which shows where there is room for it.
  final VoidCallback? onMark;
  final bool campusLight;

  @override
  State<ArrivalPage> createState() => _ArrivalPageState();
}

class _ArrivalPageState extends State<ArrivalPage> {
  /// Turning the phone moves the sky, it does not start the day again.
  final _sky = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final ink =
        (widget.campusLight ? CampusSky.at(widget.date) : CampusSky.brand)
            .forAppearance(Theme.of(context).brightness)
            .text;
    final window = context.window;
    final beside = window.expanded || (window.short && !window.compact);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: statusBarOver(ink),
      child: Material(
        color: context.rc.canvas,
        child: LayoutBuilder(
          builder: (context, box) =>
              beside ? _beside(context, box, ink) : _stacked(context, box, ink),
        ),
      ),
    );
  }

  /// On a phone on its side the mountain steps back and to the right, so it
  /// stands next to the actions instead of behind them.
  static const _aside = LandscapeView(center: .507, zoom: .62, anchor: .76);

  Widget _landscape(double height, Widget child, {bool aside = false}) => Align(
    alignment: Alignment.topCenter,
    child: CampusLandscape(
      key: _sky,
      date: widget.date,
      campusLight: widget.campusLight,
      view: aside ? _aside : LandscapeView.today,
      // Whole pixels, so its foot meets the paper without a seam.
      height: height.floorToDouble(),
      child: child,
    ),
  );

  static bool _large(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(16) > 21;

  Widget _stacked(BuildContext context, BoxConstraints box, Color ink) {
    final short = context.window.short;
    final roomy = !context.window.compact;
    final gutters = ridgeGutters(context);
    final buttons = _buttons(context, onSky: false);
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, sky) => _landscape(
              sky.maxHeight,
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: gutters.copyWith(
                    top: short ? RidgeSpace.m : RidgeSpace.xl,
                  ),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: ArrivalTitle(
                      // One line where the sky is low, clear of the mountain.
                      short || _large(context)
                          ? widget.title.replaceAll('\n', ' ')
                          : widget.title,
                      ink: ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        ConstrainedBox(
          // Large text scrolls down here and leaves the mountain where it is.
          constraints: BoxConstraints(
            maxHeight: box.maxHeight * (_large(context) ? .66 : .56),
          ),
          child: SingleChildScrollView(
            padding: gutters.copyWith(
              top: RidgeSpace.s,
              bottom: RidgeSpace.l + MediaQuery.paddingOf(context).bottom,
            ),
            child: roomy
                ? Row(
                    children: [
                      Expanded(
                        child: _words(
                          context,
                          ink: context.rc.ink,
                          mark: !short && !_large(context),
                        ),
                      ),
                      const SizedBox(width: RidgeSpace.xxl),
                      SizedBox(width: 280, child: buttons),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _words(
                        context,
                        ink: context.rc.ink,
                        centred: true,
                        // The words come first without room for both.
                        mark: box.maxHeight >= 700 && !_large(context),
                      ),
                      SizedBox(height: short ? RidgeSpace.m : RidgeSpace.xl),
                      buttons,
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _beside(BuildContext context, BoxConstraints box, Color ink) {
    final short = context.window.short;
    return Stack(
      children: [
        Positioned.fill(
          child: _landscape(
            box.maxHeight,
            const SizedBox.shrink(),
            aside: short,
          ),
        ),
        Positioned.fill(
          child: SafeArea(
            left: false,
            right: false,
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                padding: ridgeGutters(context, max: RidgeSpace.maxWide),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: Align(
                    // The mountain keeps the right of a wide sky to itself.
                    alignment: short
                        ? Alignment.centerLeft
                        : const Alignment(-1, -.3),
                    child: SizedBox(
                      width: math.min(short ? 380 : 460, box.maxWidth * .46),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ArrivalTitle(widget.title, ink: ink),
                          SizedBox(
                            height: short ? RidgeSpace.m : RidgeSpace.xl,
                          ),
                          _words(context, ink: ink),
                          SizedBox(
                            height: short ? RidgeSpace.l : RidgeSpace.xl,
                          ),
                          _buttons(context, onSky: true),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _words(
    BuildContext context, {
    required Color ink,
    bool mark = false,
    bool centred = false,
  }) {
    final align = centred ? TextAlign.center : TextAlign.start;
    return Column(
      crossAxisAlignment: centred
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (mark)
          // The button under it does the same, and a screen reader has that.
          ExcludeSemantics(
            child: RidgePress(
              onTap: widget.onMark,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  centred ? RidgeSpace.xl : 0,
                  RidgeSpace.m,
                  RidgeSpace.xl,
                  RidgeSpace.m,
                ),
                child: Icon(PhosphorIconsFill.lockKey, size: 46, color: ink),
              ),
            ),
          ),
        Semantics(
          header: true,
          child: Text(
            widget.state,
            textAlign: align,
            style: context.type.title.copyWith(color: ink),
          ),
        ),
        const SizedBox(height: RidgeSpace.xs),
        Semantics(
          liveRegion: true,
          child: Text(
            widget.message,
            textAlign: align,
            style: context.type.body.copyWith(color: ink),
          ),
        ),
      ],
    );
  }

  Widget _buttons(BuildContext context, {required bool onSky}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RidgeButton(
        label: widget.action,
        expand: true,
        onPressed: widget.onAction,
      ),
      if (widget.other case final other?) ...[
        SizedBox(height: onSky ? RidgeSpace.s : RidgeSpace.xs),
        DecoratedBox(
          // Its own paper, wherever the sun or the mountain is behind it.
          decoration: ShapeDecoration(
            color: onSky ? context.rc.surface : Colors.transparent,
            shape: ridgeShape(RidgeRadius.control),
          ),
          child: RidgeButton(
            label: other,
            variant: RidgeButtonStyle.quiet,
            expand: true,
            onPressed: widget.onOther,
          ),
        ),
      ],
    ],
  );
}
