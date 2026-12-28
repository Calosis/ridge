import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../theme/ridge_theme.dart';
import '../ridge_motion.dart';
import 'ridge_adaptive.dart';
import 'ridge_buttons.dart';
import 'ridge_press.dart';
import 'ridge_surfaces.dart';

/// One answer on a [RidgeFacts] card: "Cost", "R120".
class RidgeFact {
  const RidgeFact({
    required this.label,
    required this.value,
    this.icon,
    this.color,
    this.onTap,
    this.wide = false,
  });

  final String label;

  /// Short: a price, a time, a place, a number. A sentence is not a fact.
  final String value;
  final IconData? icon;
  final Color? color;

  /// Calls, writes, opens the map.
  final VoidCallback? onTap;

  /// Takes the full width, under the short ones: opening hours, an address.
  final bool wide;
}

/// The answer before the explanation: what it costs, where to go, until when.
///
/// Stands first on a page that explains something. Two to six facts, and only
/// what the source really says.
class RidgeFacts extends StatelessWidget {
  const RidgeFacts(this.facts, {super.key});

  final List<RidgeFact> facts;

  @override
  Widget build(BuildContext context) {
    final short = [
      for (final fact in facts)
        if (!fact.wide) fact,
    ];
    return RidgeCard(
      padding: const EdgeInsets.all(RidgeSpace.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (short.isNotEmpty)
            RidgeColumns(
              minWidth: 148,
              maxColumns: short.length == 4 ? 2 : 3,
              gap: 0,
              children: [for (final fact in short) _Fact(fact)],
            ),
          for (final fact in facts)
            if (fact.wide) _Fact(fact),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.fact);

  final RidgeFact fact;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final tone = fact.color ?? c.link;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.all(RidgeSpace.s),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (fact.icon != null) ...[
              RidgeGlyph(fact.icon!, color: tone, size: 34),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(fact.label, style: context.type.meta),
                  Text(
                    fact.value,
                    style: context.type.label.copyWith(
                      color: fact.onTap == null ? null : c.link,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (fact.onTap == null) return MergeSemantics(child: content);
    return RidgePress(onTap: fact.onTap, depth: .98, child: content);
  }
}

/// One subject inside [RidgeFolds].
class RidgeFold {
  const RidgeFold({
    required this.title,
    required this.child,
    this.summary,
    this.icon,
    this.color,
    this.leading,
    this.value,
    this.open = false,
  });

  final String title;

  /// What is inside, in one line. Hidden once it is open.
  final String? summary;
  final IconData? icon;
  final Color? color;

  /// Replaces the glyph: a parking disc, a route number. About 36 px.
  final Widget? leading;

  /// A price or a time that has to be seen without opening, such as "R150".
  final String? value;

  /// Open at first. Use it for the one subject most people came for.
  final bool open;
  final Widget child;
}

/// Subjects on one surface that open where they stand, so that a long page
/// becomes a short list to choose from. What is open stays open while the page
/// lives.
///
/// Never fold away a warning, a price or a deadline: put it in [RidgeFacts] or
/// a `RidgeNote` above.
class RidgeFolds extends StatefulWidget {
  const RidgeFolds(this.folds, {super.key});

  final List<RidgeFold> folds;

  @override
  State<RidgeFolds> createState() => _RidgeFoldsState();
}

class _RidgeFoldsState extends State<RidgeFolds> {
  late final Set<String> _open;

  Object get _place => (RidgeFolds, widget.folds.firstOrNull?.title);

  @override
  void initState() {
    super.initState();
    final saved = PageStorage.maybeOf(context)
        ?.readState(context, identifier: _place);
    _open = saved is Set<String>
        ? {...saved}
        : {
            for (final fold in widget.folds)
              if (fold.open) fold.title,
          };
  }

  void _toggle(RidgeFold fold) {
    setState(() {
      if (!_open.remove(fold.title)) _open.add(fold.title);
    });
    PageStorage.maybeOf(context)
        ?.writeState(context, {..._open}, identifier: _place);
  }

  @override
  Widget build(BuildContext context) {
    final glyphs = widget.folds.any(
      (fold) => fold.icon != null || fold.leading != null,
    );
    return RidgeCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, fold) in widget.folds.indexed) ...[
            if (index > 0)
              Divider(
                indent: glyphs ? 64 : RidgeSpace.l,
                color: context.rc.line.withValues(alpha: .7),
              ),
            _FoldView(
              fold,
              open: _open.contains(fold.title),
              onTap: () => _toggle(fold),
            ),
          ],
        ],
      ),
    );
  }
}

class _FoldView extends StatelessWidget {
  const _FoldView(this.fold, {required this.open, required this.onTap});

