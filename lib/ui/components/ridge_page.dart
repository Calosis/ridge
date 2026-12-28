import 'dart:math' as math;

import 'package:flutter/rendering.dart'
    show OverScrollHeaderStretchConfiguration;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../data/campus/campus_weather.dart';
import '../../theme/ridge_theme.dart';
import '../campus_landscape.dart';
import '../ridge_motion.dart';
import '../ridge_navigation.dart';
import '../ridge_refresh.dart';
import 'ridge_adaptive.dart';
import 'ridge_buttons.dart';
import 'ridge_messages.dart';
import 'ridge_cover.dart';
import 'ridge_press.dart';

/// The sky every tab shares, so the weather and time of day agree everywhere.
class RidgeSkyScope extends InheritedWidget {
  const RidgeSkyScope({
    super.key,
    required this.weather,
    required this.campusLight,
    required super.child,
  });

  final CampusWeatherKind? weather;
  final bool campusLight;

  static RidgeSkyScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RidgeSkyScope>();

  @override
  bool updateShouldNotify(RidgeSkyScope old) =>
      old.weather != weather || old.campusLight != campusLight;
}

/// Page margins that keep a readable column on wide screens.
EdgeInsets ridgeGutters(
  BuildContext context, {
  double max = RidgeSpace.maxContent,
}) {
  final width = MediaQuery.sizeOf(context).width;
  final side = math.max(RidgeSpace.gutter, (width - max) / 2);
  // On its side, a phone has a camera or rounded corners in the margin.
  final safe = MediaQuery.paddingOf(context);
  return EdgeInsets.only(
    left: math.max(side, safe.left + RidgeSpace.m),
    right: math.max(side, safe.right + RidgeSpace.m),
  );
}

/// Every pushed screen. Back button, a large title that folds into the bar,
/// optional controls that stay pinned under it, and the page's content.
///
/// Give it [children] for ordinary pages (they get the page margins and the
/// entrance cascade) or [slivers] for long lists. Slivers supply their own
/// margins with [ridgeGutters].
class RidgePage extends StatelessWidget {
  const RidgePage({
    super.key,
    required this.title,
    this.children = const [],
    this.slivers,
    this.subtitle,
    this.actions = const [],
    this.pinned,
    this.pinnedHeight = 60,
    this.paint,
    this.header,
    this.controller,
    this.onRefresh,
    this.refreshLabel = 'Refreshing',
    this.refreshing = false,
    this.bottomBar,
    this.onBack,
    this.close = false,
    this.animateContent = true,
    this.longTitle = false,
    this.onTitleTap,
    this.titleTapLabel,
    this.scrollKey,
    this.seed,
    this.scene,
    this.maxWidth = RidgeSpace.maxContent,
  }) : assert(scene == null || paint != null, 'A scene stands on its paint'),
       _landscape = false,
       pinnedRise = 0,
       view = null;

  /// A dock tab: the shared landscape behind the title, no back button, and
  /// room for the dock at the end.
  const RidgePage.tab({
    super.key,
    required this.title,
    this.children = const [],
    this.slivers,
    this.subtitle,
    this.actions = const [],
    this.pinned,
    this.pinnedHeight = 60,
    this.pinnedRise = 0,
    this.controller,
    this.onRefresh,
    this.refreshLabel = 'Refreshing',
    this.view,
    this.onTitleTap,
    this.titleTapLabel,
    this.scrollKey,
    this.maxWidth = RidgeSpace.maxContent,
  }) : _landscape = true,
       seed = null,
       scene = null,
       paint = null,
       header = null,
       bottomBar = null,
       onBack = null,
       close = false,
       longTitle = false,
       refreshing = false,
       animateContent = true;

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final List<Widget>? slivers;

  /// Up to three [RidgeRoundButton]s.
  final List<Widget> actions;

  /// Filters, segments or search that must stay reachable while scrolling.
  final Widget? pinned;
  final double pinnedHeight;

  /// How far [pinned] stands in the landscape above it. It is a card then, and
  /// brings its own ground.
  final double pinnedRise;

