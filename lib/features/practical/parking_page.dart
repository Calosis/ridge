import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/live/live.dart';
import '../../data/practical/guide_article.dart';
import '../../data/practical/guide_shapes.dart';
import '../../data/practical/parking.dart';
import '../../data/practical/practical_sources.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_navigation.dart';
import '../campus/campus_kind.dart';
import '../campus/live_campus_page.dart';
import 'guide_blocks.dart';
import 'guide_offices.dart';
import 'guide_text.dart';
import 'parking_disc_view.dart';
import 'practical_guide_page.dart';
import 'practical_topics.dart';

/// Who may park where at UCT, and how to get the disc for it.
class ParkingGuidePage extends StatefulWidget {
  const ParkingGuidePage({super.key, required this.store});

  final CampusStore store;

  @override
  State<ParkingGuidePage> createState() => _ParkingGuidePageState();
}

class _ParkingGuidePageState extends State<ParkingGuidePage> {
  var _user = ParkingUser.student;

  @override
  Widget build(BuildContext context) {
    final feed = widget.store.live.feed(parkingSource);
    final paint = context.rc.paint(practicalTopic('parking')!.hue);
    return LiveBuilder<ParkingGuide>(
      feed: feed,
      builder: (context, state) => RidgePage(
        title: 'Park on campus',
        longTitle: true,
        paint: paint,
        seed: 'parking',
        header: RidgeByline(
          name: parkingSource.page.publisher,
          icon: PhosphorIconsDuotone.letterCircleP,
        ),
        onRefresh: feed.refresh,
        refreshLabel: 'Checking for changes',
        children: [
          const SizedBox(height: RidgeSpace.l),
          ...switch (state) {
            LiveWaiting() => const [GuideSkeleton()],
            LiveMissing() => [LiveMissingNote(feed, what: 'Parking rules')],
            // The discs can no longer be told apart. UCT's words still count.
            LiveCopy(:final value) when value.discs.isEmpty => [
              GuideSections(
                value.article.sections,
                store: widget.store,
                paint: paint,
              ),
            ],
            LiveCopy(:final value) => _guide(value, paint),
          },
          const SizedBox(height: RidgeSpace.m),
          RidgeButton(
            label: 'Parking areas on the map',
            icon: PhosphorIconsRegular.mapTrifold,
            variant: RidgeButtonStyle.tonal,
            expand: true,
            onPressed: () => ridgePush<void>(
              context,
              LiveCampusPage(
                store: widget.store,
                initialKind: CampusKind.parking,
              ),
            ),
          ),
          if (state case LiveCopy(:final value))
            GuideOffices(value.article.contacts, store: widget.store),
          const SizedBox(height: RidgeSpace.m),
          LiveSourceLine(feed),
        ],
      ),
    );
  }

  List<Widget> _guide(ParkingGuide guide, RidgePaint paint) {
    final student = _user == ParkingUser.student;
    final discs = guide.discsFor(_user);
    final forms = switch (_user) {
      ParkingUser.student => guide.forms,
      ParkingUser.staff => guide.staffForms,
      ParkingUser.other => const <GuideLink>[],
    };
    final facts = [
      if (guide.validUntil(_user) case final until?)
        RidgeFact(
          label: 'A disc is valid until',
          value: until,
          icon: PhosphorIconsDuotone.calendarCheck,
          color: paint.tone,
          wide: true,
        ),
      if (student && guide.collecting != null)
        RidgeFact(
          label: 'Bring when you collect it',
          value: 'Student card',
          icon: PhosphorIconsDuotone.identificationCard,
          color: paint.tone,
          wide: true,
        ),
    ];
    return [
      RidgeSegment(
        value: _user,
        values: const {
          ParkingUser.student: 'Students',
          ParkingUser.staff: 'Staff',
          ParkingUser.other: 'Visitors',
        },
        onChanged: (user) => setState(() => _user = user),
      ),
      if (student)
        for (final sentence in guide.firstYears)
          _below(RidgeNote(sentence, tone: RidgeTone.caution)),
      if (discs.isEmpty)
        _below(
          const RidgeEmpty(
            compact: true,
            title: 'UCT lists no disc for you',
            message: 'The offices below can tell you more.',
          ),
        )
      else ...[
        RidgeSection(discs.length == 1 ? 'Your disc' : 'Which one is yours?'),
        ParkingDiscs(
          discs,
          key: ValueKey(_user),
          user: _user,
          store: widget.store,
        ),
      ],
      if (_user != ParkingUser.other) ...[
        const RidgeSection('Getting a disc'),
        if (facts.isNotEmpty) RidgeFacts(facts),
        for (final form in forms)
          _below(
            RidgeButton(
              label: form.label,
              icon: PhosphorIconsRegular.fileText,
              expand: true,
              onPressed: () => openGuideLink(
                context,
                widget.store,
                form.address,
                title: form.label,
              ),
            ),
          ),
        if (!guide.givesPrices)
          _below(
            const RidgeNote(
              'UCT’s page doesn’t say what a disc costs this year. Ask the '
              'office before you go.',
            ),
          ),
      ],
      _rules(guide, paint),
    ];
  }

  static Widget _below(Widget child) => Padding(
    padding: const EdgeInsets.only(top: RidgeSpace.m),
    child: child,
  );

  Widget _rules(ParkingGuide guide, RidgePaint paint) {
    final traffic = switch (_user) {
      ParkingUser.student => guide.trafficRules,
      ParkingUser.staff => guide.staffTrafficRules,
      // The page has none for visitors.
      ParkingUser.other => const <GuideLink>[],
    };
    final folds = [
      if (guide.rules.isNotEmpty)
        RidgeFold(
          title: 'Rules for every disc',
          summary: guide.rules.first.text,
          icon: PhosphorIconsDuotone.listChecks,
          color: paint.tone,
          child: GuidePoints([
            for (final rule in guide.rules) LiveItem(rule.spans),
          ], store: widget.store),
        ),
      if (traffic.isNotEmpty)
        RidgeFold(
          title: 'Fines, clamping and appeals',
          summary: traffic.map((rules) => rules.label).join(', '),
          icon: PhosphorIconsDuotone.trafficCone,
          color: paint.tone,
          child: GuideShapes(
            [
              WaysShape([
                for (final rules in traffic)
                  GuideWay(rules.label, rules.address),
              ]),
            ],
            store: widget.store,
            paint: paint,
          ),
        ),
    ];
    return folds.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.m),
            child: RidgeFolds(key: ValueKey(traffic.length), folds),
          );
  }
}
