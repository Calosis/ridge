import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_refresh.dart';
import '../../ui/ridge_skeleton.dart';
import 'learning_blank.dart';
import 'learning_course_components.dart';

final learningOrigin = Uri.https('amathuba.uct.ac.za');

/// What a page without anything to show says about [e].
String learningError(Object e) => troubleWords(e, who: 'Amathuba');

/// The student asked for something newer in vain. What is on the page stays.
void showLearningTrouble(
  BuildContext context,
  Object e, {
  required VoidCallback onRetry,
}) => showRidgeTrouble(context, e, who: 'Amathuba', onRetry: onRetry);

/// Loads one Amathuba resource and shows it: as a section of the course page
/// when [embedded], otherwise as a page of its own.
///
/// What has loaded stays on screen while it is refreshed and when a refresh
/// fails: a toast says so to whoever asked for it. A failure never reads as
/// "nothing here".
class LearningLoad<T> extends StatefulWidget {
  const LearningLoad({
    super.key,
    required this.title,
    required this.load,
    required this.content,
    this.loadInitial,
    this.initialData,
    this.pending,
    this.embedded = false,
    this.above,
    this.errorAction,
    this.initialLoading,
    this.padding = coursePagePadding,
    this.titleOf,
    this.subtitle,
    this.paint,
    this.seed,
    this.header,
    this.scene,
    this.longTitle = false,
    this.pinnedOf,
    this.pinnedHeight = 60,
    this.maxWidth = RidgeSpace.maxContent,
  });

  final String title;
  final Future<T> Function() load;
  final Future<T> Function()? loadInitial;
  final List<Widget> Function(T) content;
  final T? initialData;
  final Future<T>? pending;
  final bool embedded;

  /// Stands before the content, and does not wait for it.
  final Widget? above;

  /// The way to the same thing on Amathuba, as a bare row.
  final Widget? errorAction;
  final Widget? initialLoading;

  /// Only used when [embedded]. A page brings its own margins.
  final EdgeInsetsGeometry padding;

  // The rest describes the page around the content.

  /// A better title once the content is known.
  final String Function(T)? titleOf;
  final String? subtitle;
  final RidgePaint? paint;

  /// The course's seed, so a painted header shows its stretch of the ridge.
  final String? seed;
  final PreferredSizeWidget? header;

  /// The world of the course, behind the title. It needs a [paint].
  final RidgeHeaderScene? scene;
  final bool longTitle;

  /// Controls that stay under the title. Null data while it is loading.
  final Widget Function(T?)? pinnedOf;
  final double pinnedHeight;
  final double maxWidth;

  @override
  State<LearningLoad<T>> createState() => _LearningLoadState<T>();
}

class _LearningLoadState<T> extends State<LearningLoad<T>>
    with AutomaticKeepAliveClientMixin {
  late T? data = widget.initialData;
  bool loading = false;
  String? error;

  @override
  void initState() {
    super.initState();
    if (data == null || widget.pending != null) {
      refresh(pending: widget.pending, initial: true);
    }
  }

  @override
  bool get wantKeepAlive => widget.embedded;

  Future<void> refresh({Future<T>? pending, bool initial = false}) async {
    if (loading) return;

    setState(() {
      loading = true;
      error = null;
    });
    try {
      final load = initial ? widget.loadInitial ?? widget.load : widget.load;
      final result = await (pending ?? load());
      if (mounted) setState(() => data = result);
    } catch (e) {
      if (!mounted) return;
      if (data == null) {
        setState(() => error = learningError(e));
      } else if (!initial) {
        showLearningTrouble(
          context,
          e,
          onRetry: () {
            if (mounted) refresh();
          },
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  List<Widget> _children() => [
    ?widget.above,
    if (error case final message?)
      Padding(
        padding: EdgeInsets.only(top: widget.embedded ? 0 : RidgeSpace.l),
        child: LearningBlank.failed(
          message,
          onRetry: refresh,
          doors: [?widget.errorAction],
        ),
      ),
    if (data case final data?)
      ...widget.content(data)
    else if (loading)
      widget.initialLoading ?? const RidgeLoadingCards(count: 2),
  ];

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final refreshing = loading && data != null;
    if (!widget.embedded) {
      return RidgePage(
        title: data == null
            ? widget.title
            : widget.titleOf?.call(data as T) ?? widget.title,
        subtitle: widget.subtitle,
        scrollKey: widget.title,
        paint: widget.paint,
        seed: widget.seed,
        header: widget.header,
        scene: widget.scene,
        longTitle: widget.longTitle,
        pinned: widget.pinnedOf?.call(data),
        pinnedHeight: widget.pinnedHeight,
        maxWidth: widget.maxWidth,
        onRefresh: refresh,
        refreshing: refreshing,
        children: _children(),
      );
    }

    return RidgeRefresh(
      onRefresh: refresh,
      refreshing: refreshing,
      refreshLabel: 'Refreshing',
      child: ListView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: widget.padding,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: ridgeCascade(_children()),
      ),
    );
  }
}
