import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/live/live.dart';
import '../../data/practical/guide_article.dart';
import '../../data/practical/guide_contacts.dart';
import '../../data/practical/guide_outline.dart';
import '../../data/practical/guide_shapes.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';
import '../shuttles/shuttles_page.dart';
import '../student_card/student_card_page.dart';
import 'guide_blocks.dart';
import 'guide_facts.dart';
import 'guide_names.dart';
import 'guide_offices.dart';
import 'guide_steps.dart';
import 'guide_subjects.dart';
import 'guide_text.dart';
import 'practical_topics.dart';

/// How to get one thing done, as UCT describes it today.
class PracticalGuidePage extends StatefulWidget {
  const PracticalGuidePage({
    super.key,
    required this.store,
    required this.topic,
    this.cardRow = false,
  });

  final CampusStore store;
  final PracticalTopic topic;

  /// Whether to offer the page with the student's own numbers.
  final bool cardRow;

  @override
  State<PracticalGuidePage> createState() => _PracticalGuidePageState();
}

class _PracticalGuidePageState extends State<PracticalGuidePage> {
  final _progress = GuideProgress();
  late final _choices = [
    for (final part in widget.topic.parts)
      if (!part.officeOnly) part,
  ];
  late PracticalPart _chosen = _usual();

  /// Of the guides per device, the one for the phone in hand.
  PracticalPart _usual() {
    final own = defaultTargetPlatform == TargetPlatform.iOS
        ? 'iPhone'
        : 'Android';
    return _choices.firstWhere(
      (part) => part.label == own,
      orElse: () => _choices.first,
    );
  }

  /// Only these are asked for.
  List<PracticalPart> get _shown => [
    for (final part in widget.topic.parts)
      if (!widget.topic.choose || part == _chosen || part.officeOnly) part,
  ];

  LiveFeed<GuideArticle> _feed(PracticalPart part) =>
      widget.store.live.feed(part.source);

  GuideArticle? _article(PracticalPart part) => switch (_feed(part).value) {
    LiveCopy(:final value) => value,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final topic = widget.topic;
    final paint = context.rc.paint(topic.hue);
    final feeds = [for (final part in _shown) _feed(part)];
    return ListenableBuilder(
      listenable: Listenable.merge(feeds),
      builder: (context, _) => RidgePage(
        title: topic.title,
        longTitle: true,
        paint: paint,
        seed: topic.id,
        header: RidgeByline(
          name: _shown.first.source.page.publisher,
          icon: topic.icon,
        ),
        onRefresh: () =>
            Future.wait([for (final feed in feeds) feed.refresh()]),
        refreshLabel: 'Checking for changes',
        children: [
          const SizedBox(height: RidgeSpace.l),
          if (topic.choose)
            Padding(
              padding: const EdgeInsets.only(bottom: RidgeSpace.m),
              child: RidgeSegment(
                value: _chosen,
                values: {for (final part in _choices) part: part.label},
                onChanged: (part) => setState(() => _chosen = part),
              ),
            ),
          for (final part in _shown)
            _Part(
              part,
              key: ValueKey(part.source.id),
              store: widget.store,
              paint: paint,
              progress: _progress,
              opensPage: part == _shown.first,
              office: _short,
              jammie: topic.jammie,
            ),
          if (_short == null) GuideOffices(_offices, store: widget.store),
          GuideMore(
            links: _links,
            about: _about,
            store: widget.store,
            paint: paint,
          ),
          _Also(topic.also, cardRow: widget.cardRow, store: widget.store),
          const SizedBox(height: RidgeSpace.m),
          for (final feed in _sources(feeds)) LiveSourceLine(feed),
        ],
      ),
    );
  }

  /// One line per office. Of several pages by the same one, the copy that was
  /// checked longest ago speaks for all of them.
  static Iterable<LiveFeed<GuideArticle>> _sources(
    List<LiveFeed<GuideArticle>> feeds,
  ) {
    final oldest = <String, LiveFeed<GuideArticle>>{};
    for (final feed in feeds) {
      if (feed.value case LiveCopy(:final checkedAt)) {
        final publisher = feed.source.page.publisher;
        final other = oldest[publisher]?.value;
        if (other is! LiveCopy<GuideArticle> ||
            checkedAt.isBefore(other.checkedAt)) {
          oldest[publisher] = feed;
        }
      }
    }
    return oldest.values;
  }

