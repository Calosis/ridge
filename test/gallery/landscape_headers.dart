import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/features/today/today_header.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/campus_landscape.dart';
import 'package:ridge/ui/ridge_components.dart';

import 'gallery.dart';

/// The pages that have the landscape behind their title.
enum LandscapePage {
  today('Today', LandscapeView.today),
  schedule('September', LandscapeView.schedule),
  amathuba('Amathuba', LandscapeView.amathuba),
  hub('Hub', LandscapeView.hub);

  const LandscapePage(this.title, this.view);

  final String title;
  final LandscapeView view;
}

/// The top of a real page as one of [galleryDevices] shows it.
class LandscapeHeader extends StatelessWidget {
  const LandscapeHeader(
    this.page, {
    super.key,
    required this.device,
    required this.date,
    this.brightness = Brightness.light,
    this.weather,
    this.height,
    this.still = false,
  });

  final LandscapePage page;
  final String device;
  final DateTime date;
  final Brightness brightness;
  final CampusWeatherKind? weather;

  /// How much of the page to show. The whole screen by default.
  final double? height;
  final bool still;

  @override
  Widget build(BuildContext context) {
    final (:size, :insets, :text) = galleryDevices[device]!;
    return MediaQuery(
      data: MediaQueryData(
        size: size,
        padding: insets,
        viewPadding: insets,
        textScaler: TextScaler.linear(text),
        disableAnimations: still,
      ),
      child: Theme(
        data: ridgeTheme(brightness),
        child: _ClockAt(
          date: date,
          child: RidgeSkyScope(
            weather: weather,
            campusLight: true,
            child: SizedBox(
              width: size.width,
              height: height ?? size.height,
              child: Builder(
                builder: (context) =>
                    Material(color: context.rc.canvas, child: _page()),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _page() {
    if (page == LandscapePage.today) {
      return CustomScrollView(
        slivers: [
          TodayHeader(
            name: 'Nompumelelo',
            weather: _reading,
            kind: weather,
            campusLight: true,
            bell: (color) => RidgeRoundButton(
              icon: PhosphorIconsRegular.bell,
              label: 'Notices',
              glass: true,
              color: color,
              onTap: () {},
            ),
            onSafety: () {},
            onProfile: () {},
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 1400)),
        ],
      );
    }
    return RidgePage.tab(
      title: page.title,
      subtitle: page == LandscapePage.amathuba ? 'Checked 5 min ago' : null,
      view: page.view,
      actions: [
        RidgeRoundButton(
          icon: PhosphorIconsRegular.magnifyingGlass,
          label: 'Search',
          glass: true,
          onTap: () {},
        ),
      ],
      children: const [SizedBox(height: 1400)],
    );
  }

  static final _reading = CampusWeatherController()
    ..reading = CampusWeatherReading(
      temperature: 19,
      kind: CampusWeatherKind.clear,
      observedAt: DateTime(2026, 11, 15),
    );
}

/// The campus clock, stopped at [date].
class _ClockAt extends StatefulWidget {
  const _ClockAt({required this.date, required this.child});

  final DateTime date;
  final Widget child;

  @override
  State<_ClockAt> createState() => _ClockAtState();
}

class _ClockAtState extends State<_ClockAt> {
  late final _clock = CampusClock()..value = widget.date;

  @override
  void didUpdateWidget(_ClockAt old) {
    super.didUpdateWidget(old);
    _clock.value = widget.date;
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ClockScope(clock: _clock, child: widget.child);
}
