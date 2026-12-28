import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/amathuba/announcement_files_api.dart';
import '../../api/amathuba/learning_api.dart';
import '../../data/amathuba/course_address.dart';
import '../../data/amathuba/lasting_pictures.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import 'assignments/learning_file_row.dart';
import 'files_saved.dart';
import 'learning_web_button.dart';

/// The words of an announcement and what only the news of its course has: the
/// files that came with it, and where its pictures are kept.
///
/// When Amathuba does not say whether there are files, one line says so:
/// "please read the attached" must not lead to nothing.
class AnnouncementContent extends StatefulWidget {
  const AnnouncementContent({
    super.key,
    required this.client,
    required this.courseId,
    required this.id,
    required this.announcement,
    required this.words,
    this.coming,
  });

  final AmathubaClient client;

  /// As an update has it. Empty when it did not say which course it is about.
  final String courseId;
  final String id;

  /// Another one after a refresh, and then the files are asked for again.
  final AmathubaAnnouncement announcement;
  final Widget words;

  /// The news of the course, when they were asked for together with the words.
  final Future<AnnouncementNews>? coming;

  @override
  State<AnnouncementContent> createState() => _AnnouncementContentState();
}

class _AnnouncementContentState extends State<AnnouncementContent> {
  AnnouncementNews? news;
  Object? error;

  /// For the way into Amathuba, when that is all that is left.
  OrgUnit? course;
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    _tellPictures();
    unawaited(_load(coming: widget.coming, preferCached: true));
  }

  @override
  void didUpdateWidget(covariant AnnouncementContent old) {
    super.didUpdateWidget(old);
    final other = old.id != widget.id || old.client != widget.client;
    if (other) news = null;
    if (other || old.announcement != widget.announcement) {
      _tellPictures();
      unawaited(_load());
    }
  }

  /// Before the words are built, because their pictures are asked for then.
  void _tellPictures() {
    final client = widget.client;
    final courseId = widget.courseId, id = widget.id;
    final AmathubaAnnouncement(:title, body: text) = widget.announcement;
    for (final source in pictureSources(text)) {
      final CourseAddress(:kind, :uri) = CourseAddress(source);
      if (kind != CourseAddressKind.tempFile) continue;
      client.courseFiles.lookFor(uri!, () async {
        final news = await client.announcementNews(
          courseId,
          id,
          title: title,
          preferCached: true,
        );
        return lastingPicture(uri, text: text, news: news.html);
      });
    }
  }

  Future<void> _load({
    Future<AnnouncementNews>? coming,
    bool preferCached = false,
  }) async {
    final asked = ++_asked;
    AnnouncementNews? came;
    Object? trouble;
    OrgUnit? number;
    try {
      came =
          await (coming ??
              widget.client.announcementNews(
                widget.courseId,
                widget.id,
                title: widget.announcement.title,
                preferCached: preferCached,
              ));
    } catch (e) {
      trouble = e;
      try {
        number = await widget.client.orgUnitOf(widget.courseId);
      } catch (_) {
        // Then the way leads to the start page of Amathuba.
      }
    }
    if (!mounted || asked != _asked) return;
    setState(() {
      // What is on the page already stays when a refresh fails.
      news = came ?? news;
      error = news == null ? trouble : null;
      course = number;
    });
  }

  void _retry() {
    setState(() => error = null);
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      widget.words,
      RidgeResize(
        alignment: Alignment.topLeft,
        child: switch ((news, error)) {
          (null, null) => const Padding(
            padding: EdgeInsets.only(top: RidgeSpace.xl),
            child: RidgeSkeleton(child: SkeletonBlock(width: 150)),
          ),
          (null, final error?) => _unknown(context, troubleOf(error)),
          (final news?, _) => _files(news),
        },
      ),
    ],
  );

  Widget _files(AnnouncementNews news) => news.files.isEmpty
      ? const SizedBox(width: double.infinity)
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RidgeSection(
              news.files.length == 1 ? 'Attached file' : 'Attached files',
            ),
            RidgeGroup(
              children: [
                for (final file in news.files)
                  LearningFileRow(
                    key: ValueKey(file.id),
                    file: file,
                    client: widget.client,
                    shelf: FileShelf.announcements,
                    path: () => widget.client.announcementFilePath(news, file),
                  ),
              ],
            ),
          ],
        );

  Widget _unknown(BuildContext context, Trouble trouble) {
    const words = 'Ridge couldn’t check whether this has files.';
    if (trouble == Trouble.superseded) return const SizedBox.shrink();
    if (!trouble.passes) {
      return LearningWebButton.row(
        orgUnitId: course,
        tool: 'Announcements',
        detail: words,
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: RidgeSpace.l),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: RidgeSpace.m,
        children: [
          Text(words, style: context.type.meta),
          RidgeButton(
            label: 'Try again',
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: _retry,
          ),
        ],
      ),
    );
  }
}