  /// Paint the header in a course or route colour.
  final RidgePaint? paint;

  /// Chooses the stretch of ridge in a painted header, such as a course code,
  /// so that it matches that course's [RidgeCover]. Defaults to the title.
  final String? seed;

  /// Painted behind the title in place of the ridge of [paint], such as the
  /// scene of a course.
  final RidgeHeaderScene? scene;

  /// Extra content under the title, folding away with it, such as a
  /// [RidgeByline].
  final PreferredSizeWidget? header;
  final ScrollController? controller;
  final Future<void> Function()? onRefresh;
  final String refreshLabel;
  final bool refreshing;

  /// Stays above the keyboard and the system inset. See [RidgeActionBar].
  final Widget? bottomBar;
  final VoidCallback? onBack;

  /// Shows a close button instead of back, for modal pages.
  final bool close;
  final bool animateContent;

  /// For titles other people wrote: subjects, notices, discussions. Sets them
  /// smaller and gives them room to be read in full.
  final bool longTitle;

  /// Makes the title a control, marked with a caret, such as a folder switcher.
  final VoidCallback? onTitleTap;

  /// What a screen reader announces for [onTitleTap]. Defaults to the title.
  final String? titleTapLabel;

  /// Identifies the page when [title] changes while it is open, such as a
  /// month, so that it keeps its scroll position. Defaults to the title.
  final String? scrollKey;

  /// How wide the title and content may get. Use [RidgeSpace.maxWide] when
  /// the content uses [RidgeColumns], and pass the same value to
  /// [ridgeGutters] in slivers.
  final double maxWidth;

  /// Which part of the panorama a tab looks at.
  final LandscapeView? view;
  final bool _landscape;

  @override
  Widget build(BuildContext context) {
    final gutters = ridgeGutters(context, max: maxWidth);
    final bottom =
        (_landscape ? RidgeDock.contentClearance : RidgeSpace.xl) +
        (bottomBar == null ? MediaQuery.paddingOf(context).bottom : 0);
    Widget body = CustomScrollView(
      key: PageStorageKey('ridge-page-${scrollKey ?? title}'),
      controller: controller,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        RidgeHeader(
          title: title,
          titleLines: _landscape ? 1 : 3,
          longTitle: longTitle,
          onTitleTap: onTitleTap,
          titleTapLabel: titleTapLabel,
          subtitle: subtitle,
          actions: actions,
          pinned: pinned,
          pinnedHeight: pinnedHeight,
          pinnedRise: pinnedRise,
          paint: paint,
          seed: seed,
          scene: scene,
          header: header,
          landscape: _landscape,
          maxWidth: maxWidth,
          view: view,
          close: close,
          onBack: _landscape
              ? null
              : onBack ??
                    (RidgePane.isRoot(context)
                        ? null
                        : () => Navigator.maybePop(context)),
        ),
        if (slivers != null)
          ...slivers!
        else
          SliverPadding(
            padding: gutters.copyWith(
              top: _landscape ? RidgeSpace.l : RidgeSpace.s,
            ),
            sliver: SliverList.list(children: ridgeCascade(children)),
          ),
        SliverToBoxAdapter(child: SizedBox(height: bottom)),
      ],
    );
    if (!animateContent) {
      body = RidgeMotionScope(active: true, immediate: true, child: body);
    }
    if (onRefresh != null) {
      body = RidgeRefresh(
        onRefresh: onRefresh!,
        refreshing: refreshing,
        refreshLabel: refreshLabel,
        child: body,
      );
    }
    if (_landscape) return body;
    return Scaffold(
      // The same shape with and without a bar, so that one that appears once the
      // page has loaded does not rebuild the page.
      body: Column(
        children: [
          Expanded(child: body),
          if (bottomBar != null) RidgeToastFloor(child: bottomBar!),
        ],
      ),
    );
  }
}

/// A picture behind the title and the byline of a painted header. It reaches
/// from the top of the screen to the end of the header, moves with the title
/// and slides away under the bar.
///
/// A phone on its side has no room for it and keeps the cut paper.
@immutable
class RidgeHeaderScene {
  const RidgeHeaderScene({required this.height, required this.builder});

