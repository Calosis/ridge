import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../theme/ridge_theme.dart';
import '../ridge_motion.dart';
import 'ridge_buttons.dart';

class RidgePage extends StatelessWidget {
  const RidgePage({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.actions = const [],
    this.animateContent = true,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final List<Widget> actions;
  final bool animateContent;

  @override
  Widget build(BuildContext context) {
    final content = SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
      sliver: SliverList.list(
        children: [
          if (subtitle != null) ...[
            Text(subtitle!, style: TextStyle(color: context.rc.ink2)),
            const SizedBox(height: 20),
          ],
          ...ridgeCascade(children),
        ],
      ),
    );
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 128,
            leading: Padding(
              padding: const EdgeInsets.all(6),
              child: RidgeRoundButton(
                icon: PhosphorIconsRegular.arrowLeft,
                label: 'Back',
                onTap: () => Navigator.pop(context),
              ),
            ),
            actions: actions,
            flexibleSpace: Builder(
              builder: (context) {
                final settings = context
                    .dependOnInheritedWidgetOfExactType<
                      FlexibleSpaceBarSettings
                    >()!;
                final range = settings.maxExtent - settings.minExtent;
                final expanded = range == 0
                    ? 0.0
                    : ((settings.currentExtent - settings.minExtent) / range)
                          .clamp(0.0, 1.0);
                final largeOpacity = const Interval(
                  .35,
                  1,
                  curve: Curves.easeInOut,
                ).transform(expanded);
                final smallOpacity =
                    1 -
                    const Interval(
                      0,
                      .5,
                      curve: Curves.easeInOut,
                    ).transform(expanded);
                return Semantics(
                  header: true,
                  label: title,
                  excludeSemantics: true,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Align(
                        alignment: Alignment.bottomLeft,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                          child: Opacity(
                            opacity: largeOpacity,
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: RidgeType.display(
                                40,
                                color: context.rc.ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 64),
                          child: SizedBox(
                            height: kToolbarHeight,
                            child: Center(
                              child: Opacity(
                                opacity: smallOpacity,
                                child: Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                    color: context.rc.ink,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          if (animateContent)
            content
          else
            RidgeMotionScope(active: true, immediate: true, child: content),
        ],
      ),
    );
  }
}
