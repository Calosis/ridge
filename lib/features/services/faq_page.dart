import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:html/parser.dart' as html;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../data/portal/student_models.dart';
import '../../data/services/uct_products.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import 'service_html.dart';
import 'service_pages.dart';
import 'service_widgets.dart';

/// Published questions and answers, grouped the way UCT groups them.
class FinancialAidPage extends StatefulWidget {
  const FinancialAidPage({
    super.key,
    required this.store,
    this.productId = '28023',
    this.initialEntry,
  });

  final CampusStore store;
  final String productId;
  final String? initialEntry;

  @override
  State<FinancialAidPage> createState() => _FinancialAidPageState();
}

class _FinancialAidPageState extends State<FinancialAidPage> {
  static const _all = '\u0000all';
  static const _saved = '\u0000saved';

  final query = TextEditingController();
  final opened = GlobalKey();
  String filter = _all;
  late String? expanded = widget.initialEntry;

  /// Whether the open answer has moved into the pane beside the questions.
  bool split = false;

  UctContent get content => widget.store.content;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      content.refresh(force: true);
      if (opened.currentContext case final target?) _reveal(target);
    });
  }

  /// Brings the answer asked for up under the search field, with its heading.
  void _reveal(BuildContext target) {
    final box = target.findRenderObject()! as RenderBox;
    final top = box.localToGlobal(Offset.zero).dy;
    if (top < MediaQuery.sizeOf(context).height * .5) return;
    final position = Scrollable.of(target).position;
    final offset = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0);
    position.jumpTo(
      (offset.offset - 56).clamp(0, position.maxScrollExtent).toDouble(),
    );
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  String favorite(FaqEntry entry) => 'faq:${widget.productId}:${entry.id}';

  bool matches(FaqEntry entry) {
    final words = query.text.toLowerCase().split(RegExp(r'\s+'));
    final text = '${entry.title} ${plainText(entry.description)}'.toLowerCase();
    return words.every(text.contains);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([content, widget.store]),
    builder: (context, _) {
      final product = object(
        object(content.config['productContent'])[widget.productId],
      );
      final all = FaqEntry.parse(product);
      final saved = all.where((e) => widget.store.isFavorite(favorite(e)));
      if (filter == _saved && saved.isEmpty) filter = _all;
      final shown = [
        for (final entry in all)
          if ((filter == _all ||
                  (filter == _saved
                      ? widget.store.isFavorite(favorite(entry))
                      : entry.category == filter)) &&
              matches(entry))
            entry,
      ];
      final categories = {for (final entry in all) entry.category};
      final filters = {
        _all: 'All',
        if (saved.isNotEmpty) _saved: 'Saved',
        if (categories.length > 1)
          for (final name in categories) name: name,
      };
      final title = widget.productId == '28023'
          ? 'Financial aid'
          : plainText(product['title']);
      // Without an account there are no answers to search.
      final locked = all.isEmpty && content.needsAccount;
      return ServicePanes(
        placeholder: const PanePlaceholder(title: 'Choose a question'),
        builder: (context, split) {
          if (split && !this.split) _keepOpen(context, all);
          this.split = split;
          return RidgePage(
            title: title.isEmpty ? 'Questions and answers' : title,
            onRefresh: contentRefresh(context, content),
            refreshLabel: 'Checking UCT’s answers',
            pinnedHeight: searchHeaderHeight(
              context,
              filters: filters.length > 1,
            ),
            pinned: locked
                ? null
                : SearchHeader(
                    field: RidgeSearchField(
                      hint: 'Search questions and answers',
                      controller: query,
                      onChanged: (_) => setState(() {}),
                    ),
                    filters: filters.length < 2
                        ? null
                        : (bleed) => RidgeChipBar<String>(
                            bleed: bleed,
                            gutter: bleed ? RidgeSpace.gutter : 0,
                            value: filter,
                            values: filters,
                            icons: const {
                              _saved: PhosphorIconsFill.bookmarkSimple,
                            },
                            onChanged: (value) =>
                                setState(() => filter = value),
                          ),
                  ),
            slivers: [
              if (all.isEmpty)
                ServiceSliver(
                  children: [
                    if (content.loading)
                      const _QuestionSkeleton()
                    else if (locked)
                      ContentSignIn(
                        store: widget.store,
                        title: 'UCT’s answers to common questions',
                        scene: DeskScene.questions,
                        gives: const [
                          RidgeBenefit(
                            PhosphorIconsDuotone.magnifyingGlass,
                            'Search, or look by subject',
                            RidgeHue.atlantic,
                          ),
                          RidgeBenefit(
                            PhosphorIconsDuotone.bookmarkSimple,
                            'Save the answers you need',
                            RidgeHue.disa,
                          ),
                        ],
                        again: 'Sign in again to see UCT’s answers.',
                      )
                    else if (content.trouble case final trouble?)
                      RidgeTrouble(
                        trouble,
                        what: 'the answers',
                        onRetry: contentRefresh(context, content),
                      )
                    else
                      const RidgeEmpty(
                        title: 'No answers yet',
                        message: 'They show up here when UCT publishes them.',
                      ),
                  ],
                )
              else if (shown.isEmpty)
                ServiceSliver(
                  children: [
                    RidgeEmpty(
                      title: 'No matching answers',
                      message:
                          'Try a shorter search, or look in all categories.',
                      action: RidgeButton(
                        label: 'Show all answers',
                        variant: RidgeButtonStyle.tonal,
                        onPressed: () => setState(() {
                          query.clear();
                          filter = _all;
                        }),
                      ),
                    ),
                  ],
                )
              else
                for (final (index, category) in {
                  for (final entry in shown) entry.category,
                }.indexed)
                  ServiceSliver(
                    top: index == 0 ? 4 : 0,
                    children: [
                      if (category.isNotEmpty)
                        RidgeSection(category, first: index == 0),
                      RidgeGroup(
                        inset: 16,
                        children: [
                          for (final entry in shown)
                            if (entry.category == category)
                              _Question(
                                key: entry.id == widget.initialEntry
                                    ? opened
                                    : ValueKey(entry.id),
                                entry: entry,
                                store: widget.store,
                                favorite: favorite(entry),
                                open: !split && expanded == entry.id,
                                beside: split,
                                onToggle: split
                                    ? () => _openAnswer(context, entry)
                                    : () => setState(
                                        () => expanded = expanded == entry.id
                                            ? null
                                            : entry.id,
                                      ),
                              ),
                        ],
                      ),
                    ],
                  ),
              if (all.isNotEmpty)
                ServiceSliver(
                  top: 0,
                  children: [ContentStatus(content: content)],
                ),
            ],
          );
        },
      );
    },
  );

  void _openAnswer(BuildContext context, FaqEntry entry) {
    expanded = entry.id;
    RidgeListDetail.open(
      context,
      _AnswerPage(
        entry: entry,
        store: widget.store,
        favorite: favorite(entry),
        product: widget.productId,
      ),
      id: entry.id,
    );
  }

  /// Carries the unfolded answer over when the screen becomes wide.
  void _keepOpen(BuildContext context, List<FaqEntry> all) {
    final entry = all.where((entry) => entry.id == expanded).firstOrNull;
    if (entry == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.mounted) _openAnswer(context, entry);
    });
  }
}

