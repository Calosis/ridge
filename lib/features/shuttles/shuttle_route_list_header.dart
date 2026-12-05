import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/shuttles/shuttle_departures.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart' show RidgeLoader;
import 'journeys/shuttle_journey_page.dart';
import 'shuttle_components.dart';

class ShuttleRouteListHeader extends StatelessWidget {
  const ShuttleRouteListHeader({
    super.key,
    required this.store,
    required this.search,
    required this.query,
    required this.savedOnly,
    required this.count,
    required this.now,
    required this.freshness,
    required this.refreshing,
    required this.error,
    required this.onRefresh,
    required this.onSearch,
    required this.onFilter,
  });

  final CampusStore store;
  final TextEditingController search;
  final String query;
  final bool savedOnly;
  final int count;
  final DateTime now;
  final String freshness;
  final bool refreshing;
  final String? error;
  final VoidCallback onRefresh;
  final ValueChanged<String> onSearch;
  final ValueChanged<bool> onFilter;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _JammiePlannerLink(store: store),
        const SizedBox(height: 5),
        Row(
          children: [
            SizedBox(
              width: 26,
              child: refreshing
                  ? RepaintBoundary(
                      child: RidgeLoader(width: 26, color: c.fynbos),
                    )
                  : Icon(
                      error == null
                          ? Icons.schedule_rounded
                          : Icons.cloud_off_outlined,
                      size: 17,
                      color: error == null ? c.fynbos : c.ink2,
                    ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  refreshing ? 'Refreshing Jammie' : freshness,
                  style: TextStyle(fontSize: 12.5, color: c.ink2),
                ),
              ),
            ),
            if (refreshing)
              ValueListenableBuilder(
                valueListenable: store.shuttleProgress,
                builder: (context, progress, _) => progress.total == 0
                    ? const SizedBox.shrink()
                    : Text(
                        '${progress.completed}/${progress.total}',
                        semanticsLabel:
                            '${progress.completed} of ${progress.total} timetables checked',
                        style: RidgeType.mono(size: 11, color: c.ink2),
                      ),
              ),
            IconButton(
              tooltip: 'Refresh timetable',
              onPressed: refreshing ? null : onRefresh,
              icon: const Icon(Icons.refresh_rounded, size: 20),
            ),
          ],
        ),
        if (error case final message?)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ShuttleBoardNote(
              icon: Icons.info_outline_rounded,
              text: message,
              warning: true,
            ),
          ),
        const SizedBox(height: 4),
        TextField(
          controller: search,
          onChanged: onSearch,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search_rounded, size: 22),
            hintText: 'Route or stop',
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      search.clear();
                      onSearch('');
                    },
                  ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('All routes'),
              selected: !savedOnly,
              onSelected: (_) => onFilter(false),
            ),
            ChoiceChip(
              avatar: Icon(
                savedOnly
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                size: 16,
                color: savedOnly ? c.onPrimary : c.ink2,
              ),
              label: const Text('Saved'),
              selected: savedOnly,
              onSelected: (_) => onFilter(true),
            ),
          ],
        ),
        const SizedBox(height: 11),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 5,
          children: [
            Semantics(
              header: true,
              child: Text(
                '$count ${count == 1 ? 'route' : 'routes'}',
                style: RidgeType.display(23, color: c.ink),
              ),
            ),
            Text(
              '${campusDays[now.weekday - 1]} · ${shuttleTime(now)} SAST',
              style: RidgeType.mono(size: 11, color: c.ink2),
            ),
          ],
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

class _JammiePlannerLink extends StatelessWidget {
  const _JammiePlannerLink({required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? c.ink : c.onPrimary;
    final accent = dark ? c.fynbos : RidgeColors.night.fynbos;
    return Material(
      color: dark ? c.sunk : c.primary,
      shape: ridgeShape(
        22,
        side: BorderSide(color: ink.withValues(alpha: .12)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => ShuttleJourneyPage(store: store),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 9, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final scaledTitleSize = MediaQuery.textScalerOf(context)
                      .scale(33);
                  final traceWidth = math.min(
                    91.0,
                    constraints.maxWidth - scaledTitleSize * 4 - 8,
                  );
                  return Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Find your\nJammie.',
                            style: RidgeType.display(33, color: ink),
                          ),
                        ),
                      ),
                      if (traceWidth >= 42) ...[
                        const SizedBox(width: 8),
                        SizedBox(
                          width: traceWidth,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _JammieTrace(ink: ink, accent: accent),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
              Divider(color: ink.withValues(alpha: .22), height: 1),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 49),
                child: Row(
                  children: [
                    Icon(Icons.alt_route_rounded, color: accent, size: 20),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          'Where do you want to go?',
                          style: TextStyle(
                            color: ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    Icon(Icons.arrow_forward_rounded, color: ink, size: 19),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JammieTrace extends StatelessWidget {
  const _JammieTrace({required this.ink, required this.accent});

  final Color ink;
  final Color accent;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: 91,
      height: 85,
      child: RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: context.reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 850),
          curve: Curves.easeInOutCubic,
          child: Icon(Icons.directions_bus_rounded, size: 17, color: ink),
          builder: (context, progress, child) => Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _JammieTracePainter(ink, accent, progress),
                ),
              ),
              Positioned(
                right: 0,
                top: 5,
                child: Container(
                  width: 33,
                  height: 33,
                  decoration: BoxDecoration(
                    color: ink.withValues(alpha: .10),
                    shape: BoxShape.circle,
                    border: Border.all(color: accent.withValues(alpha: .55)),
                  ),
                  child: child,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _JammieTracePainter extends CustomPainter {
  const _JammieTracePainter(this.ink, this.accent, this.progress);

  final Color ink;
  final Color accent;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const start = Offset(9, 66);
    final route = Path()
      ..moveTo(start.dx, start.dy)
      ..lineTo(38, 66)
      ..quadraticBezierTo(48, 66, 48, 56)
      ..lineTo(48, 32)
      ..quadraticBezierTo(48, 21.5, 58, 21.5);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2;
    final metric = route.computeMetrics().single;
    canvas.drawPath(route, track..color = ink.withValues(alpha: .28));
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      track..color = accent,
    );
    canvas.drawCircle(start, 5, track);
    canvas.drawCircle(const Offset(48, 48), 3, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(_JammieTracePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.ink != ink ||
      oldDelegate.accent != accent;
}
