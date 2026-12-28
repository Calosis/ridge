import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../data/freshness.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import 'content_status.dart';
import 'service_look.dart';
import 'service_navigation.dart';
import 'service_widgets.dart';

typedef NewsStory = ({String title, String url, String description});

/// UCT's headlines, set like the front page of a paper.
class NewsPage extends StatefulWidget {
  const NewsPage({super.key, required this.store, required this.feature});

  final CampusStore store;
  final UctFeature feature;

  @override
  State<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends State<NewsPage> {
  List<NewsStory>? stories;
  DateTime? at;
  Object? trouble;
  bool loading = false;
  int _request = 0;
  late bool signedIn;

  StudentPortal get portal => widget.store.studentPortal;

  /// UCT gives its news to signed-in accounts only.
  bool get locked => widget.store.content.needsAccount;

  @override
  void initState() {
    super.initState();
    signedIn = portal.authenticated;
    if (!locked) unawaited(load());
    portal.addListener(session);
  }

  void session() {
    final before = signedIn;
    signedIn = portal.authenticated;
    signedIn && !before ? load() : setState(() {});
  }

  @override
  void dispose() {
    _request++;
    portal.removeListener(session);
    super.dispose();
  }

  /// Keeps the stories on the page meanwhile, and when it is in vain. [asked]
  /// when the student wants newer ones, who is then told.
  Future<void> load({bool asked = false}) async {
    final request = ++_request;
    setState(() {
      loading = true;
      trouble = null;
    });
    try {
      final loaded = await portal.news(
        widget.feature.feeds.first.url,
        menuCode: widget.feature.id,
      );
      if (request != _request) return;
      setState(() {
        stories = loaded;
        at = DateTime.now();
      });
    } catch (e) {
      if (request != _request) return;
      setState(() => trouble = e);
      if (asked && (stories?.isNotEmpty ?? false) && mounted) {
        showRidgeTrouble(context, e, onRetry: refresh);
      }
    } finally {
      if (request == _request) setState(() => loading = false);
    }
  }

  Future<void> refresh() => load(asked: true);

  void _open(BuildContext context, NewsStory story) => openServiceLink(
    context,
    widget.store,
    story.url,
    title: story.title,
    id: story.url,
  );

  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) {
      final stories = this.stories ?? const <NewsStory>[];
      return ServicePanes(
        placeholder: const PanePlaceholder(title: 'Choose a story'),
        builder: (context, split) => RidgePage(
          title: serviceName(widget.feature),
          onRefresh: locked ? null : refresh,
          refreshLabel: 'Checking for news',
          slivers: [
            if (stories.isNotEmpty) ...[
              ServiceSliver(
                top: 6,
                children: [
                  _Lead(
                    story: stories.first,
                    onTap: () => _open(context, stories.first),
                  ),
                ],
              ),
              if (stories.length > 1)
                SliverPadding(
                  padding: ridgeGutters(context).copyWith(top: 12),
                  sliver: RidgeSliverGroup(
                    inset: 16,
                    itemCount: stories.length - 1,
                    itemBuilder: (context, index) => _Story(
                      story: stories[index + 1],
                      onTap: () => _open(context, stories[index + 1]),
                    ),
                  ),
                ),
              ServiceSliver(
                top: RidgeSpace.xl,
                children: [
                  RidgeUpdated(
                    at,
                    goodFor: GoodFor.days,
                    loading: loading,
                    onRetry: locked ? null : refresh,
                  ),
                ],
              ),
            ] else
              ServiceSliver(
                children: [
                  if (locked)
                    ContentSignIn(
                      store: widget.store,
                      title: 'News from UCT',
                      scene: DeskScene.news,
                      gives: const [
                        RidgeBenefit(
                          PhosphorIconsDuotone.newspaper,
                          'The newest stories from UCT',
                          RidgeHue.atlantic,
                        ),
                        RidgeBenefit(
                          PhosphorIconsDuotone.bookOpenText,
                          'Read them here in full',
                          RidgeHue.kelp,
                        ),
                      ],
                      again: 'Sign in again to see UCT’s news.',
                    )
                  else if (loading)
                    const _NewsSkeleton()
                  else if (trouble case final trouble?)
                    RidgeTrouble(trouble, what: 'the news', onRetry: refresh)
                  else
                    const RidgeEmpty(
                      title: 'No stories right now',
                      message: 'New ones show up here when UCT publishes them.',
                    ),
                ],
              ),
          ],
        ),
      );
    },
  );
}

/// The first story: a painted cover with its summary under it, on one card.
class _Lead extends StatelessWidget {
  const _Lead({required this.story, required this.onTap});

  final NewsStory story;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final paint = context.rc.paint(RidgeColors.hueFor(story.title));
    return Semantics(
      selected: RidgeListDetail.selected(context) == story.url ? true : null,
      child: RidgeCard(
        onTap: onTap,
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RidgeCover(
              paint: paint,
              seed: story.title,
              radius: RidgeRadius.control,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: context.window.short ? 96 : 168,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Icon(PhosphorIconsDuotone.newspaper, size: 26),
                    const SizedBox(height: 24),
                    Text(
                      story.title,
                      style: context.type.heading.copyWith(
                        color: paint.onSolid,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (story.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
                child: Text(
                  story.description,
                  maxLines: titleLines(context, 3),
                  overflow: TextOverflow.ellipsis,
                  style: context.type.body.copyWith(color: context.rc.ink2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Story extends StatelessWidget {
  const _Story({required this.story, required this.onTap});

  final NewsStory story;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final chosen = RidgeListDetail.selected(context) == story.url;
    return ChosenRow(
      chosen: chosen,
      child: Semantics(
        container: true,
        selected: chosen ? true : null,
        child: RidgePress(
          onTap: onTap,
          depth: .985,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            child: SizedBox(
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(story.title, style: context.type.lead),
                  if (story.description.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        story.description,
                        maxLines: titleLines(context, 2),
                        overflow: TextOverflow.ellipsis,
                        style: context.type.meta,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NewsSkeleton extends StatelessWidget implements RidgeStandIn {
  const _NewsSkeleton();

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        const SkeletonBlock(height: 200, radius: RidgeRadius.card),
        const SizedBox(height: 18),
        const SkeletonBlock(),
        const SizedBox(height: 9),
        const FractionallySizedBox(widthFactor: .85, child: SkeletonBlock()),
        for (var i = 0; i < 4; i++) ...[
          const SizedBox(height: 40),
          const FractionallySizedBox(
            widthFactor: .9,
            child: SkeletonBlock(height: 16),
          ),
          const SizedBox(height: 11),
          const FractionallySizedBox(widthFactor: .75, child: SkeletonBlock()),
        ],
      ],
    ),
  );
}
