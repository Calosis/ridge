import 'package:material_ui/material_ui.dart';

import '../../../ui/ridge_components.dart';

/// A post that somebody else wrote while the page was open. It makes room for
/// itself, once. Inside another one it comes with that one.
class LatePost extends StatefulWidget {
  const LatePost({
    super.key,
    required this.id,
    required this.seen,
    required this.child,
  });

  final String id;

  /// Owned by the page, and shared by all its posts.
  final Set<String> seen;
  final Widget child;

  @override
  State<LatePost> createState() => _LatePostState();
}

class _LatePostState extends State<LatePost> {
  late bool here;

  @override
  void initState() {
    super.initState();
    here =
        !widget.seen.add(widget.id) ||
        context.findAncestorWidgetOfExactType<LatePost>() != null;
    if (here) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => here = true);
    });
  }

  @override
  Widget build(BuildContext context) => RidgeArrival(
    stamp: here ? 'here' : null,
    child: here ? widget.child : const SizedBox(width: double.infinity),
  );
}
