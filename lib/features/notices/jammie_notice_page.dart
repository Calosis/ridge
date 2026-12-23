import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../shuttles/shuttle_components.dart';
import '../shuttles/timetables/timetable_page.dart';
import 'notice_look.dart';
import 'ridge_notice.dart';

/// The words UCT printed on several timetables, and which timetables those are.
class JammieNoticePage extends StatelessWidget {
  const JammieNoticePage({
    super.key,
    required this.notice,
    required this.store,
  });

  final JammieNotice notice;
  final CampusStore store;

  static String _day(DateTime date) =>
      '${date.day} ${campusMonths[date.month - 1]}';

  @override
  Widget build(BuildContext context) {
    final period = notice.period;
    // The student's own routes first.
    final routes = [...notice.routes]
      ..sort((a, b) {
        final saved = store.isFavorite(b.favoriteId) ? 1 : 0;
        return saved - (store.isFavorite(a.favoriteId) ? 1 : 0);
      });
    return RidgePage(
      title: printedNotice(notice.text),
      longTitle: true,
      paint: jammieNoticePaint(context, notice),
      seed: 'jammie',
      header: RidgeByline(
        name: 'Jammie',
        detail: period == null
            ? null
            : '${_day(period.start)} to ${_day(period.end)}',
        icon: jammieNoticeIcon,
      ),
      children: [
        const RidgeSection('On these timetables'),
        RidgeGroup(
          inset: 72,
          children: [
            for (final route in routes)
              RidgeRow(
                leading: ShuttleRouteBadge(route.number),
                title: route.name,
                onTap: () => ridgePush(
                  context,
                  TimetablePage(route: route, store: store),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
