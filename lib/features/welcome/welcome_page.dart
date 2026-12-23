import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/landscape/ridge_word.dart';
import '../../ui/landscape/welcome_scene.dart';
import '../../ui/ridge_components.dart';
import '../student/student_login_page.dart';
import 'arrival_page.dart';

/// The first page of Ridge: its name behind the mountain, one way in for
/// everyone with a UCT account, and a quieter one for everyone else.
class WelcomePage extends StatefulWidget {
  const WelcomePage({
    super.key,
    required this.store,
    required this.onFinish,
    @visibleForTesting this.openSignIn = StudentLoginPage.open,
  });

  final CampusStore store;
  final VoidCallback onFinish;
  final Future<SignInResult> Function(BuildContext, StudentPortal) openSignIn;

  /// Whether the opening has been seen since Ridge started.
  @visibleForTesting
  static bool opened = false;

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage>
    with SingleTickerProviderStateMixin {
  /// The ridge draws itself, the name comes up behind it, and the sun or the
  /// moon settles on the i.
  late final _opening = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
    value: 1,
  );

  /// Turning the phone moves the scene, it does not start over.
  final _scene = GlobalKey();

  /// The last sign-in was left because UCT's page did not load.
  bool unreachable = false;
  bool leaving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!WelcomePage.opened) {
      WelcomePage.opened = true;
      if (!context.reduceMotion) _opening.forward(from: 0);
    } else if (context.reduceMotion) {
      _opening.value = 1;
    }
  }

  @override
  void dispose() {
    _opening.dispose();
    super.dispose();
  }

  Future<void> signIn() async {
    if (leaving) return;
    leaving = true;
    final result = await widget.openSignIn(context, widget.store.studentPortal);
    leaving = false;
    if (!mounted) return;
    if (result == SignInResult.signedIn) return finish();
    setState(() => unreachable = result == SignInResult.unreachable);
  }

  Future<void> finish() async {
    if (leaving) return;
    leaving = true;
    await widget.store.completeWelcome();
    widget.onFinish();
  }

  @override
  Widget build(BuildContext context) {
    final hour = WelcomeHour(
      ClockScope.now(context),
      Theme.of(context).brightness,
      context.rc.canvas,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // The status bar is over the sky, and the navigation bar over the page.
      value: statusBarOver(RidgeWord.ink(hour.sky)).copyWith(
        systemNavigationBarIconBrightness: context.isNight
            ? Brightness.light
            : Brightness.dark,
      ),
      child: Listener(
        // Whoever is in a hurry sees the finished page.
        onPointerDown: (_) => _opening.value = 1,
        child: Material(
          color: context.rc.canvas,
          child: LayoutBuilder(
            builder: (context, box) =>
                box.maxWidth >= 640 && box.maxWidth > box.maxHeight * 1.15
                ? _aside(context, hour)
                : _under(context, hour, box.maxHeight),
          ),
        ),
      ),
    );
  }

  Widget _picture(
    BuildContext context,
    WelcomeHour hour, {
    double under = 0,
    bool aside = false,
  }) => Semantics(
    header: true,
    label: 'Ridge',
    child: LayoutBuilder(
      key: _scene,
      builder: (context, box) {
        final insets = MediaQuery.paddingOf(context);
        return WelcomeScene(
          frame: WelcomeFrame(
            box.biggest,
            insets: insets,
            crest: aside
                ? box.maxHeight - math.max(insets.bottom, 16) - 14
                : box.maxHeight - under,
            aside: aside,
          ),
          hour: hour,
          opening: _opening,
        );
      },
    ),
  );

  static double _textScale(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(16) / 16;

  /// The scene over the words, in whatever height they leave.
  Widget _under(BuildContext context, WelcomeHour hour, double height) {
    final insets = MediaQuery.paddingOf(context);
    final low = height - insets.vertical < 660;
    return SingleChildScrollView(
      child: _Stacked(
        height: height,
        least: insets.top + (_textScale(context) > 1.3 ? 236 : 176),
        children: [
          _picture(context, hour, under: _Stacked.behind),
          Padding(
            padding: ridgeGutters(context).copyWith(
              top: low ? 30 : 54,
              bottom: math.max(insets.bottom, 8) + 4,
            ),
            child: Center(child: _ways(context, low: low)),
          ),
        ],
      ),
    );
  }

  /// With more width than height, the words stand on a hill beside the scene.
  Widget _aside(BuildContext context, WelcomeHour hour) {
    final insets = MediaQuery.paddingOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        _picture(context, hour, aside: true),
        LayoutBuilder(
          builder: (context, box) {
            final top = box.maxHeight * .21 + 6;
            return Padding(
              padding: EdgeInsets.only(
                left: box.maxWidth * .59,
                top: top,
                right: math.max(insets.right, box.maxWidth * .03),
              ),
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight - top),
                  child: Padding(
                    padding: EdgeInsets.only(bottom: insets.bottom),
                    child: Center(
                      child: _ways(context, low: context.window.short),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _ways(BuildContext context, {required bool low}) {
    final roomy = !context.window.compact && !context.window.short;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (unreachable)
            Semantics(
              liveRegion: true,
              child: const RidgeNote(
                'UCT’s sign-in page didn’t load. Try again, or look around for '
                'now.',
                tone: RidgeTone.caution,
              ),
            )
          else
            _promise(context, roomy: roomy),
          SizedBox(height: roomy ? 44 : (low ? 20 : 34)),
          RidgeButton(
            label: 'Sign in with UCT',
            expand: true,
            onPressed: signIn,
          ),
          const SizedBox(height: RidgeSpace.xs),
          RidgeButton(
            label: 'Look around without signing in',
            variant: RidgeButtonStyle.quiet,
            expand: true,
            onPressed: finish,
          ),
        ],
      ),
    );
  }

  Widget _promise(BuildContext context, {required bool roomy}) {
    final line = Text(
      'What’s next, what’s due,\nand when the Jammie leaves.',
      textAlign: TextAlign.center,
      style: roomy ? context.type.title : context.type.heading,
    );
    // On a narrow phone a little smaller, rather than one word on a third line.
    // Large text stays as large as it was asked for.
    return _textScale(context) > 1.1
        ? line
        : FittedBox(fit: BoxFit.scaleDown, child: line);
  }
}

/// The scene above the words: they take the height they need, the scene the
/// rest of the window, and never less than [least].
class _Stacked extends MultiChildRenderObjectWidget {
  const _Stacked({required this.height, required this.least, super.children});

  final double height;
  final double least;

  /// How far the near hill goes on behind the words.
  static const behind = 32.0;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderStacked(height, least);

  @override
  void updateRenderObject(BuildContext context, _RenderStacked renderObject) =>
      renderObject.update(height, least);
}

class _StackedSlot extends ContainerBoxParentData<RenderBox> {}

class _RenderStacked extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _StackedSlot>,
        RenderBoxContainerDefaultsMixin<RenderBox, _StackedSlot> {
  _RenderStacked(this._height, this._least);

  double _height;
  double _least;

  void update(double height, double least) {
    if (height == _height && least == _least) return;
    _height = height;
    _least = least;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _StackedSlot) child.parentData = _StackedSlot();
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final scene = firstChild!, words = lastChild!;
    words.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
    // Whole pixels, so no line shows where the two meet.
    final top = math.max(_least, _height - words.size.height).floorToDouble();
    (words.parentData! as _StackedSlot).offset = Offset(0, top);
    scene.layout(BoxConstraints.tight(Size(width, top + _Stacked.behind)));
    size = constraints.constrain(
      Size(width, math.max(_height, top + words.size.height)),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
