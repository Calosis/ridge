import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import 'learning_course_components.dart';

/// Gives native list tiles their own ink surface inside a Ridge card.
class LearningCard extends StatelessWidget {
  const LearningCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => RidgeCard(
    child: Material(type: MaterialType.transparency, child: child),
  );
}

final learningOrigin = Uri.https('amathuba.uct.ac.za');

Widget nativeLearningHtml(
  BuildContext context,
  String body, {
  TextStyle? textStyle,
  OnErrorBuilder? onErrorBuilder,
}) => HtmlWidget(
  body,
  textStyle: textStyle,
  baseUrl: learningOrigin,
  onErrorBuilder: onErrorBuilder,
  onTapUrl: (url) async {
    final uri = Uri.tryParse(url);
    if (uri?.scheme != 'https' && uri?.scheme != 'mailto') return false;
    await openLink(context, url);
    return true;
  },
);

String learningError(Object e) => e is AmathubaException
    ? e.message
    : 'Couldn’t reach Amathuba. Check your connection and retry.';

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
    this.errorAction,
    this.initialLoading,
    this.padding = const EdgeInsets.all(20),
  });

  final String title;
  final Future<T> Function() load;
  final Future<T> Function()? loadInitial;
  final List<Widget> Function(T) content;
  final T? initialData;
  final Future<T>? pending;
  final bool embedded;
  final Widget? errorAction;
  final Widget? initialLoading;
  final EdgeInsetsGeometry padding;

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
      if (mounted) setState(() => error = learningError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final body = SafeArea(
      top: false,
      child: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: widget.padding,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (loading)
                  if (data == null && widget.initialLoading != null)
                    widget.initialLoading!
                  else
                    const Center(child: RidgeLoader()),
                if (error case final message?) ...[
                  CourseNotice(message),
                  RidgeButton(
                    label: 'Retry',
                    onPressed: loading ? null : refresh,
                  ),
                  if (widget.errorAction != null) widget.errorAction!,
                  const SizedBox(height: 16),
                ],
              ],
            ),
            if (data != null) ...widget.content(data as T),
          ],
        ),
      ),
    );
    return widget.embedded
        ? body
        : Scaffold(
            appBar: AppBar(title: Text(widget.title)),
            body: body,
          );
  }
}