  List<GuideContact> get _offices => mergeOffices([
    for (final part in _shown)
      for (final office in _article(part)?.contacts ?? const <GuideContact>[])
        (office: office, publisher: part.source.page.publisher),
  ]);

  /// The office among the facts. Only when one page is all there is: beside
  /// what that page says, the number of another office would mislead.
  GuideContact? get _short => _shown.length == 1 ? shortOffice(_offices) : null;

  static final _aside = RegExp(
    'service level|bank account|find us|location',
    caseSensitive: false,
  );

  /// Without what is about running the service or about other accounts, and
  /// without the one that has a button.
  List<GuideLink> get _links => [
    for (final part in _shown)
      if (!part.officeOnly)
        if (_article(part) case final article?)
          for (final link in article.links)
            if (!_aside.hasMatch(link.group) &&
                link.address != actionOf(article, part)?.address)
              link,
  ];

  /// What the service says about itself.
  List<GuideShape> get _about => [
    for (final part in _shown)
      if (!part.officeOnly)
        if (_article(part) case final article?)
          ...outlineFor(article, part).about,
  ];
}

/// The link that [part] is there for, if the page still has it.
GuideLink? actionOf(GuideArticle article, PracticalPart part) =>
    switch (part.action) {
      final action? => article.findLink(action.pattern),
      null => null,
    };

GuideOutline outlineFor(GuideArticle article, PracticalPart part) {
  final answers = {for (final choice in article.choices) choice.heading};
  return outlineOf(
    article
        .pick(only: part.only, skip: part.skip, first: part.first)
        .where((section) => !answers.contains(section.heading)),
    links: article.links,
    leaveOut: part.leaveOut,
    apart: actionOf(article, part)?.address,
  );
}

class _Part extends StatelessWidget {
  const _Part(
    this.part, {
    super.key,
    required this.store,
    required this.paint,
    required this.progress,
    required this.opensPage,
    required this.office,
    required this.jammie,
  });

  final PracticalPart part;
  final CampusStore store;
  final RidgePaint paint;
  final GuideProgress progress;
  final bool opensPage;
  final GuideContact? office;
  final bool jammie;

  @override
  Widget build(BuildContext context) {
    final feed = store.live.feed(part.source);
    return LiveBuilder<GuideArticle>(
      feed: feed,
      builder: (context, state) => switch (state) {
        // An extra: the guide says enough without the office.
        _ when part.officeOnly => const SizedBox.shrink(),
        LiveWaiting() => const GuideSkeleton(),
        LiveMissing() => LiveMissingNote(feed, what: 'These instructions'),
        LiveCopy(:final value) => _Article(
          value,
          part: part,
          store: store,
          paint: paint,
          progress: progress,
          opensPage: opensPage,
          office: office,
          jammie: jammie,
        ),
      },
    );
  }
}

class _Article extends StatefulWidget {
  const _Article(
    this.article, {
    required this.part,
    required this.store,
    required this.paint,
    required this.progress,
    required this.opensPage,
    required this.office,
    required this.jammie,
  });

  final GuideArticle article;
  final PracticalPart part;
  final CampusStore store;
  final RidgePaint paint;
  final GuideProgress progress;
  final bool opensPage;

  /// The one office of the page, when its facts say all there is to say.
  final GuideContact? office;
  final bool jammie;

  @override
  State<_Article> createState() => _ArticleState();
}

class _ArticleState extends State<_Article> {
  /// The heading that answers the situation a student chose.
  String? _heading;