/// One answer, with room to read it.
class _AnswerPage extends StatelessWidget {
  const _AnswerPage({
    required this.entry,
    required this.store,
    required this.favorite,
    required this.product,
  });

  final FaqEntry entry;
  final CampusStore store;
  final String favorite;
  final String product;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([store, store.content]),
    builder: (context, _) => RidgePage(
      title: entry.title,
      longTitle: true,
      paint: context.rc.paint(RidgeHue.fynbos),
      seed: product,
      header: RidgeByline(
        name: entry.category.isEmpty ? 'UCT' : entry.category,
        detail: 'From UCT',
        icon: PhosphorIconsDuotone.question,
      ),
      children: [
        const SizedBox(height: RidgeSpace.l),
        RidgeCard(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 6),
          child: _Answer(entry: entry, store: store, favorite: favorite),
        ),
      ],
    ),
  );
}

/// What UCT wrote, where it points, and a bookmark.
class _Answer extends StatelessWidget {
  const _Answer({
    required this.entry,
    required this.store,
    required this.favorite,
  });

  final FaqEntry entry;
  final CampusStore store;
  final String favorite;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ServiceHtml(
        entry.description,
        onLink: (url) =>
            openServiceLink(context, store, url, title: entry.title),
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Wrap(
              spacing: 20,
              children: [
                for (final link in _links(entry))
                  RidgeButton(
                    label:
                        Uri.tryParse(link)?.host.replaceFirst('www.', '') ??
                        'Related information',
                    icon: serviceLinkLeaves(link)
                        ? PhosphorIconsRegular.arrowUpRight
                        : PhosphorIconsRegular.globeSimple,
                    variant: RidgeButtonStyle.quiet,
                    small: true,
                    onPressed: () => openServiceLink(
                      context,
                      store,
                      link,
                      title: entry.title,
                    ),
                  ),
              ],
            ),
          ),
          Transform.translate(
            offset: const Offset(12, -2),
            child: SaveButton(
              saved: store.isFavorite(favorite),
              onTap: () => store.toggleFavorite(favorite),
            ),
          ),
        ],
      ),
    ],
  );

  /// Addresses the answer mentions without linking them, and its source.
  static Set<String> _links(FaqEntry entry) {
    final linked = {
      for (final anchor
          in html.parseFragment(entry.description).querySelectorAll('a[href]'))
        anchor.attributes['href'],
    };
    final written = RegExp(r'(?:https?://|www\.)[^\s<>"\)]+')
        .allMatches(entry.description)
        .map((match) => match[0]!.replaceFirst(RegExp(r'[.,;]+$'), ''));
    return {
          for (final url in written)
            url.startsWith('www.') ? 'https://$url' : url,
          if (entry.url.startsWith('https:')) entry.url,
        }
        .where((url) => !linked.contains(url))
        .where((url) => Uri.tryParse(url)?.host.toLowerCase() != 'mydomain.com')
        .toSet();
  }
}

