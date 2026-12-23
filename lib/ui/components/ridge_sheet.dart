import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../theme/ridge_theme.dart';
import 'ridge_adaptive.dart';
import 'ridge_buttons.dart';

/// Every bottom sheet: a title, a close button, and content that scrolls when
/// it needs to and grows only as tall as it must.
Future<T?> showRidgeSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required WidgetBuilder builder,
  List<Widget> actions = const [],
  WidgetBuilder? footer,
  bool scrollable = true,
}) => _present<T>(
  context,
  RidgeSheet(
    title: title,
    subtitle: subtitle,
    actions: actions,
    footer: footer == null ? null : Builder(builder: footer),
    scrollable: scrollable,
    child: Builder(builder: builder),
  ),
);

/// A sheet that is one question. [builder] brings the title, the picture and
/// the answers, and keeps clear of the bottom edge itself.
Future<T?> showRidgeQuestion<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => _present<T>(
  context,
  Builder(
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .9,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SheetHandle(),
          Flexible(child: Builder(builder: builder)),
        ],
      ),
    ),
  ),
);

Future<T?> _present<T>(BuildContext context, Widget sheet) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // Above both panes and the dock, whichever page it was opened from.
      useRootNavigator: true,
      showDragHandle: false,
      constraints: const BoxConstraints(maxWidth: 600),
      backgroundColor: Colors.transparent,
      elevation: 0,
      sheetAnimationStyle: context.reduceMotion
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: Duration(milliseconds: 420),
              reverseDuration: Duration(milliseconds: 260),
              curve: RidgeMotion.enter,
            ),
      builder: (context) => _SheetSurface(child: sheet),
    );

/// Rises from the bottom edge on a phone. With more room it floats above it.
class _SheetSurface extends StatelessWidget {
  const _SheetSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final window = context.window;
    final floats = !window.compact && !window.short;
    const corner = Radius.circular(RidgeRadius.sheet);
    return Padding(
      padding: EdgeInsets.only(
        bottom: floats
            ? RidgeSpace.xl + MediaQuery.paddingOf(context).bottom
            : 0,
      ),
      child: Material(
        color: context.rc.raised,
        clipBehavior: Clip.antiAlias,
        shape: RoundedSuperellipseBorder(
          borderRadius: floats
              ? const BorderRadius.all(corner)
              : const BorderRadius.vertical(top: corner),
        ),
        child: MediaQuery.removePadding(
          context: context,
          removeBottom: floats,
          child: child,
        ),
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      margin: const EdgeInsets.only(top: 10, bottom: 6),
      width: 36,
      height: 4,
      decoration: BoxDecoration(
        color: context.rc.line,
        borderRadius: BorderRadius.circular(2),
      ),
    ),
  );
}

/// The body of [showRidgeSheet], for routes that present it themselves.
class RidgeSheet extends StatelessWidget {
  const RidgeSheet({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.actions = const [],
    this.footer,
    this.scrollable = true,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  /// Stays visible under scrolling content: usually one expanded button.
  final Widget? footer;

  /// Turn off when [child] brings its own scroll view.
  final bool scrollable;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final media = MediaQuery.of(context);
    const sides = EdgeInsets.symmetric(horizontal: RidgeSpace.gutter);
    return AnimatedPadding(
      duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * .9),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SheetHandle(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    RidgeSpace.gutter,
                    8,
                    14,
                    14,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: RidgeSpace.s,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  title,
                                  style: context.type.heading.copyWith(
                                    fontSize: 21,
                                  ),
                                ),
                              ),
                              if (subtitle != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    subtitle!,
                                    style: context.type.meta,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      ...actions,
                      RidgeRoundButton(
                        icon: PhosphorIconsBold.x,
                        label: 'Close',
                        size: 36,
                        color: c.ink2,
                        background: context.isNight ? c.line : c.sunk,
                        onTap: () => Navigator.maybePop(context),
                      ),
                    ],
                  ),
                ),
                if (scrollable)
                  Flexible(
                    child: SingleChildScrollView(
                      padding: sides.copyWith(
                        bottom: footer == null
                            ? RidgeSpace.xl + media.padding.bottom
                            : RidgeSpace.l,
                      ),
                      child: child,
                    ),
                  )
                else
                  Flexible(child: child),
                if (footer != null)
                  SafeArea(
                    top: false,
                    minimum: const EdgeInsets.only(bottom: RidgeSpace.l),
                    child: Padding(
                      padding: sides.copyWith(top: RidgeSpace.s),
                      child: footer,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks before something that cannot be undone. Name the action on the button:
/// "Leave group", not "OK".
Future<bool> showRidgeConfirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirm,
  String cancel = 'Cancel',
  bool danger = false,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierColor: context.rc.scrim,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(title, style: context.type.heading),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    message,
                    style: context.type.body.copyWith(color: context.rc.ink2),
                  ),
                  const SizedBox(height: 22),
                  RidgeButton(
                    label: confirm,
                    variant: danger
                        ? RidgeButtonStyle.danger
                        : RidgeButtonStyle.primary,
                    onPressed: () => Navigator.pop(context, true),
                  ),
                  const SizedBox(height: 8),
                  RidgeButton(
                    label: cancel,
                    variant: RidgeButtonStyle.outline,
                    onPressed: () => Navigator.pop(context, false),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ) ??
    false;
