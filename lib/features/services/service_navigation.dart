import 'package:material_ui/material_ui.dart';

import '../../api/documents/public_documents.dart';
import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../amathuba/amathuba_page.dart';
import '../campus/live_campus_page.dart';
import '../clubs/clubs_page.dart';
import '../exams/exams_page.dart';
import '../mail/outlook_page.dart';
import '../practical/practical_topics.dart' show openPracticalGuide;
import '../student/student_service_page.dart';
import 'faq_page.dart';
import 'guide_page.dart';
import 'library_page.dart';
import 'news_page.dart';
import 'polls_page.dart';
import 'service_look.dart';
import 'uct_web_page.dart';

String normalizeServiceUrl(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null) return '';
  if (uri.scheme == 'http') return uri.replace(scheme: 'https').toString();
  if (uri.hasScheme) return uri.toString();

  return Uri.parse(portalOrigin).resolve(value).toString();
}

/// What the web page in Ridge cannot show: files, and what belongs to an app.
bool _needsOpenLink(Uri address) =>
    linkBelongsToApp(address) ||
    PublicDocuments.has(address) ||
    address.path.toLowerCase().endsWith('.pdf');

/// Whether [openServiceLink] leads out of Ridge. See [linkLeaves].
bool serviceLinkLeaves(String value) {
  final uri = Uri.tryParse(value);
  if (uri?.scheme == 'campusm') {
    final to = switch (uri!.host.toLowerCase()) {
      'openurl' => uri.queryParameters['url'],
      'launchapp' =>
        uri.queryParameters['android_app_url'] ??
            uri.queryParameters['ios_app_url'],
      _ => null,
    };
    return to != null && serviceLinkLeaves(to);
  }
  final address = Uri.tryParse(normalizeServiceUrl(value));
  return address?.scheme == 'https' &&
      _needsOpenLink(address!) &&
      linkLeaves(address);
}

Future<void> openServiceLink(
  BuildContext context,
  CampusStore store,
  String value, {
  String title = 'UCT service',
  Object? id,
}) async {
  final uri = Uri.tryParse(value);
  if (uri == null || value == '#') return;
  if (uri.scheme == 'campusm') {
    final action = uri.host.toLowerCase();
    final q = uri.queryParameters;
    if (action == 'openurl') {
      await openServiceLink(
        context,
        store,
        q['url'] ?? '',
        title: title,
        id: id,
      );
      return;
    }
    if (action == 'menu') {
      final f = store.content.feature(q['menucode'] ?? q['menuCode'] ?? '');
      if (f != null) await openFeature(context, store, f, id: id);
      return;
    }
    if (action == 'pocketguide') {
      final item = store.content.item(q['pg_code'] ?? '');
      if (item != null) {
        await RidgeListDetail.open(
          context,
          GuidePage(store: store, item: item),
          id: id,
        );
        return;
      }
      final f = store.content.feature(q['menu_code'] ?? '');
      if (f != null) await openFeature(context, store, f, id: id);
      return;
    }
    if (action == 'uniloc') {
      await ridgePush(
        context,
        LiveCampusPage(store: store, initialPosition: q['posCode']),
      );
      return;
    }
    if (action == 'productscreen') {
      final segments = uri.pathSegments;
      if (segments.length >= 3) {
        final page = switch (segments.first) {
          'primo' => LibraryPage(store: store, productId: segments[2]),
          'polls' => QuickPollsPage(store: store, productId: segments[2]),
          'list' => FinancialAidPage(store: store, productId: segments[2]),
          _ => null,
        };
        if (page != null) {
          await ridgePush(context, page);
          return;
        }
      }
      if (segments.length >= 3) {
        await openServiceLink(
          context,
          store,
          '$portalOrigin/campusm/home#productscreen/${segments.map(Uri.encodeComponent).join('/')}',
          title: title,
          id: id,
        );
      }
      return;
    }
    if (action == 'launchapp') {
      final target = q['android_app_url'] ?? q['ios_app_url'];
      if (target != null) {
        await openServiceLink(context, store, target, title: title, id: id);
      }
      return;
    }
    await RidgeListDetail.open(
      context,
      UctWebPage(
        title: title,
        url: '$portalOrigin/campusm/home#${uri.host}${uri.path}',
        onCampusLink: (url) =>
            openServiceLink(context, store, url, title: title),
      ),
    );
    return;
  }
  if (['tel', 'mailto', 'sms', 'geo'].contains(uri.scheme)) {
    await openLink(context, value);
    return;
  }

  final url = normalizeServiceUrl(value);
  final parsed = Uri.tryParse(url);
  if (parsed?.scheme != 'https') return;
  if (parsed!.host == 'examtimetable.uct.ac.za') {
    await ridgePush(context, ExamsPage(sync: store.examSync, store: store));
    return;
  }
  if (_needsOpenLink(parsed)) {
    await openLink(context, url, title: title);
    return;
  }

  await RidgeListDetail.open(
    context,
    UctWebPage(
      title: title,
      url: url,
      onCampusLink: (url) => openServiceLink(context, store, url, title: title),
    ),
    id: id,
  );
}

