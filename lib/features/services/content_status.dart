import 'package:material_ui/material_ui.dart';

import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../data/freshness.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../student/student_login_page.dart';

/// When the published UCT content on screen was last updated.
String contentAge(UctContent content) => switch (content.updatedAt) {
  null => 'Saved on this phone',
  final updated => updatedWords(uctTime(updated), uctTime(DateTime.now())),
};

/// Asks UCT for the newest copy because the student wants it, and says so when
/// that was in vain. Null when UCT would refuse: nobody is signed in, so there
/// is nothing to pull for.
Future<void> Function()? contentRefresh(
  BuildContext context,
  UctContent content,
) => content.needsAccount
    ? null
    : () async {
        await content.refresh(force: true);
        final trouble = content.trouble;
        // Without a copy the page itself says what went wrong.
        if (trouble == null || content.features.isEmpty || !context.mounted) {
          return;
        }
        showRidgeTrouble(
          context,
          trouble,
          onRetry: contentRefresh(context, content),
        );
      };

/// The quiet last line of a page of UCT content.
class ContentStatus extends StatelessWidget {
  const ContentStatus({super.key, required this.content});

  final UctContent content;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: content,
    builder: (context, _) => content.features.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.xl),
            child: RidgeUpdated(
              content.updatedAt,
              goodFor: UctContent.goodFor,
              loading: content.loading,
              onRetry: contentRefresh(context, content),
            ),
          ),
  );
}

/// In place of UCT content that this phone has no copy of. UCT gives it to
/// signed-in accounts only, so a better connection would not help.
class ContentSignIn extends StatelessWidget {
  const ContentSignIn({
    super.key,
    required this.store,
    required this.title,
    required this.again,
    required this.scene,
    required this.gives,
  });

  final CampusStore store;

  /// What signing in gives here.
  final String title;

  /// The same after UCT ended the sign-in.
  final String again;
  final DeskScene scene;
  final List<RidgeBenefit> gives;

  @override
  Widget build(BuildContext context) {
    final portal = store.studentPortal;
    final ended = portal.session == StudentSession.ended;
    return RidgeSignIn(
      title: title,
      scene: scene,
      gives: gives,
      message: ended ? again : null,
      ended: ended,
      onSignIn: () => StudentLoginPage.open(context, portal),
    );
  }
}
