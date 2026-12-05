import 'package:material_ui/material_ui.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:html/parser.dart' as html;
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../amathuba/amathuba_page.dart';
import '../campus/live_campus_page.dart';
import '../exams/exams_page.dart';
import '../mail/outlook_page.dart';
import '../student/student_service_page.dart';
import 'content_status.dart';
import 'faq_page.dart';
import 'library_page.dart';
import 'news_page.dart';
import 'polls_page.dart';
import 'uct_web_page.dart';

String normalizeServiceUrl(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null) return '';
  if (uri.scheme == 'http') return uri.replace(scheme: 'https').toString();
  if (uri.hasScheme) return uri.toString();

  return Uri.parse(portalOrigin).resolve(value).toString();
}

Future<void> openServiceLink(
  BuildContext context,
  CampusStore store,
  String value, {
  String title = 'UCT service',
}) async {
  final uri = Uri.tryParse(value);
  if (uri == null || value == '#') return;
  if (uri.scheme == 'campusm') {
    final action = uri.host.toLowerCase();
    final q = uri.queryParameters;
    if (action == 'openurl') {
      await openServiceLink(context, store, q['url'] ?? '', title: title);
      return;
    }
    if (action == 'menu') {
      final f = store.content.feature(q['menucode'] ?? q['menuCode'] ?? '');
      if (f != null) await openFeature(context, store, f);
      return;
    }
    if (action == 'pocketguide') {
      final item = store.content.item(q['pg_code'] ?? '');
      if (item != null) {
        await ridgePush(context, GuidePage(store: store, item: item));
        return;
      }
      final f = store.content.feature(q['menu_code'] ?? '');
      if (f != null) await openFeature(context, store, f);
      return;
    }
    if (action == 'uniloc') {
      await ridgePush(
        context,
        Scaffold(
          appBar: AppBar(title: Text(title)),
          body: LiveCampusPage(store: store, initialPosition: q['posCode']),
        ),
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
        );
      }
      return;
    }
    if (action == 'launchapp') {
      final target = q['android_app_url'] ?? q['ios_app_url'];
      if (target != null) {
        await openServiceLink(context, store, target, title: title);
      }
      return;
    }
    await ridgePush(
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
  if (parsed.host == 'wa.me' || parsed.path.toLowerCase().endsWith('.pdf')) {
    await openLink(context, url);
    return;
  }

  await ridgePush(
    context,
    UctWebPage(
      title: title,
      url: url,
      onCampusLink: (url) => openServiceLink(context, store, url, title: title),
    ),
  );
}

Future<void> openFeature(
  BuildContext context,
  CampusStore store,
  UctFeature feature,
) async {
  final content = store.content;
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
      await ridgePush(
        context,
        FinancialAidPage(
          store: store,
          productId: feature.raw['productInstanceID']?.toString() ?? '28023',
        ),
      );
      return;
    case '71064':
      await ridgePush(context, const AmathubaPage());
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
        StudentServicePage(portal: store.studentPortal, area: StudentArea.fees),
      );
      return;
    case '3817':
      await ridgePush(
        context,
        StudentServicePage(
          portal: store.studentPortal,
          area: StudentArea.timetable,
        ),
      );
      return;
    case '4012':
      await ridgePush(
        context,
        Scaffold(
          appBar: AppBar(title: const Text('Campus maps')),
          body: LiveCampusPage(store: store),
        ),
      );
      return;
    case '81747':
      return;
  }
  if (!context.mounted) return;

  final guides = content.guides[feature.id] ?? [];
  if (guides.isNotEmpty) {
    await ridgePush(
      context,
      GuideMenuPage(store: store, title: feature.title, items: guides),
    );
    return;
  }
  if (feature.action.isNotEmpty) {
    await openServiceLink(context, store, feature.action, title: feature.title);
    return;
  }
  if (feature.kind.startsWith('AEK')) {
    final path = content.component(feature.kind);
    if (path != null) {
      await openServiceLink(context, store, path, title: feature.title);
      return;
    }
  }
  if (feature.banners.isNotEmpty) {
    await openServiceLink(
      context,
      store,
      feature.banners.first,
      title: feature.title,
    );
    return;
  }
  if (feature.feeds.isNotEmpty) {
    await ridgePush(context, NewsPage(store: store, feature: feature));
    return;
  }

  await openServiceLink(
    context,
    store,
    '$portalOrigin/campusm/home#menu/${feature.id}',
    title: feature.title,
  );
}

class GuideMenuPage extends StatelessWidget {
  const GuideMenuPage({
    super.key,
    required this.store,
    required this.title,
    required this.items,
  });

  final CampusStore store;
  final String title;
  final List<GuideItem> items;

  @override
  Widget build(BuildContext context) => RidgePage(
    title: title,
    children: [
      RidgeGroup(
        children: items
            .map(
              (item) => RidgeRow(
                title: item.title,
                icon: item.html.isNotEmpty || item.children.isNotEmpty
                    ? PhosphorIconsDuotone.article
                    : PhosphorIconsDuotone.arrowSquareOut,
                color: context.rc.atlantic,
                onTap: () => item.children.isNotEmpty
                    ? ridgePush(
                        context,
                        GuideMenuPage(
                          store: store,
                          title: item.title,
                          items: item.children,
                        ),
                      )
                    : item.html.isNotEmpty
                    ? ridgePush(context, GuidePage(store: store, item: item))
                    : openServiceLink(
                        context,
                        store,
                        item.url,
                        title: item.title,
                      ),
              ),
            )
            .toList(),
      ),
      const SizedBox(height: 20),
      ContentStatus(content: store.content),
    ],
  );
}

class GuidePage extends StatelessWidget {
  const GuidePage({super.key, required this.store, required this.item});

  final CampusStore store;
  final GuideItem item;

  @override
  Widget build(BuildContext context) {
    final doc = html.parse(item.html);
    for (final e in doc.querySelectorAll(
      'script,style,link,meta,object,embed',
    )) {
      e.remove();
    }
    for (final e in doc.querySelectorAll('*')) {
      e.attributes.removeWhere(
        (k, v) => k.toString().startsWith('on') || k == 'style' || k == 'class',
      );
    }
    return RidgePage(
      title: item.title,
      children: [
        RidgeCard(
          child: HtmlWidget(
            doc.body?.innerHtml ?? '',
            baseUrl: Uri.parse(portalOrigin),
            textStyle: TextStyle(
              color: context.rc.ink,
              fontSize: 15,
              height: 1.55,
            ),
            onTapUrl: (url) async {
              await openServiceLink(context, store, url, title: item.title);
              return true;
            },
            customWidgetBuilder: (element) {
              if (element.localName == 'iframe') {
                final source = element.attributes['src'];
                if (source == null) return const SizedBox();
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: RidgeButton(
                    label: 'Open embedded content',
                    icon: PhosphorIconsRegular.arrowUpRight,
                    onPressed: () => openServiceLink(
                      context,
                      store,
                      source,
                      title: item.title,
                    ),
                  ),
                );
              }
              return null;
            },
          ),
        ),
        const SizedBox(height: 16),
        ContentStatus(content: store.content),
      ],
    );
  }
}
