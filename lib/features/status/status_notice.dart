import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/status/status_words.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import 'status_looks.dart';
import 'status_page.dart';

/// Over the notices, while something a student uses is down or will be within a
/// day. It isn't a notice to anybody, so it is never unread and never counted.
class StatusNotice extends StatelessWidget {
  const StatusNotice({super.key, required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store.status,
    builder: (context, _) {
      final alert = store.status.view.forHome;
      if (alert == null) return const SizedBox.shrink();

      final (what, time) = alertHeadline(alert, ClockScope.now(context));
      final look = alertLook(alert);
      return Padding(
        padding: const EdgeInsets.only(bottom: RidgeSpace.m),
        child: RidgeGroup(
          children: [
            RidgeRow(
              icon: look.icon,
              color: context.rc.paint(look.hue).tone,
              title: what,
              subtitle: time,
              onTap: () => ridgePush<void>(context, StatusPage(store: store)),
            ),
          ],
        ),
      );
    },
  );
}
