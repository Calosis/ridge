import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../api/amathuba/amathuba_client.dart' show AmathubaActivity;
import '../../api/amathuba/learning_api.dart';
import '../../app/campus_store.dart';
import '../../data/portal/student_models.dart';
import '../../ui/ridge_components.dart';
import '../amathuba/amathuba_updates_page.dart' show updatePage;
import '../amathuba/open_activity.dart';
import '../shuttles/timetables/timetable_page.dart';
import '../student/alert_detail_page.dart';
import 'jammie_notice_page.dart';
import 'ridge_notice.dart';

/// Opens what [notice] is about, beside the list where there is room, and marks
/// it as read.
void openNotice(BuildContext context, CampusStore store, RidgeNotice notice) {
  final feed = store.notices;
  final page = switch (notice.item) {
    // Marks itself as read, and says so when UCT did not record that.
    final CampusAlert alert => AlertDetailPage(
      alert: alert,
      portal: store.studentPortal,
      onChanged: () => unawaited(feed.inboxChanged()),
    ),
    final AmathubaUpdate update => updatePage(update, feed.amathuba),
    JammieNotice(routes: [final route]) => TimetablePage(
      route: route,
      store: store,
    ),
    final JammieNotice jammie => JammieNoticePage(notice: jammie, store: store),
    _ => null,
  };
  if (notice.source != NoticeSource.uct) unawaited(feed.markRead(notice));
  if (page != null) {
    unawaited(RidgeListDetail.open(context, page, id: notice.id));
  } else if (notice.item case final AmathubaActivity work) {
    unawaited(openActivity(context, work));
  }
}
