import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import 'notices_page.dart';

/// The way to the notices from any header, with how many are new.
class NoticesBell extends StatelessWidget {
  const NoticesBell({super.key, required this.store, required this.color});

  final CampusStore store;

  /// The ink of the header it sits in.
  final Color color;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store.notices,
    builder: (context, _) {
      final summary = store.notices.summary;
      final count = summary.unread;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          RidgeRoundButton(
            icon: count > 0
                ? PhosphorIconsFill.bell
                : PhosphorIconsRegular.bell,
            label: summary.spoken,
            glass: true,
            color: color,
            onTap: () => ridgePush(context, NoticesPage(store: store)),
          ),
          if (count > 0)
            Positioned(
              top: -4,
              right: -4,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  // Lands again for every change of the number.
                  child: _Count(
                    count,
                    key: ValueKey(count),
                    urgent: summary.urgent,
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _Count extends StatelessWidget {
  const _Count(this.count, {super.key, required this.urgent});

  final int count;
  final bool urgent;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: context.reduceMotion ? 1 : .4, end: 1),
      duration: context.reduceMotion ? Duration.zero : RidgeMotion.emphasized,
      curve: RidgeMotion.settle,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: Container(
        height: 20,
        constraints: const BoxConstraints(minWidth: 20),
        padding: const EdgeInsets.symmetric(horizontal: 5),
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: urgent ? c.signal : c.primary,
          shape: const StadiumBorder(),
        ),
        child: Text(
          count > 9 ? '9+' : '$count',
          textScaler: TextScaler.noScaling,
          style: context.type.micro.copyWith(
            color: urgent ? c.canvas : c.onPrimary,
            height: 1,
          ),
        ),
      ),
    );
  }
}
