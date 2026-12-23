import 'package:flutter/widgets.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../ui/ridge_navigation.dart';
import '../services/uct_web_page.dart';
import 'amathuba_work_page.dart';

/// The id of an activity that a link or a home-screen widget wants open. Set
/// it, then show the Amathuba tab: the tab opens the activity once its work has
/// loaded and sets this back to null. The id only picks from the student's own
/// work. It never becomes part of an address.
final requestedActivity = ValueNotifier<String?>(null);

/// The Amathuba page of an activity, when it is a safe first-party address.
String? activityPage(AmathubaActivity item) {
  final uri = Uri.tryParse(item.url ?? '');
  return uri?.scheme == 'https' && uri?.host == 'amathuba.uct.ac.za'
      ? item.url
      : null;
}

/// Opens one activity from any page. Without a page of its own the list of all
/// work opens instead.
Future<void> openActivity(BuildContext context, AmathubaActivity item) =>
    ridgePush(context, switch (activityPage(item)) {
      final url? => UctWebPage(title: item.title, url: url),
      null => AmathubaWorkPage(client: AmathubaClient.instance),
    });
