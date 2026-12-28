import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../data/live/official_pages.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_navigation.dart';
import '../amathuba/amathuba_page.dart';
import '../campus_info/wellness_page.dart';
import '../clubs/clubs_page.dart';
import '../exams/exams_page.dart';
import '../mail/outlook_page.dart';
import '../practical/practical_topics.dart' show openPracticalGuide;
import '../services/library_page.dart';
import '../services/service_pages.dart';
import '../start/start_page.dart';
import '../status/status_page.dart';
import '../student/student_service_page.dart';
import '../student_card/student_card_page.dart';
import '../study/study_entries.dart';

enum HubGroup {
  study('Study'),
  money('Money and careers'),
  life('Campus life'),
  support('Support');

  const HubGroup(this.title);

  final String title;
}

/// Screens of Ridge itself. Everything else comes from UCT's catalogue.
enum HubScreen {
  planner,
  exams,
  results,
  fees,
  card,
  library,
  amathuba,
  mail,
  jammie,
  clubs,
  wellness,
  status,
  start,
}

/// One service, however it is reached: a Ridge screen, an entry in UCT's
/// published catalogue, or UCT's website when the catalogue has no such entry.
@immutable
class HubService {
  const HubService(
    this.id,
    this.title,
    this.icon,
    this.hue, {
    this.group,
    this.pinTitle,
    this.screen,
    this.featureId,
    this.featureTitle,
    this.page,
    this.listed = true,
  });

  /// What a pin is stored as. The first four predate this list.
  final String id;
  final String title;

  /// Fits under a pin.
  final String? pinTitle;
  final IconData icon;
  final RidgeHue hue;
  final HubGroup? group;
  final HubScreen? screen;
  final String? featureId;

  /// Finds the catalogue entry by the name UCT publishes, when its ID is not
  /// known in advance.
  final String? featureTitle;

  /// Opens when the catalogue has no such entry, or has not loaded.
  final OfficialPage? page;

  /// Has a row of its own in the Hub. Pins on Today work either way.
  final bool listed;

  String get shortTitle => pinTitle ?? title;

  UctFeature? feature(UctContent content) {
    if (featureId case final id?) return content.feature(id);
    if (featureTitle case final name?) {
      return content.features
          .where((f) => f.title.toLowerCase().contains(name))
          .firstOrNull;
    }
    return null;
  }

  bool available(UctContent content) =>
      screen != null || page != null || feature(content) != null;

  /// Leaves Ridge for a web page over it or another app. See [linkLeaves].
  bool external(UctContent content) {
    if (screen != null) return false;
    return switch (feature(content)) {
      final feature? => featureLeaves(content, feature),
      null => page != null && linkLeaves(page!.uri),
    };
  }

  /// Has nothing to show without a UCT account.
  bool get needsUct =>
      const {
        HubScreen.exams,
        HubScreen.results,
        HubScreen.fees,
        HubScreen.card,
        HubScreen.mail,
      }.contains(screen) ||
      id == 'polls';