  /// What the picture needs for itself, below all words.
  final double height;

  /// Paints it as large as the box it gets. Everything above [clear] has words
  /// on it and shows only the calm ground of the header's paint, so that they
  /// reach 4.5:1 on each of its pixels.
  final Widget Function(BuildContext context, double clear) builder;
}

/// The folding header as a sliver, for pages that build their own scroll view.
class RidgeHeader extends StatelessWidget {
  const RidgeHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.pinned,
    this.pinnedHeight = 60,
    this.pinnedRise = 0,
    this.paint,
    this.header,
    this.landscape = false,
    this.view,
    this.close = false,
    this.onBack,
    this.titleLines = 3,
    this.longTitle = false,
    this.onTitleTap,
    this.titleTapLabel,
    this.seed,
    this.scene,
    this.maxWidth = RidgeSpace.maxContent,
  }) : assert(scene == null || paint != null, 'A scene stands on its paint');

  final String title;
  final String? seed;
  final RidgeHeaderScene? scene;
  final double maxWidth;
  final int titleLines;
  final bool longTitle;
  final VoidCallback? onTitleTap;
  final String? titleTapLabel;

  int get _lines => landscape
      ? 1
      : longTitle
      ? 8
      : titleLines;

  TextStyle _style(BuildContext context) =>
      longTitle ? context.type.heading : context.type.title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? pinned;
  final double pinnedHeight;

  /// See [RidgePage.pinnedRise].
  final double pinnedRise;
  final RidgePaint? paint;
  final PreferredSizeWidget? header;
  final bool landscape;
  final LandscapeView? view;
  final bool close;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) =>
      SliverPersistentHeader(pinned: true, delegate: _delegate(context));

  /// How this header folds here, for a page that draws it outside a scroll
  /// view, above sections that scroll by themselves.
  RidgeHeaderFold foldOf(BuildContext context) =>
      RidgeHeaderFold._(_delegate(context));

  _HeaderDelegate _delegate(BuildContext context) {
    final gutters = ridgeGutters(context, max: maxWidth);
    final width = math.max(
      0.0,
      MediaQuery.sizeOf(context).width - gutters.horizontal,
    );
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
    Size measure(String text, TextStyle style, int maxLines, double width) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: maxLines,
        ellipsis: '…',
      )..layout(maxWidth: width);
      final size = painter.size;
      painter.dispose();
      return size;
    }

    final titleSize = measure(
      title,
      _style(context),
      _lines,
      math.max(0, width - (onTitleTap == null ? 0 : 28)),
    );
    final subtitleSize = subtitle == null
        ? Size.zero
        : measure(subtitle!, context.type.meta, 2, width);
    return _HeaderDelegate(
      page: this,
      top: MediaQuery.paddingOf(context).top,
      gutters: gutters,
      scaler: scaler,
      titleHeight: titleSize.height,
      titleWidth: titleSize.width,
      subtitleHeight: subtitle == null ? 0 : 5 + subtitleSize.height,
      subtitleWidth: subtitleSize.width,
      colors: context.rc,
      sky: landscape ? RidgeSkyScope.maybeOf(context) : null,
      reduced: context.reduceMotion,
      short: context.window.short,
    );
  }
}

/// See [RidgeHeader.foldOf].
class RidgeHeaderFold {
  const RidgeHeaderFold._(this._delegate);

  final _HeaderDelegate _delegate;

  /// Full height, with the status bar inset.
  double get open => _delegate.maxExtent;

  /// The bar that always stays, with the inset.
  double get folded => _delegate.minExtent;

  /// The header at [height], which is kept between [folded] and [open].
  Widget at(BuildContext context, double height) {
    final shown = height.clamp(folded, open);
    return SizedBox(
      height: shown,
      child: _delegate.build(context, open - shown, shown <= folded),
    );
  }
}

