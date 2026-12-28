import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';

/// How Ridge looks: three small screens under the sky that is outside now.
class AppearanceCard extends StatelessWidget {
  const AppearanceCard({super.key, required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
          child: Row(
            children: [
              for (final (mode, label) in const [
                (ThemeMode.system, 'System'),
                (ThemeMode.light, 'Day'),
                (ThemeMode.dark, 'Night'),
              ])
                Expanded(
                  child: _ThemeChoice(
                    mode: mode,
                    label: label,
                    selected: store.themeMode == mode,
                    campusLight: store.campusLight,
                    onTap: () => store.setTheme(mode),
                  ),
                ),
            ],
          ),
        ),
        const _Hairline(),
        RidgeSwitchRow(
          title: 'Live sky',
          subtitle: 'The sky follows the real light in Cape Town',
          value: store.campusLight,
          onChanged: store.setCampusLight,
        ),
        const _Hairline(),
        RidgeRow(
          title: 'Distances',
          trailing: SizedBox(
            width: 124,
            child: RidgeSegment(
              value: store.miles,
              values: const {false: 'km', true: 'miles'},
              onChanged: store.setMiles,
            ),
          ),
        ),
      ],
    ),
  );
}

class _Hairline extends StatelessWidget {
  const _Hairline();

  @override
  Widget build(BuildContext context) =>
      Divider(indent: 16, color: context.rc.line.withValues(alpha: .7));
}

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({
    required this.mode,
    required this.label,
    required this.selected,
    required this.campusLight,
    required this.onTap,
  });

  final ThemeMode mode;
  final String label;
  final bool selected;
  final bool campusLight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final duration = context.motion(RidgeMotion.quick);
    return Semantics(
      container: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: RidgePress(
        label: label,
        haptic: true,
        focusRadius: RidgeRadius.card,
        onTap: onTap,
        child: Column(
          children: [
            AnimatedContainer(
              duration: duration,
              padding: const EdgeInsets.all(5),
              decoration: ShapeDecoration(
                shape: ridgeShape(
                  RidgeRadius.control + 5,
                  side: BorderSide(
                    color: selected
                        ? c.primary
                        : c.primary.withValues(alpha: 0),
                    width: 2.5,
                  ),
                ),
              ),
              child: AspectRatio(
                aspectRatio: .8,
                child: ClipPath(
                  clipper: ShapeBorderClipper(
                    shape: ridgeShape(RidgeRadius.control),
                  ),
                  child: _Still(
                    // Drawn again only when it would look different.
                    key: ValueKey((
                      campusLight,
                      ClockScope.now(context).hour,
                      Theme.of(context).brightness,
                    )),
                    child: _preview(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                RidgeResize(
                  duration: duration,
                  alignment: Alignment.center,
                  child: selected
                      ? Padding(
                          padding: const EdgeInsets.only(right: 5),
                          child: Icon(
                            PhosphorIconsFill.checkCircle,
                            size: 16,
                            color: c.primary,
                          ),
                        )
                      : const SizedBox(height: 16),
                ),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.label.copyWith(
                      color: selected ? c.ink : c.ink2,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _preview() => switch (mode) {
    ThemeMode.light => _MiniToday(Brightness.light, campusLight),
    ThemeMode.dark => _MiniToday(Brightness.dark, campusLight),
    ThemeMode.system => Stack(
      fit: StackFit.expand,
      children: [
        _MiniToday(Brightness.light, campusLight),
        ClipPath(
          clipper: const _Diagonal(),
          child: _MiniToday(Brightness.dark, campusLight),
        ),
      ],
    ),
  };
}

/// Draws [child] once. Four whole skies, each in its small window, are too much
/// to draw again whenever the page around them moves.
class _Still extends StatefulWidget {
  const _Still({super.key, required this.child});

  final Widget child;

  @override
  State<_Still> createState() => _StillState();
}

class _StillState extends State<_Still> {
  final _always = SnapshotController(allowSnapshotting: true);

  @override
  void dispose() {
    _always.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SnapshotWidget(
      controller: _always,
      autoresize: true,
      child: widget.child,
    ),
  );
}

/// The lower right half, for the choice that is both.
class _Diagonal extends CustomClipper<Path> {
  const _Diagonal();

  @override
  Path getClip(Size size) => Path()
    ..moveTo(size.width * .72, 0)
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height)
    ..lineTo(size.width * .28, size.height)
    ..close();

  @override
  bool shouldReclip(_Diagonal old) => false;
}

/// Today, a tenth of its size: the real sky, a card with a class in it, a dock.
class _MiniToday extends StatelessWidget {
  const _MiniToday(this.brightness, this.campusLight);

  final Brightness brightness;
  final bool campusLight;

  static const _shrunk = 3.4;

  static final _themes = {
    for (final brightness in Brightness.values)
      brightness: ridgeTheme(brightness),
  };

  @override
  Widget build(BuildContext context) => Theme(
    data: _themes[brightness]!,
    // A still picture: the clouds only move on the real pages.
    child: TickerMode(
      enabled: false,
      child: Builder(
        builder: (context) {
          final c = context.rc;
          Widget bar(double width, Color color, {double height = 4}) =>
              FractionallySizedBox(
                widthFactor: width,
                child: Container(
                  height: height,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(height),
                  ),
                ),
              );
          Widget card(List<Widget> lines) => Container(
            margin: const EdgeInsets.fromLTRB(9, 0, 9, 6),
            padding: const EdgeInsets.all(8),
            decoration: ShapeDecoration(
              color: c.surface,
              shape: ridgeShape(
                RidgeRadius.tag,
                side: BorderSide(color: c.line.withValues(alpha: .6)),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 5,
              children: [
                for (final line in lines)
                  Align(alignment: Alignment.centerLeft, child: line),
              ],
            ),
          );
          return ColoredBox(
            color: c.canvas,
            child: LayoutBuilder(
              builder: (context, box) => Column(
                children: [
                  // The header as it is on a phone, made small, so the sun
                  // keeps its size next to the mountain.
                  SizedBox(
                    width: box.maxWidth,
                    height: box.maxHeight * .52,
                    child: FittedBox(
                      child: SizedBox(
                        width: box.maxWidth * _shrunk,
                        child: CampusLandscape(
                          date: ClockScope.now(context),
                          height: box.maxHeight * .52 * _shrunk,
                          campusLight: campusLight,
                          child: const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      maxHeight: double.infinity,
                      child: Column(
                        children: [
                          card([bar(.62, c.ink, height: 5), bar(.42, c.ink3)]),
                          card([bar(.5, c.ink, height: 5), bar(.7, c.ink3)]),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
