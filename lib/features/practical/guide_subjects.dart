import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../data/live/live.dart';
import '../../data/practical/guide_outline.dart';
import '../../data/practical/guide_shapes.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'guide_blocks.dart';
import 'guide_names.dart';
import 'guide_steps.dart';

/// The subjects of a page as a short list to choose from. A page with one
/// subject shows it.
class GuideChapters extends StatelessWidget {
  const GuideChapters(
    this.chapters, {
    super.key,
    required this.store,
    required this.paint,
    required this.progress,
    this.open,
    this.opensPage = false,
  });

  final List<GuideChapter> chapters;
  final CampusStore store;
  final RidgePaint paint;
  final GuideProgress progress;

  /// Which subject stands open: the first that matches, the first with steps
  /// or else the first when null, none when empty.
  final String? open;

  /// Whether nothing stands above it, so a heading needs no space there.
  final bool opensPage;

  @override
  Widget build(BuildContext context) {
    final subjects = [for (final chapter in chapters) ...chapter.subjects];
    final alone = subjects.length == 1;
    final opened = _opened(subjects);
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, chapter) in chapters.indexed) ...[
            if (chapter.title.isNotEmpty || alone && chapter.notice.isEmpty)
              RidgeSection(
                guideName(alone ? subjects.single.title : chapter.title).title,
                first: opensPage && index == 0,
              )
            else if (index > 0)
              const SizedBox(height: RidgeSpace.m),
            if (chapter.notice.isNotEmpty) _text(chapter.notice, ''),
            if (alone && chapter.subjects.isNotEmpty)
              RidgeCard(
                child: _text(subjects.single.shapes, subjects.single.title),
              )
            else if (chapter.subjects.isNotEmpty)
              RidgeFolds(
                key: ValueKey(chapter.subjects.first.title),
                _folds(chapter.subjects, opened),
              ),
          ],
        ],
      ),
    );
  }

  GuideSubject? _opened(List<GuideSubject> subjects) {
    final open = this.open;
    if (open == '' || subjects.isEmpty) return null;
    if (open != null) {
      final wanted = RegExp(open, caseSensitive: false);
      for (final subject in subjects) {
        if (wanted.hasMatch(subject.title)) return subject;
      }
    }
    return subjects.firstWhere(
      (subject) => subject.hasSteps,
      orElse: () => subjects.first,
    );
  }

  List<RidgeFold> _folds(List<GuideSubject> subjects, GuideSubject? opened) {
    final names = [for (final subject in subjects) guideName(subject.title)];
    // Pictures for all of them or for none, so that the names line up.
    final pictured = names.every((name) => name.icon != null);
    return [
      for (final (index, subject) in subjects.indexed)
        RidgeFold(
          title: names[index].title,
          summary: subject.summary,
          icon: pictured ? names[index].icon : null,
          color: paint.tone,
          value: subject.price ?? _count(subject),
          open: subject == opened,
          child: _text(subject.shapes, subject.title),
        ),
    ];
  }

  /// "29" next to a campus with 29 printers.
  static String? _count(GuideSubject subject) => switch (subject.shapes) {
    [PlacesShape(:final count)] => '$count',
    [NamesShape(:final names)] => '${names.length}',
    [PointsShape(:final items)]
        when items.length == 2 && items.every(_isName) =>
      '2',
    _ => null,
  };

  /// "Quad print room", and not "City buses stop on the main road."
  static bool _isName(LiveItem item) =>
      item.nested == null &&
      item.text.length <= 50 &&
      !item.text.trimRight().endsWith('.');

  Widget _text(List<GuideShape> shapes, String name) => GuideShapes(
    shapes,
    store: store,
    paint: paint,
    progress: progress,
    name: name,
  );
}