  final RidgeFold fold;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final duration = context.reduceMotion
        ? Duration.zero
        : RidgeMotion.standard;
    final summary = fold.summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          header: true,
          expanded: open,
          child: RidgePress(
            onTap: onTap,
            depth: .985,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: RidgeSpace.l,
                  vertical: 11,
                ),
                child: Row(
                  children: [
                    if (fold.leading ??
                            (fold.icon == null
                                ? null
                                : RidgeGlyph(
                                    fold.icon!,
                                    color: fold.color ?? c.ink2,
                                    size: 34,
                                  ))
                        case final leading?) ...[
                      leading,
                      const SizedBox(width: 14),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(fold.title, style: context.type.label),
                          RidgeResize(
                            child: open || summary == null || summary.isEmpty
                                ? const SizedBox(width: double.infinity)
                                : Text(
                                    summary,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.type.meta,
                                  ),
                          ),
                        ],
                      ),
                    ),
                    if (fold.value case final value?) ...[
                      const SizedBox(width: RidgeSpace.m),
                      Text(value, style: context.type.figure(18)),
                    ],
                    const SizedBox(width: RidgeSpace.m),
                    AnimatedRotation(
                      turns: open ? .5 : 0,
                      duration: duration,
                      curve: RidgeMotion.curve,
                      child: Icon(
                        PhosphorIconsRegular.caretDown,
                        size: 16,
                        color: c.ink3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        RidgeResize(
          child: open
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(
                    RidgeSpace.l,
                    2,
                    RidgeSpace.l,
                    18,
                  ),
                  child: RidgeEntrance(child: fold.child),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// Text someone else wrote, on a surface of its own instead of loose on the
/// page. Long text shows its beginning and "Read more".
///
/// Leave [folds] false where the text is what the student came for, such as a
/// message or a notice they opened.
class RidgeReading extends StatefulWidget {
  const RidgeReading({
    super.key,
    required this.child,
    this.title,
    this.folds = true,
  });

  /// Usually `RidgeProse`, or a page's own rendering of formatted text.
  final Widget child;
  final String? title;
  final bool folds;

  @override
  State<RidgeReading> createState() => _RidgeReadingState();
}

class _RidgeReadingState extends State<RidgeReading> {
  /// About seven lines.
  static const _height = 176.0;

  bool _long = false;
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final surface = context.rc.surface;
    final closed = widget.folds && !_open;
    final limit = MediaQuery.textScalerOf(context).scale(_height / 10) * 10;
    return RidgeCard(
      padding: EdgeInsets.fromLTRB(18, 16, 18, _long ? 6 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.title != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Semantics(
                container: true,
                header: true,
                child: Text(widget.title!, style: context.type.lead),
              ),
            ),
          RidgeResize(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                _Beginning(
                  limit: closed ? limit : double.infinity,
                  // Two hidden lines are not worth a button.
                  slack: limit * .3,
                  onLong: (long) {
                    if (mounted && closed && long != _long) {
                      setState(() => _long = long);
                    }
                  },
                  child: widget.child,
                ),
                if (_long && closed)
                  // One further than the text, so that nothing of its next line
                  // shows where both end between two pixels.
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
                            colors: [surface.withValues(alpha: 0), surface],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_long)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: RidgeButton(
                label: _open ? 'Show less' : 'Read more',
                variant: RidgeButtonStyle.quiet,
                small: true,
                onPressed: () => setState(() => _open = !_open),
              ),
            ),
        ],
      ),
    );
  }
}

/// Lays its child out in full and shows no more than [limit] of it.
class _Beginning extends SingleChildRenderObjectWidget {
  const _Beginning({
    required this.limit,
    required this.slack,
    required this.onLong,
    required super.child,
  });

  final double limit;
  final double slack;
  final ValueChanged<bool> onLong;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBeginning(limit, slack, onLong);

  @override
  void updateRenderObject(
    BuildContext context,
    // The render object is private to this file.
    // ignore: library_private_types_in_public_api
    _RenderBeginning renderObject,
  ) => renderObject.update(limit, slack, onLong);
}

class _RenderBeginning extends RenderProxyBox {
  _RenderBeginning(this._limit, this._slack, this._onLong);

  double _limit;
  double _slack;
  ValueChanged<bool> _onLong;
  bool _cut = false;
  bool? _told;

  void update(double limit, double slack, ValueChanged<bool> onLong) {
    _onLong = onLong;
    if (limit == _limit && slack == _slack) return;
    _limit = limit;
    _slack = slack;
    markNeedsLayout();
  }

  Size _fit(Size full) =>
      full.height > _limit + _slack ? Size(full.width, _limit) : full;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.constrain(
    _fit(child!.getDryLayout(constraints.copyWith(maxHeight: double.infinity))),
  );

  @override
  double computeMinIntrinsicHeight(double width) =>
      _fit(Size(width, super.computeMinIntrinsicHeight(width))).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _fit(Size(width, super.computeMaxIntrinsicHeight(width))).height;

  @override
  void performLayout() {
    child!.layout(
      constraints.copyWith(maxHeight: double.infinity),
      parentUsesSize: true,
    );
    size = constraints.constrain(_fit(child!.size));
    _cut = size.height < child!.size.height;
    if (_told == _cut || _limit.isInfinite) return;
    _told = _cut;
    final long = _cut;
    SchedulerBinding.instance.addPostFrameCallback((_) => _onLong(long));
  }

  @override
  Rect? describeApproximatePaintClip(RenderObject child) =>
      _cut ? Offset.zero & size : null;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_cut) return super.paint(context, offset);
    context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      super.paint,
    );
  }
}