class _HeaderDelegate extends SliverPersistentHeaderDelegate {
  _HeaderDelegate({
    required this.page,
    required this.top,
    required this.gutters,
    required this.scaler,
    required this.titleHeight,
    required this.titleWidth,
    required this.subtitleHeight,
    required this.subtitleWidth,
    required this.colors,
    required this.sky,
    required this.reduced,
    required this.short,
  });

  static const bar = 56.0;

  final RidgeHeader page;
  final double top;
  final EdgeInsets gutters;
  final TextScaler scaler;
  final double titleHeight;
  final double titleWidth;
  final double subtitleHeight;
  final double subtitleWidth;
  final RidgeColors colors;
  final RidgeSkyScope? sky;
  final bool reduced;
  final bool short;

  double get _pinned => page.pinned == null ? 0 : page.pinnedHeight;

  RidgeHeaderScene? get _scene => short ? null : page.scene;

  /// Space between the bar and the pinned controls when fully open.
  double get _fold => page.landscape
      ? short
            ? 52 + subtitleHeight
            : math.max(96, titleHeight + subtitleHeight + 58)
      : titleHeight +
            subtitleHeight +
            14 +
            (page.header?.preferredSize.height ?? 0) +
            (_scene?.height ?? 0);

  @override
  double get minExtent => top + bar + _pinned;

  @override
  double get maxExtent => minExtent + _fold;

