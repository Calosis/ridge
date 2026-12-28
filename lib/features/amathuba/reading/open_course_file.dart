import 'package:flutter/widgets.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../data/documents/ridge_document.dart';
import '../../../ui/ridge_navigation.dart';
import '../../../ui/ridge_viewer.dart';
import '../amathuba_sign_in.dart';

/// Shows a picture or a file of a course in Ridge. [load] fetches it with the
/// sign-in of [client]; if that has ended, the student can sign in again there.
Future<void> openCourseFile(
  BuildContext context, {
  required AmathubaClient client,
  required String title,
  required Future<RidgeDocument> Function() load,
  VoidCallback? onSaved,
}) => ridgePush<void>(
  context,
  RidgeViewer(
    title: title,
    who: 'Amathuba',
    load: load,
    onSaved: onSaved,
    onSignIn: () => signInAgain(context, client),
  ),
);