  @override
  bool operator ==(Object other) => other is HubService && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

const hubServices = [
  HubService(
    'Amathuba',
    'Amathuba',
    PhosphorIconsDuotone.graduationCap,
    RidgeHue.erica,
    screen: HubScreen.amathuba,
    featureId: '71064',
  ),
  HubService(
    'Mail',
    'Mail',
    PhosphorIconsDuotone.envelopeSimple,
    RidgeHue.atlantic,
    screen: HubScreen.mail,
    featureId: '34911',
  ),
  HubService(
    'Jammie',
    'Jammie',
    PhosphorIconsDuotone.bus,
    RidgeHue.fynbos,
    screen: HubScreen.jammie,
    featureId: '23012',
  ),
  // Only while it is of use, see `StartNow.inSeason`.
  HubService(
    'start',
    'Start of the year',
    PhosphorIconsDuotone.backpack,
    RidgeHue.protea,
    group: HubGroup.study,
    pinTitle: 'Year start',
    screen: HubScreen.start,
  ),
  HubService(
    'planner',
    'Study planner',
    PhosphorIconsDuotone.mountains,
    RidgeHue.erica,
    group: HubGroup.study,
    pinTitle: 'Planner',
    screen: HubScreen.planner,
  ),
  HubService(
    'exams',
    'Exams',
    PhosphorIconsDuotone.exam,
    RidgeHue.protea,
    group: HubGroup.study,
    screen: HubScreen.exams,
  ),
  HubService(
    'Results',
    'Course results',
    PhosphorIconsDuotone.certificate,
    RidgeHue.kelp,
    group: HubGroup.study,
    pinTitle: 'Results',
    screen: HubScreen.results,
    featureId: '79981',
  ),
  HubService(
    'library',
    'Libraries',
    PhosphorIconsDuotone.books,
    RidgeHue.disa,
    group: HubGroup.study,
    pinTitle: 'Library',
    screen: HubScreen.library,
    featureId: '34909',
  ),
  HubService(
    'booking',
    'Book a room or device',
    PhosphorIconsDuotone.calendarCheck,
    RidgeHue.atlantic,
    group: HubGroup.study,
    pinTitle: 'Bookings',
    featureId: '59214',
    page: OfficialPage.bookMyResource,
  ),
  HubService(
    'writing',
    'Writing Centre',
    PhosphorIconsDuotone.penNib,
    RidgeHue.restio,
    group: HubGroup.study,
    pinTitle: 'Writing',
    featureId: '82666',
    page: OfficialPage.writingCentre,
  ),
  HubService(
    'fees',
    'Fee account',
    PhosphorIconsDuotone.receipt,
    RidgeHue.fynbos,
    group: HubGroup.money,
    pinTitle: 'Fees',
    screen: HubScreen.fees,
    featureId: '71132',
  ),
  HubService(
    'aid',
    'Financial aid',
    PhosphorIconsDuotone.handCoins,
    RidgeHue.restio,
    group: HubGroup.money,
    featureId: '79608',
    page: OfficialPage.undergraduateFunding,
  ),
  HubService(
    'careers',
    'Careers Service',
    PhosphorIconsDuotone.briefcase,
    RidgeHue.atlantic,
    group: HubGroup.money,
    pinTitle: 'Careers',
    featureId: '50688',
    page: OfficialPage.careers,
  ),
  HubService(
    'career-guide',
    'Career Guide',
    PhosphorIconsDuotone.signpost,
    RidgeHue.disa,
    group: HubGroup.money,
    featureTitle: 'career guide',
    page: OfficialPage.careerAdvice,
  ),
  HubService(
    // Also what a pin for "Societies" leads to: see TodayShelf.
    'clubs',
    'Clubs and societies',
    PhosphorIconsDuotone.flagPennant,
    RidgeHue.fynbos,
    group: HubGroup.life,
    pinTitle: 'Clubs',
    screen: HubScreen.clubs,
    featureId: '71130',
  ),
  HubService(
    'radio',
    'UCT Radio',
    PhosphorIconsDuotone.radio,
    RidgeHue.disa,
    group: HubGroup.life,
    pinTitle: 'Radio',
    featureId: '3601',
    page: OfficialPage.radio,
  ),
  HubService(
    'news',
    'UCT news',
    PhosphorIconsDuotone.newspaper,
    RidgeHue.atlantic,
    group: HubGroup.life,
    pinTitle: 'News',
    featureId: '4119',
    page: OfficialPage.news,
  ),
  HubService(
    'polls',
    'Quick polls',
    PhosphorIconsDuotone.chartBar,
    RidgeHue.kelp,
    group: HubGroup.life,
    pinTitle: 'Polls',
    featureId: '76762',
  ),
  HubService(
    'wellness',
    'Student Wellness',
    PhosphorIconsDuotone.heartbeat,
    RidgeHue.protea,
    group: HubGroup.support,
    pinTitle: 'Wellness',
    screen: HubScreen.wellness,
    featureTitle: 'wellness',
  ),
  HubService(
    'status',
    'Is it down?',
    PhosphorIconsDuotone.storefront,
    RidgeHue.atlantic,
    group: HubGroup.support,
    screen: HubScreen.status,
  ),
  HubService(
    'card',
    'Student card',
    PhosphorIconsDuotone.identificationCard,
    RidgeHue.atlantic,
    screen: HubScreen.card,
    featureTitle: 'student card',
    // At the top of the Hub, with Campus Protection.
    listed: false,
  ),
  HubService(
    'chatbot',
    'UCT chatbot',
    PhosphorIconsDuotone.chatCircleDots,
    RidgeHue.fynbos,
    group: HubGroup.support,
    pinTitle: 'Chatbot',
    featureTitle: 'chatbot',
  ),
  HubService(
    'welcome',
    'New to UCT',
    PhosphorIconsDuotone.compass,
    RidgeHue.restio,
    group: HubGroup.support,
    featureId: '3609',
    // Behind "How do I".
    listed: false,
  ),
  HubService(
    'report',
    'Report discrimination or harassment',
    PhosphorIconsDuotone.handHeart,
    RidgeHue.erica,
    group: HubGroup.support,
    pinTitle: 'Report',
    featureId: '25830',
    page: OfficialPage.inclusivity,
  ),
];

const _cataloguePin = 'service:';

/// Catalogue entries that this list does not already name.
List<HubService> otherServices(UctContent content) {
  final named = {
    for (final service in hubServices) ?service.feature(content)?.id,
  };
  return [
    for (final feature in content.visibleFeatures)
      // 81747 is the original app's favourites tile. It has nothing to open.
      if (!named.contains(feature.id) &&
          feature.id != '81747' &&
          !isClubsFeature(feature))
        _catalogueService(feature),
  ];
}

HubService _catalogueService(UctFeature feature) => HubService(
  '$_cataloguePin${feature.id}',
  feature.title,
  PhosphorIconsDuotone.squaresFour,
  RidgeColors.hueFor(feature.id),
  featureId: feature.id,
);

/// Null when a pinned catalogue entry is not in the current catalogue.
HubService? hubService(UctContent content, String id) {
  for (final service in hubServices) {
    if (service.id == id) return service.available(content) ? service : null;
  }
  if (!id.startsWith(_cataloguePin)) return null;
  final feature = content.feature(id.substring(_cataloguePin.length));
  return feature == null ? null : _catalogueService(feature);
}

Future<void> openHubService(
  BuildContext context,
  CampusStore store,
  HubService service, {
  required VoidCallback onShuttle,
  VoidCallback? onAmathuba,
}) async {
  final portal = store.studentPortal;
  final feature = service.feature(store.content);
  switch (service.screen) {
    case HubScreen.planner:
      await openStudyPlanner(context, store);
    case HubScreen.exams:
      await ridgePush(context, ExamsPage(sync: store.examSync, store: store));
    case HubScreen.results:
      await ridgePush(
        context,
        StudentServicePage(portal: portal, area: StudentArea.results),
      );
    case HubScreen.fees:
      await ridgePush(
        context,
        StudentServicePage(
          portal: portal,
          area: StudentArea.fees,
          onPay: () => openPracticalGuide(context, store, 'fees'),
        ),
      );
    case HubScreen.card:
      await ridgePush(context, StudentCardPage(store: store));
    case HubScreen.library when feature == null:
      // The catalogue has not loaded yet. The search works without it.
      await ridgePush(context, LibraryPage(store: store, productId: '2062'));
    case HubScreen.mail:
      await ridgePush(context, OutlookPage(portal: portal));
    case HubScreen.jammie:
      onShuttle();
    case HubScreen.clubs:
      await ridgePush(context, ClubsPage(store: store));
    case HubScreen.status:
      await ridgePush(context, StatusPage(store: store));
    case HubScreen.start:
      await ridgePush(context, StartPage(store: store));
    case HubScreen.wellness:
      // UCT's own guide where its catalogue has one, not its website.
      if (feature != null &&
          (store.content.guides[feature.id]?.isNotEmpty ?? false)) {
        await openFeature(context, store, feature);
      } else {
        await ridgePush(context, WellnessPage(store: store));
      }
    case HubScreen.amathuba:
      if (onAmathuba != null) {
        onAmathuba();
      } else {
        await ridgePush(context, AmathubaPage(store: store));
      }
    case HubScreen.library || null:
      if (feature != null) {
        await openFeature(context, store, feature);
      } else if (service.page case final page?) {
        await openLink(context, page.address);
      }
  }
}
