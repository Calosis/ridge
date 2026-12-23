import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/documents/public_documents.dart';
import '../api/documents/public_pages.dart';
import '../app/campus_store.dart';
import '../core/screen_privacy.dart';
import '../theme/ridge_theme.dart';
import 'ridge_components.dart';
import 'ridge_viewer.dart';
import 'uct_page.dart';

/// Hosts whose links belong to an app on the phone: a chat, a call, or the way
/// there. Without that app they open over Ridge like any other page.
const _appHosts = {
  'wa.me',
  'chat.whatsapp.com',
  'api.whatsapp.com',
  't.me',
  'teams.microsoft.com',
  'teams.live.com',
  'meet.google.com',
  'maps.google.com',
  'maps.app.goo.gl',
  'maps.apple.com',
};

bool linkBelongsToApp(Uri uri) =>
    _appHosts.contains(uri.host) ||
    uri.host == 'zoom.us' ||
    uri.host.endsWith('.zoom.us') ||
    ((uri.host == 'www.google.com' || uri.host == 'google.com') &&
        uri.path.startsWith('/maps'));

/// Whether [openLink] leads out of Ridge: to a web page over it, or to another
/// app. That is what the arrow pointing out says, and nothing else has one.
bool linkLeaves(Uri link) =>
    !PublicDocuments.has(link) && !PublicPages.has(link);

/// Opens an address without leaving Ridge.
///
/// A picture, a document or a page that UCT publishes for everybody shows in
/// Ridge itself, see `RidgeViewer` and `UctPage`; [title] is what it is called
/// there. Any other web page opens over Ridge, with a cross that leads straight
/// back. Phone numbers, mail addresses, chats, calls and maps open in their own
/// app.
///
/// [outside] is for a student who asked for their browser. [asPage] is for what
/// Ridge tried and could not show: its address as a web page over Ridge.
Future<void> openLink(
  BuildContext context,
  String value, {
  String? title,
  bool outside = false,
  bool asPage = false,
}) async {
  final uri = Uri.tryParse(value);
  if (uri != null && !outside && !asPage) {
    if (PublicDocuments.has(uri)) {
      return RidgeViewer.openPublic(context, uri, title: title);
    }
    if (PublicPages.has(uri)) return UctPage.open(context, uri, title: title);
  }

  // Time on that page is not time away from Ridge.
  ScreenPrivacy.instance.openedOutside();
  try {
    if (uri == null ||
        !['https', 'tel', 'mailto', 'sms', 'geo'].contains(uri.scheme) ||
        !await _launch(uri, outside: outside)) {
      throw const FormatException();
    }
  } catch (_) {
    ScreenPrivacy.instance.openedOutside(false);
    if (!context.mounted) return;
    showRidgeToast(context, switch (uri?.scheme) {
      'tel' => 'This phone can’t make calls. The number is ${uri!.path}.',
      'sms' => 'This phone can’t send an SMS. The number is ${uri!.path}.',
      'mailto' => 'Your mail app didn’t open. The address is ${uri!.path}.',
      _ => 'The page didn’t open. Check that this phone has a browser.',
    }, icon: PhosphorIconsRegular.warningCircle);
  }
}

Future<bool> _launch(Uri uri, {required bool outside}) async {
  if (uri.scheme != 'https' || outside) {
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
  if (linkBelongsToApp(uri)) {
    try {
      if (await launchUrl(
        uri,
        mode: LaunchMode.externalNonBrowserApplication,
      )) {
        return true;
      }
    } catch (_) {
      // That app is not on this phone.
    }
  }
  return launchUrl(uri, mode: LaunchMode.inAppBrowserView);
}

String shortDate(DateTime value) =>
    '${value.day} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][value.month - 1]} ${value.year}';

/// Saves a place, route or service, or removes it from Saved.
class FavoriteButton extends StatelessWidget {
  const FavoriteButton({super.key, required this.store, required this.id});

  final CampusStore store;
  final String id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final saved = store.isFavorite(id);
      final label = saved ? 'Remove from saved' : 'Save';
      return MergeSemantics(
        child: Tooltip(
          message: label,
          child: RidgePress(
            label: label,
            haptic: true,
            depth: .88,
            focusRadius: 22,
            onTap: () => store.toggleFavorite(id),
            child: SizedBox.square(
              dimension: 44,
              child: AnimatedSwitcher(
                duration: context.reduceMotion
                    ? Duration.zero
                    : RidgeMotion.standard,
                switchInCurve: RidgeMotion.settle,
                switchOutCurve: const Interval(.6, 1),
                transitionBuilder: (child, animation) => ScaleTransition(
                  scale: Tween(begin: .6, end: 1.0).animate(animation),
                  child: FadeTransition(
                    opacity: animation.drive(
                      Animatable.fromCallback((t) => t.clamp(0.0, 1.0)),
                    ),
                    child: child,
                  ),
                ),
                child: Icon(
                  saved
                      ? PhosphorIconsFill.bookmarkSimple
                      : PhosphorIconsRegular.bookmarkSimple,
                  key: ValueKey(saved),
                  size: 21,
                  color: saved ? context.rc.link : context.rc.ink2,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