  @override
  Widget build(BuildContext context) {
    final _Article(:article, :part, :store, :paint, :opensPage) = widget;
    final answers = {for (final choice in article.choices) choice.heading};
    final chosen = answers.contains(_heading) ? _heading : null;
    final outline = outlineFor(article, part);
    final facts = guideFacts(
      context,
      store,
      article: article,
      part: part,
      office: widget.office,
      paint: paint,
    );
    final chapters = _without(outline.chapters, facts);
    // The price list first, what it does not include after it.
    final data = switch (chapters.firstOrNull?.subjects.firstOrNull?.shapes) {
      [PricesShape() || PlacesShape(), ...] => true,
      _ => false,
    };
    final opening = outline.opening.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.m),
            child: RidgeCard(
              child: SelectionArea(child: _shapes(outline.opening)),
            ),
          );
    final above = <Widget>[
      if (facts.isNotEmpty) RidgeFacts(facts),
      for (final notice in outline.notices) GuideNotice(notice, store: store),
      if (widget.jammie)
        RidgeButton(
          label: 'Jammie times',
          icon: PhosphorIconsRegular.bus,
          expand: true,
          onPressed: () => ridgePush<void>(context, ShuttlesPage(store: store)),
        ),
      if (actionOf(article, part) case final link?)
        RidgeButton(
          label: _label(link.label, part.action!.verb),
          icon: link.isFile
              ? PhosphorIconsRegular.filePdf
              : guideLinkLeaves(link.address)
              ? PhosphorIconsRegular.arrowUpRight
              : PhosphorIconsRegular.globeSimple,
          expand: true,
          onPressed: () =>
              openGuideLink(context, store, link.address, title: link.label),
        ),
      if (article.hasBankDetails) _BankDetails(part, store: store),
      if (article.choices.isNotEmpty)
        _Situations(
          article.choices,
          chosen: chosen,
          paint: paint,
          onChosen: (heading) => setState(() => _heading = heading),
        ),
    ];
    final subjects = GuideChapters(
      chapters,
      store: store,
      paint: paint,
      progress: widget.progress,
      open: article.choices.isEmpty ? part.open : '',
      opensPage: opensPage && above.isEmpty && (data || opening == null),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, widget) in above.indexed)
          Padding(
            padding: EdgeInsets.only(top: index == 0 ? 0 : RidgeSpace.m),
            child: widget,
          ),
        if (chosen != null) _answer(chosen),
        if (!data) ?opening,
        if (chapters.isNotEmpty) ...[
          if (chapters.first.title.isEmpty &&
              chapters.expand((chapter) => chapter.subjects).length > 1 &&
              (above.isNotEmpty || !opensPage || opening != null))
            SizedBox(
              height: article.choices.isEmpty ? RidgeSpace.m : RidgeSpace.xl,
            ),
          subjects,
        ],
        if (data) ?opening,
      ],
    );
  }

  /// The steps for the case a student chose.
  Widget _answer(String heading) {
    final shapes = [
      for (final section in widget.article.sections)
        if (section.heading == heading) ...shapesOf(section.blocks),
    ];
    return RidgeEntrance(
      key: ValueKey(heading),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RidgeSection(guideName(heading).title),
          RidgeCard(
            child: SelectionArea(child: _shapes(shapes, name: heading)),
          ),
        ],
      ),
    );
  }

  Widget _shapes(List<GuideShape> shapes, {String name = ''}) => GuideShapes(
    shapes,
    store: widget.store,
    paint: widget.paint,
    progress: widget.progress,
    name: name,
  );

  static String _label(String name, String verb) =>
      verb.isEmpty ? name[0].toUpperCase() + name.substring(1) : '$verb $name';

  /// Leaves out a subject that is one sentence, when a fact says it already.
  static List<GuideChapter> _without(
    List<GuideChapter> chapters,
    List<RidgeFact> facts,
  ) {
    bool said(GuideSubject subject) => switch (subject.shapes) {
      [TextShape(:final spans)] => facts.any(
        (fact) =>
            fact.wide &&
            spans.map((span) => span.text).join().contains(fact.value),
      ),
      _ => false,
    };
    return [
      for (final GuideChapter(:title, :subjects, :notice) in chapters)
        if (notice.isNotEmpty || !subjects.every(said))
          GuideChapter(
            title: title,
            subjects: [
              for (final subject in subjects)
                if (!said(subject)) subject,
            ],
            notice: notice,
          ),
    ];
  }
}

