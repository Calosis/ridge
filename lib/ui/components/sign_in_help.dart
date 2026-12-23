import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/screen_privacy.dart';
import '../../theme/ridge_theme.dart';
import 'ridge_sign_in.dart';

/// What to type as the username, for the frame around UCT's own sign-in page.
///
/// This is the only place in Ridge with the two usernames: they help while
/// somebody types, and are noise everywhere else. [builder] gets null as long
/// as UCT does not ask. With an earlier sign-in the pages go by on their own.
class SignInHelp extends StatefulWidget {
  const SignInHelp({
    super.key,
    required this.account,
    required this.host,
    required this.builder,
  });

  final RidgeAccount account;

  /// The site whose page has finished loading. Null while one is on its way.
  final String? host;
  final Widget Function(BuildContext context, Widget? help) builder;

  /// A page that stands for this long waits for somebody to type.
  static const patience = Duration(milliseconds: 700);

  @override
  State<SignInHelp> createState() => _SignInHelpState();
}

class _SignInHelpState extends State<SignInHelp> {
  Timer? _wait;
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    _look();
  }

  @override
  void didUpdateWidget(SignInHelp old) {
    super.didUpdateWidget(old);
    if (old.host != widget.host) _look();
  }

  void _look() {
    _wait?.cancel();
    final host = widget.host;
    // Between the page for the name and the one for the password it stays.
    if (host == null) return;
    if (!isPasswordAddress(host)) {
      _asked = false;
    } else if (!_asked) {
      _wait = Timer(SignInHelp.patience, () => setState(() => _asked = true));
    }
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final typing = media.viewInsets.bottom > 0;
    // With a keyboard open on a small screen, the form needs every line.
    final room =
        media.size.height -
        media.viewPadding.vertical -
        media.viewInsets.bottom;
    return widget.builder(
      context,
      !_asked || room < 420
          ? null
          : Align(
              alignment: AlignmentDirectional.centerStart,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Usernames(widget.account),
                  if (!typing) ...[
                    const SizedBox(height: RidgeSpace.s),
                    Text(
                      'Ridge doesn’t read or save your password.',
                      style: context.type.meta,
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _Usernames extends StatelessWidget {
  const _Usernames(this.account);

  final RidgeAccount account;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 3,
    children: [
      for (final (who, number, domain) in [
        ('Student', 'studentnumber', account.student),
        ('Staff', 'staffnumber', account.staff),
      ])
        MergeSemantics(
          child: Wrap(
            spacing: RidgeSpace.s,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Wide enough for the longer word, so that both line up.
              ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: MediaQuery.textScalerOf(context).scale(54),
                ),
                child: Text(who, style: context.type.meta),
              ),
              Text.rich(
                TextSpan(
                  text: number,
                  style: context.type.code.copyWith(color: context.rc.ink2),
                  children: [
                    TextSpan(
                      // Large text may break the line here and nowhere else.
                      text: '\u200B$domain',
                      style: TextStyle(
                        color: context.rc.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    ],
  );
}
