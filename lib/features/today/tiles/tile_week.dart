import 'package:material_ui/material_ui.dart';

import '../../../app/campus_store.dart';
import '../../../core/week/week_ahead.dart';
import '../../../core/week/week_source.dart';
import '../../../core/week/week_words.dart';
import '../../../data/personal/personal_models.dart'
    show campusDay, campusInstant;
import '../../../data/schedule/campus_briefing.dart';
import '../../../ui/landscape/scene_light.dart';
import '../../../ui/landscape/week/week_bay.dart';
import 'tile_frame.dart';

/// The week that is about to begin, from Sunday afternoon until Monday morning:
/// a swell for every day, and what there is.
class WeekTile extends StatelessWidget {
  const WeekTile({
    super.key,
    required this.week,
    required this.now,
    required this.light,
    required this.onTap,
  });

  final WeekAhead week;

  /// Campus time.
  final DateTime now;
  final SceneLight light;
  final VoidCallback onTap;

  /// The week to show at the campus time [now]. Null at any other time, and
  /// when there is as little to say as for the notification.
  static WeekAhead? of(
    CampusStore store,
    CampusBriefing briefing,
    DateTime now,
  ) {
    final early = now.weekday == DateTime.monday && now.hour < 10;
    if (!early && (now.weekday != DateTime.sunday || now.hour < 15)) {
      return null;
    }
    final source = WeekSource(
      briefing: briefing,
      personal: store.personal,
      live: store.live,
    );
    final monday = weekAheadOf(now);
    final week = source.read(monday, at: campusInstant(now));
    return weekNotice(week, usual: source.isUsual(monday)) == null
        ? null
        : week;
  }

  @override
  Widget build(BuildContext context) {
    final (:count, :unit, :words) = weekHeadline(
      week,
      unknown: 'Ready to look at',
    );
    final title = count.isEmpty ? words : '$count $unit';
    final detail = count.isEmpty || words.isEmpty
        ? null
        : '${words[0].toUpperCase()}${words.substring(1)}';
    final day = campusDay(now).difference(week.monday).inDays;
    return TileFrame(
      name: 'Your week ahead',
      spoken: [title, ?detail].join('. '),
      onTap: onTap,
      above: ExcludeSemantics(
        child: TileScene(
          height: WeekBay.height,
          child: TileDrawing(
            duration: const Duration(milliseconds: 1800),
            curve: Curves.easeInOutSine,
            builder: (context, sailed) => CustomPaint(
              painter: WeekBay(
                heights: [for (final day in week.days) day.fullness],
                light: light,
                time: now,
                day: day < 0 ? null : day + now.hour / 24,
                sailed: sailed,
              ),
            ),
          ),
        ),
      ),
      child: TileWords(
        title,
        detail: detail == null ? null : keptTogether(detail),
        leads: true,
      ),
    );
  }
}