/// The page asks which case applies before it explains anything. So does this,
/// and then it puts the other cases away.
class _Situations extends StatelessWidget {
  const _Situations(
    this.choices, {
    required this.chosen,
    required this.paint,
    required this.onChosen,
  });

  final List<GuideChoice> choices;
  final String? chosen;
  final RidgePaint paint;
  final ValueChanged<String?> onChosen;

  /// Whoever forgot a password is in the greatest hurry.
  static final _urgent = RegExp(r'\bforgot(ten)?\b', caseSensitive: false);

  /// "You have a new phone, but you ...": the case, and what goes with it.
  static final _turn = RegExp(r'(?<=,)\s+(?=but |and )|\s+(?=and you )');

  @override
  Widget build(BuildContext context) {
    final ordered = [
      ...choices.where((choice) => _urgent.hasMatch(choice.situation)),
      ...choices.where((choice) => !_urgent.hasMatch(choice.situation)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeSection(
          'Which one is you?',
          first: true,
          action: chosen == null ? null : 'Change',
          onAction: () => onChosen(null),
        ),
        RidgeResize(
          child: RidgeGroup(
            inset: RidgeSpace.l,
            children: [
              for (final (:situation, :heading) in ordered)
                if (chosen == null || chosen == heading)
                  _row(context, situation, heading),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, String situation, String heading) {
    final cut = _turn.firstMatch(situation);
    final selected = chosen == heading;
    return RidgeRow(
      title: cut == null ? situation : situation.substring(0, cut.start),
      subtitle: cut == null ? null : situation.substring(cut.end),
      titleLines: 8,
      subtitleLines: 8,
      selected: selected,
      trailing: Icon(
        selected ? PhosphorIconsFill.checkCircle : PhosphorIconsRegular.circle,
        size: 22,
        color: selected ? paint.tone : context.rc.ink3,
      ),
      onTap: () => onChosen(selected ? null : heading),
    );
  }
}

/// A page that is still being read: the answers, then the subjects.
class GuideSkeleton extends StatelessWidget implements RidgeStandIn {
  const GuideSkeleton({super.key});

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final rows in const [2, 4])
          Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.m),
            child: RidgeCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var row = 0; row < rows; row++)
                    Padding(
                      padding: EdgeInsets.only(top: row == 0 ? 0 : 22),
                      child: Row(
                        children: [
                          const SkeletonBlock(width: 34, height: 34),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: FractionallySizedBox(
                                widthFactor: row.isEven ? .7 : .5,
                                child: const SkeletonBlock(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

class _BankDetails extends StatelessWidget {
  const _BankDetails(this.part, {required this.store});

  final PracticalPart part;
  final CampusStore store;

  @override
  Widget build(BuildContext context) => RidgeNote(
    'Account numbers can change, so Ridge doesn’t show them.',
    title: 'Get the bank details from UCT',
    action: 'Open UCT’s page',
    onAction: () => openGuideLink(
      context,
      store,
      part.source.official,
      title: 'UCT bank details',
    ),
  );
}

class _Also extends StatelessWidget {
  const _Also(this.ids, {required this.cardRow, required this.store});

  final List<String> ids;
  final bool cardRow;
  final CampusStore store;

  @override
  Widget build(BuildContext context) => ids.isEmpty && !cardRow
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: RidgeSpace.xl),
          child: RidgeGroup(
            children: [
              if (cardRow)
                RidgeRow(
                  title: 'Student card',
                  subtitle: 'Your student number',
                  icon: PhosphorIconsDuotone.identificationBadge,
                  color: context.rc.paint(RidgeHue.atlantic).tone,
                  onTap: () =>
                      ridgePush<void>(context, StudentCardPage(store: store)),
                ),
              for (final topic in ids.map(practicalTopic).nonNulls)
                RidgeRow(
                  title: topic.title,
                  icon: topic.icon,
                  color: context.rc.paint(topic.hue).tone,
                  onTap: () => openPracticalGuide(context, store, topic.id),
                ),
            ],
          ),
        );
}
