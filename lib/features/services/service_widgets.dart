import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

/// Page content for a [RidgePage] that also has long lists.
class ServiceSliver extends StatelessWidget {
  const ServiceSliver({super.key, required this.children, this.top = 8});

  final List<Widget> children;
  final double top;

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: ridgeGutters(context).copyWith(top: top),
    sliver: SliverList.list(children: ridgeCascade(children)),
  );
}

/// The height a pinned search field needs, with a row of filters under it, or
/// beside it where height is scarce.
double searchHeaderHeight(BuildContext context, {bool filters = false}) {
  final scaler = MediaQuery.textScalerOf(context);
  final field = 30 + scaler.scale(15.5) * 1.45;
  final chips = math.max(40.0, 20 + scaler.scale(14) * 1.25);
  return field + 12 + (filters && !_besideFilters(context) ? chips + 10 : 0);
}

bool _besideFilters(BuildContext context) =>
    context.window.short && !context.window.compact;

/// Search, and optionally filters, for [RidgePage.pinned].
class SearchHeader extends StatelessWidget {
  const SearchHeader({
    super.key,
    required this.field,
    this.filters,
    this.trailing,
  });

  final Widget field;
  final Widget? trailing;

  /// Builds the filters. `bleed` is true when they have a row of their own and
  /// may run to the edge of the screen.
  final Widget Function(bool bleed)? filters;

  @override
  Widget build(BuildContext context) {
    final beside = filters != null && _besideFilters(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: field),
            if (trailing != null) ...[
              const SizedBox(width: RidgeSpace.s),
              trailing!,
            ],
            if (beside) ...[
              const SizedBox(width: RidgeSpace.m),
              Expanded(child: filters!(false)),
            ],
          ],
        ),
        if (filters != null && !beside) ...[
          const SizedBox(height: 10),
          filters!(true),
        ],
      ],
    );
  }
}

/// A list with its details beside it when there is room.
///
/// A service can itself be the detail of another list, such as a guide opened
/// from the directory. Then it stays one column and opens its items over
/// itself, so there are never three panes.
class ServicePanes extends StatelessWidget {
  const ServicePanes({
    super.key,
    required this.builder,
    required this.placeholder,
  });

  /// Builds the list. `split` is true while details open beside it.
  final Widget Function(BuildContext context, bool split) builder;
  final Widget placeholder;

  @override
  Widget build(BuildContext context) {
    if (insideDetail(context)) return builder(context, false);
    final split = context.window.splits;
    return RidgeListDetail(
      placeholder: placeholder,
      list: Builder(builder: (context) => builder(context, split)),
    );
  }
}

/// Whether [context] is in a page opened from the list of another service.
bool insideDetail(BuildContext context) =>
    context.getInheritedWidgetOfExactType<RidgePane>() != null;

/// The empty side of a [ServicePanes].
class PanePlaceholder extends StatelessWidget {
  const PanePlaceholder({
    super.key,
    required this.title,
    this.message = 'It opens here, beside the list.',
  });

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        child: RidgeEmpty(title: title, message: message),
      ),
    ),
  );
}

/// Marks the row whose detail is open beside the list. For rows in a card that
/// are more than a [RidgeRow]. The button in it says `selected` itself.
class ChosenRow extends StatelessWidget {
  const ChosenRow({super.key, required this.chosen, required this.child});

  final bool chosen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fill = context.rc.neutralFill;
    return Stack(
      children: [
        Positioned(
          left: 6,
          right: 6,
          top: 6,
          bottom: 6,
          child: AnimatedContainer(
            duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
            decoration: ShapeDecoration(
              color: fill.withValues(alpha: chosen ? fill.a : 0),
              shape: ridgeShape(RidgeRadius.control),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// 12 480, the way South African pages group thousands.
String groupedNumber(int value) =>
    '$value'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '\u00a0');

/// An icon beside a line of text, growing with it.
double inlineIcon(BuildContext context, double size) =>
    size * (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 1.8);

/// How many lines a title may take. Large text gets the room it needs.
int titleLines(BuildContext context, int lines) =>
    MediaQuery.textScalerOf(context).scale(16) > 21 ? lines * 3 : lines;

/// The bookmark on a service, an answer or a book.
class SaveButton extends StatelessWidget {
  const SaveButton({
    super.key,
    required this.saved,
    required this.onTap,
    this.label = 'Save',
    this.savedLabel = 'Remove from saved',
    this.background = Colors.transparent,
  });

  final bool saved;
  final VoidCallback onTap;
  final String label;
  final String savedLabel;
  final Color? background;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    key: ValueKey(saved),
    tween: Tween(begin: context.reduceMotion || !saved ? 1 : .7, end: 1),
    duration: RidgeMotion.emphasized,
    curve: RidgeMotion.settle,
    builder: (context, scale, child) =>
        Transform.scale(scale: scale, child: child),
    child: RidgeRoundButton(
      icon: saved
          ? PhosphorIconsFill.bookmarkSimple
          : PhosphorIconsRegular.bookmarkSimple,
      label: saved ? savedLabel : label,
      color: saved ? context.rc.link : context.rc.ink3,
      background: background,
      onTap: onTap,
    ),
  );
}

/// Opens in place, with a quick fade as the space for it appears.
class Unfold extends StatelessWidget {
  const Unfold({super.key, required this.open, required this.builder});

  final bool open;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => RidgeResize(
    curve: RidgeMotion.enter,
    child: open
        ? TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: RidgeMotion.standard,
            builder: (context, opacity, child) =>
                Opacity(opacity: opacity, child: child),
            child: builder(context),
          )
        : const SizedBox(width: double.infinity),
  );
}