class _Question extends StatelessWidget {
  const _Question({
    super.key,
    required this.entry,
    required this.store,
    required this.favorite,
    required this.open,
    required this.beside,
    required this.onToggle,
  });

  final FaqEntry entry;
  final CampusStore store;
  final String favorite;
  final bool open;

  /// The answer opens in the next pane instead of unfolding here.
  final bool beside;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final saved = store.isFavorite(favorite);
    final chosen = beside && RidgeListDetail.selected(context) == entry.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          expanded: beside ? null : open,
          selected: chosen ? true : null,
          child: RidgePress(
            onTap: onToggle,
            haptic: true,
            depth: .985,
            child: AnimatedContainer(
              duration: context.reduceMotion
                  ? Duration.zero
                  : RidgeMotion.quick,
              color: c.neutralFill.withValues(
                alpha: chosen ? c.neutralFill.a : 0,
              ),
              padding: const EdgeInsets.fromLTRB(16, 15, 14, 15),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Text(entry.title, style: context.type.lead)),
                  if (saved && !open)
                    Padding(
                      padding: const EdgeInsets.only(left: 10, top: 3),
                      child: Icon(
                        PhosphorIconsFill.bookmarkSimple,
                        size: 15,
                        color: c.link,
                        semanticLabel: 'Saved',
                      ),
                    ),
                  const SizedBox(width: 12),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: AnimatedRotation(
                      turns: open
                          ? .5
                          : beside
                          ? -.25
                          : 0,
                      duration: context.reduceMotion
                          ? Duration.zero
                          : RidgeMotion.standard,
                      curve: RidgeMotion.curve,
                      child: Icon(
                        PhosphorIconsRegular.caretDown,
                        size: 17,
                        color: open ? c.ink : c.ink3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Unfold(
          open: open,
          builder: (context) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: _Answer(entry: entry, store: store, favorite: favorite),
          ),
        ),
      ],
    );
  }
}

class _QuestionSkeleton extends StatelessWidget {
  const _QuestionSkeleton();

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        const SkeletonBlock(width: 150, height: 20),
        const SizedBox(height: 24),
        for (final width in const [.82, .64, .9, .7, .55, .78])
          Padding(
            padding: const EdgeInsets.only(bottom: 34),
            child: FractionallySizedBox(
              widthFactor: width,
              child: const SkeletonBlock(height: 15),
            ),
          ),
      ],
    ),
  );
}