/// UCT Mobile has one entry for clubs and one for societies. Ridge has one page
/// for both.
bool isClubsFeature(UctFeature feature) =>
    feature.id == '71130' ||
    RegExp(r'^\s*societies\s*$', caseSensitive: false).hasMatch(feature.title);

/// Whether [openFeature] leads out of Ridge. Most of what UCT lists is a page
/// of Ridge, or a website that opens inside it.
bool featureLeaves(UctContent content, UctFeature feature) =>
    !_ownPages.contains(feature.id) &&
    !isClubsFeature(feature) &&
    (content.guides[feature.id]?.isEmpty ?? true) &&
    serviceLinkLeaves(
      feature.action.isNotEmpty
          ? feature.action
          : feature.banners.firstOrNull ?? '',
    );

/// The entries of UCT's catalogue that [openFeature] has a page of Ridge for.
const _ownPages = {
  '34909', '76762', '79608', '71064', '34911', //
  '79981', '71132', '3817', '4012',
};

/// Opens a service. Things to read open beside the list they were chosen from
/// on a tablet, marked there with [id]; whole parts of Ridge take the screen.
Future<void> openFeature(
  BuildContext context,
  CampusStore store,
  UctFeature feature, {
  Object? id,
}) async {
  final content = store.content;
  if (isClubsFeature(feature)) {
    await ridgePush(context, ClubsPage(store: store));
    return;
  }
  // Current catalog IDs route existing native readers; all newly configured
  // entries are still navigable through their supplied action/content tree.
  switch (feature.id) {
    case '34909':
      await ridgePush(
        context,
        LibraryPage(
          store: store,
          productId: feature.raw['productInstanceID']?.toString() ?? '2062',
        ),
      );
      return;
    case '76762':
      await ridgePush(
        context,
        QuickPollsPage(
          store: store,
          productId: feature.raw['productInstanceID']?.toString() ?? '9143',
        ),
      );
      return;
    case '79608':
      await RidgeListDetail.open(
        context,
        FinancialAidPage(
          store: store,
          productId: feature.raw['productInstanceID']?.toString() ?? '28023',
        ),
        id: id,
      );
      return;
    case '71064':
      await ridgePush(context, AmathubaPage(store: store));
      return;
    case '34911':
      await ridgePush(context, OutlookPage(portal: store.studentPortal));
      return;
    case '79981':
      await ridgePush(
        context,
        StudentServicePage(
          portal: store.studentPortal,
          area: StudentArea.results,
        ),
      );
      return;
    case '71132':
      await ridgePush(
        context,
        StudentServicePage(
          portal: store.studentPortal,
          area: StudentArea.fees,
          onPay: () => openPracticalGuide(context, store, 'fees'),
        ),
      );
      return;
    case '3817':
      await ridgePush(
        context,
        StudentServicePage(
          portal: store.studentPortal,
          area: StudentArea.timetable,
          classes: store.classes,
        ),
      );
      return;
    case '4012':
      await ridgePush(context, LiveCampusPage(store: store));
      return;
    case '81747':
      return;
  }
  if (!context.mounted) return;

  final guides = content.guides[feature.id] ?? [];
  if (guides.isNotEmpty) {
    await RidgeListDetail.open(
      context,
      GuideMenuPage(store: store, title: serviceName(feature), items: guides),
      id: id,
    );
    return;
  }
  if (feature.action.isNotEmpty) {
    await openServiceLink(
      context,
      store,
      feature.action,
      title: serviceName(feature),
      id: id,
    );
    return;
  }
  if (feature.kind.startsWith('AEK')) {
    final path = content.component(feature.kind);
    if (path != null) {
      await openServiceLink(
        context,
        store,
        path,
        title: serviceName(feature),
        id: id,
      );
      return;
    }
  }
  if (feature.banners.isNotEmpty) {
    await openServiceLink(
      context,
      store,
      feature.banners.first,
      title: serviceName(feature),
      id: id,
    );
    return;
  }
  if (feature.feeds.isNotEmpty) {
    await RidgeListDetail.open(
      context,
      NewsPage(store: store, feature: feature),
      id: id,
    );
    return;
  }

  await openServiceLink(
    context,
    store,
    '$portalOrigin/campusm/home#menu/${feature.id}',
    title: serviceName(feature),
    id: id,
  );
}