  @override
  OverScrollHeaderStretchConfiguration? get stretchConfiguration =>
      OverScrollHeaderStretchConfiguration();

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) =>
      LayoutBuilder(
        builder: (context, box) {
          final stretch = math.max(0.0, box.maxHeight - maxExtent);
          // The words are gone before the scene below them is.
          final fold = (shrink / (_fold - (_scene?.height ?? 0))).clamp(
            0.0,
            1.0,
          );
          return page.landscape
              ? _landscape(context, box.maxHeight, shrink, stretch, fold)
              : _plain(context, shrink, stretch, fold);
        },
      );

  /// What a title beside the actions has to leave free.
  double get _actionsWidth => page.actions.isEmpty
      ? 0
      : page.actions.length * (44 + RidgeSpace.s) + RidgeSpace.xs;

  Widget _actions(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: RidgeSpace.s,
    children: page.actions,
  );

  /// The title, or the title as a button when the page gives it an action.
  Widget _titleControl(
    Widget text, {
    required double caret,
    Color? color,
    double minHeight = 0,
  }) {
    final onTap = page.onTitleTap;
    if (onTap == null) return _heading(text);
    return Semantics(
      container: true,
      header: true,
      child: RidgePress(
        label: page.titleTapLabel ?? page.title,
        onTap: onTap,
        haptic: true,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: text),
              const SizedBox(width: 8),
              Icon(
                PhosphorIconsBold.caretDown,
                size: caret,
                color: color ?? colors.ink3,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _heading(Widget child) => Semantics(
    header: true,
    label: page.title,
    child: ExcludeSemantics(child: child),
  );

  Widget _plain(
    BuildContext context,
    double shrink,
    double stretch,
    double fold,
  ) {
    final paint = page.paint;
    final scene = _scene;
    final background = paint?.solid ?? colors.canvas;
    final ink = paint?.onSolid ?? colors.ink;
    final ink2 = paint?.onSolid2 ?? colors.ink2;
    final night = context.isNight;
    final large = 1 - const Interval(.25, .85).transform(fold);
    final small = const Interval(.62, 1, curve: Curves.easeOut).transform(fold);
    final button = page.close
        ? PhosphorIconsRegular.x
        : PhosphorIconsRegular.arrowLeft;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          (paint != null || night
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              ),
      child: ColoredBox(
        color: background,
        child: ClipRect(
          child: Stack(
            children: [
              // The picture moves with the title and slides under the bar.
              if (scene != null)
                Positioned(
                  left: 0,
                  right: 0,
                  top: stretch - shrink,
                  height: top + bar + _fold,
                  child: ExcludeSemantics(
                    child: RepaintBoundary(
                      child: scene.builder(
                        context,
                        top + bar + _fold - scene.height,
                      ),
                    ),
                  ),
                )
              else if (paint != null)
                Positioned(
                  left: 0,
                  right: 0,
                  top: top + bar - shrink,
                  height: _fold,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: RidgeCutPaper(
                        paint.solid,
                        RidgeCover.cropFor(page.seed ?? page.title),
                      ),
                    ),
                  ),
                ),
              // The large title scrolls away under the bar.
              Positioned(
                left: gutters.left,
                right: gutters.right,
                top: top + bar + 2 - shrink,
                height: _fold,
                child: Opacity(
                  opacity: large,
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    maxHeight: double.infinity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _titleControl(
                          Text(
                            page.title,
                            maxLines: page._lines,
                            overflow: TextOverflow.ellipsis,
                            textScaler: scaler,
                            style: page._style(context).copyWith(color: ink),
                          ),
                          caret: 18,
                        ),
                        if (page.subtitle != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Text(
                              page.subtitle!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textScaler: scaler,
                              style: context.type.meta.copyWith(color: ink2),
                            ),
                          ),
                        if (page.header != null)
                          SizedBox(
                            height: page.header!.preferredSize.height,
                            width: double.infinity,
                            child: page.header,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: top + bar,
                child: ColoredBox(
                  // The scene goes on behind an open bar.
                  color: scene == null
                      ? background
                      : background.withValues(alpha: (shrink / 16).clamp(0, 1)),
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: top,
                      left: gutters.left - 4,
                      right: gutters.right - 4,
                    ),
                    child: Row(
                      children: [
                        if (page.onBack != null)
                          RidgeRoundButton(
                            icon: button,
                            label: page.close ? 'Close' : 'Back',
                            color: ink,
                            background: paint == null
                                ? null
                                : Colors.white.withValues(alpha: .16),
                            onTap: page.onBack,
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: IgnorePointer(
                            ignoring: small < .5,
                            child: ExcludeSemantics(
                              child: Opacity(
                                opacity: small,
                                child: Transform.translate(
                                  offset: Offset(
                                    0,
                                    reduced ? 0 : 10 * (1 - small),
                                  ),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: _titleControl(
                                      Text(
                                        page.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textScaler: scaler,
                                        style: context.type.lead.copyWith(
                                          color: ink,
                                        ),
                                      ),
                                      caret: 14,
                                      minHeight: 44,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        _actions(context),
                      ],
                    ),
                  ),
                ),
              ),
              if (page.pinned != null) _pinnedArea(background),
              _hairline(fold, paint != null),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pinnedArea(Color background) => Positioned(
    key: const ValueKey('pinned'),
    left: 0,
    right: 0,
    bottom: 0,
    height: page.pinnedHeight,
    child: ColoredBox(
      color: background,
      child: Padding(
        padding: gutters,
        child: Align(alignment: Alignment.centerLeft, child: page.pinned),
      ),
    ),
  );

  Widget _hairline(double fold, bool painted) => Positioned(
    key: const ValueKey('line'),
    left: 0,
    right: 0,
    bottom: 0,
    height: 1,
    child: ColoredBox(
      color: colors.line.withValues(
        alpha: painted ? 0 : const Interval(.85, 1).transform(fold),
      ),
    ),
  );

  /// Where text and buttons sit while the header is open. The sun and the
  /// stars keep clear of them.
  List<Rect> _words(double width) {
    final title = Rect.fromLTWH(
      gutters.left,
      top + (bar - titleHeight) / 2,
      titleWidth,
      titleHeight,
    );
    return [
      title,
      if (page.subtitle != null)
        Rect.fromLTWH(
          gutters.left,
          title.bottom + 5,
          subtitleWidth,
          subtitleHeight - 5,
        ),
      if (page.actions.isNotEmpty)
        Rect.fromLTWH(
          width - gutters.right + 4 - _actionsWidth,
          top,
          _actionsWidth,
          bar,
        ),
    ];
  }

  /// The sky closes like a blind as the page scrolls; the title stays put and
  /// settles into the bar.
  Widget _landscape(
    BuildContext context,
    double height,
    double shrink,
    double stretch,
    double fold,
  ) {
    final now = ClockScope.now(context);
    final campusLight = sky?.campusLight ?? true;
    final phase = (campusLight ? CampusSky.at(now) : CampusSky.brand)
        .forAppearance(Theme.of(context).brightness)
        .forWeather(sky?.weather);
    final closed = const Interval(.35, .9).transform(fold);
    final ink = Color.lerp(phase.text, colors.ink, closed)!;
    final scale = 1 - fold * .34;
    final sceneHeight = maxExtent - _pinned + page.pinnedRise;
    final light = ink.computeLuminance() > .5;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (light ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: Colors.transparent,
          ),
      child: ColoredBox(
        color: colors.canvas,
        child: ClipRect(
          child: Stack(
            // Keyed, because the veil comes and goes while scrolling. Without
            // keys that would rebuild everything after it, and a pinned field
            // would lose its text.
            children: [
              Positioned(
                key: const ValueKey('scene'),
                left: 0,
                right: 0,
                top: stretch - shrink * .55,
                height: sceneHeight,
                // Nothing of it is seen through a closed veil.
                child: TickerMode(
                  enabled: closed < 1,
                  child: Visibility.maintain(
                    visible: closed < 1,
                    child: CampusLandscape(
                      date: now,
                      height: sceneHeight,
                      weather: sky?.weather,
                      campusLight: campusLight,
                      stretch: stretch,
                      pull: stretch.clamp(0, 100),
                      view: page.view ?? LandscapeView.today,
                      words: _words(MediaQuery.sizeOf(context).width),
                      child: const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
              if (closed > 0)
                Positioned.fill(
                  key: const ValueKey('veil'),
                  child: ColoredBox(
                    color: colors.canvas.withValues(alpha: closed),
                  ),
                ),
              // The folded title is small, so the whole bar height takes its tap.
              if (page.onTitleTap != null)
                Positioned(
                  key: const ValueKey('title-tap'),
                  left: gutters.left,
                  top: top,
                  height: bar,
                  width: (titleWidth + 26) * scale,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: page.onTitleTap,
                  ),
                ),
              Positioned(
                key: const ValueKey('title'),
                left: gutters.left,
                right: gutters.right,
                top: top + (bar - titleHeight * scale) / 2,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Transform.scale(
                            scale: scale,
                            alignment: Alignment.topLeft,
                            child: Padding(
                              padding: EdgeInsets.only(right: _actionsWidth),
                              // A tab's name shrinks before it is cut off.
                              child: SizedBox(
                                height: titleHeight,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: _titleControl(
                                    Text(
                                      page.title,
                                      maxLines: 1,
                                      textScaler: scaler,
                                      style: context.type.title.copyWith(
                                        color: ink,
                                      ),
                                    ),
                                    caret: 18,
                                    color: ink.withValues(alpha: .72),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (page.subtitle != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Opacity(
                                opacity:
                                    1 - const Interval(0, .4).transform(fold),
                                child: Text(
                                  page.subtitle!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textScaler: scaler,
                                  style: context.type.meta.copyWith(
                                    color: ink.withValues(alpha: .86),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                key: const ValueKey('actions'),
                right: gutters.right - 4,
                top: top,
                height: bar,
                child: IconTheme.merge(
                  data: IconThemeData(color: ink),
                  child: _actions(context),
                ),
              ),
              if (page.pinned != null)
                _pinnedArea(
                  page.pinnedRise > 0 ? Colors.transparent : colors.canvas,
                ),
              _hairline(fold, false),
            ],
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _HeaderDelegate old) => true;
}

/// Holds a page's main action, or a reply field, at the bottom of the screen.
class RidgeActionBar extends StatelessWidget {
  const RidgeActionBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final gutters = ridgeGutters(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.rc.canvas,
        border: Border(top: BorderSide(color: context.rc.line)),
      ),
      child: SafeArea(
        top: false,
        // The gutters already clear a camera at the side.
        left: false,
        right: false,
        minimum: const EdgeInsets.only(bottom: RidgeSpace.m),
        child: Padding(
          padding: gutters.copyWith(top: RidgeSpace.m),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    );
  }
}
