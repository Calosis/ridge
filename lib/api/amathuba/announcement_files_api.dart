import 'dart:async';

import '../../data/amathuba/address_shape.dart';
import '../../data/amathuba/brightspace_json.dart';
import '../../data/amathuba/course_tools_models.dart';
import '../../data/amathuba/lasting_pictures.dart';
import '../transport/request_log.dart';
import 'amathuba_client.dart';
import 'learning_api.dart';
import 'told_read.dart';

export '../../data/amathuba/course_tools_models.dart' show LearningFile;

/// An announcement as the news of its course has it: where it is, its text and
/// the files that came with it.
typedef AnnouncementNews = ({
  OrgUnit course,
  String newsId,
  String html,
  List<LearningFile> files,
});

/// Pulse's query for an announcement leaves its files out, so they are read
/// from the news of the course.
extension AmathubaAnnouncementFiles on AmathubaClient {
  /// [courseId] is that of an update, [title] how the announcement is
  /// recognised, which may still be on its way. An answer always means that
  /// Amathuba said which files there are, also when there are none.
  Future<AnnouncementNews> announcementNews(
    String courseId,
    String id, {
    required FutureOr<String> title,
    bool preferCached = false,
  }) => learningRead(
    ('announcementNews', '$courseId:$id'),
    preferCached: preferCached,
    fetch: () => _find(courseId, id, title),
  );

  Future<String> announcementFilePath(
    AnnouncementNews news,
    LearningFile file,
  ) => lmsPath(
    'le',
    '${news.course}/news/${news.newsId}/attachments/${brightspaceId(file.id)}',
  );

  Future<AnnouncementNews> _find(
    String courseId,
    String id,
    FutureOr<String> title,
  ) async {
    logAnswer(
      'announcement id',
      id
          .replaceAll(RegExp(r'\d+'), '#')
          .replaceAll(RegExp('[A-Za-z]+'), 'x')
          .replaceAll(RegExp(r'[^#x/:_-]'), '.'),
    );
    final course = await orgUnitOf(courseId);
    if (course == null) {
      throw const AmathubaException.of(
        Trouble.gone,
        detail: 'No number for its course',
      );
    }

    AnnouncementNews answer(_NewsItem item) =>
        (course: course, newsId: item.id, html: item.html, files: item.files);
    if (RegExp(r'\d+$').stringMatch(id) case final number?) {
      try {
        final item = await toldRead(
          'announcement by id',
          read: () async =>
              lms('GET', await lmsPath('le', '$course/news/$number')),
          understand: _NewsItem.of,
        );
        // The number could be that of something else.
        if (item.called(await title)) return answer(item);
        logAnswer('announcement by id', 'another title');
      } on AmathubaException catch (error) {
        // For the same reason a refusal says nothing yet.
        if (!const {Trouble.gone, Trouble.notAllowed}.contains(error.trouble)) {
          rethrow;
        }
      }
    }

    final wanted = _NewsItem.plain(await title);
    final same = await toldRead(
      'announcements of the course',
      read: () async => lms('GET', await lmsPath('le', '$course/news/')),
      understand: (answer) =>
          brightspaceRows(answer)
              .where((row) => _NewsItem.titleOf(row) == wanted)
              .map(_NewsItem.of)
              .toList(),
    );
    logAnswer('announcements of the course', '${same.length} with that title');
    if (same.length == 1) return answer(same.single);
    throw const AmathubaException.of(
      Trouble.gone,
      detail: 'Not among the news of its course',
    );
  }
}

class _NewsItem {
  _NewsItem.of(Object? answer) : this._(brightspaceObject(answer));

  _NewsItem._(Map<String, dynamic> json)
    : title = titleOf(json),
      id = brightspaceId(json['Id']),
      html = switch (json['Body']) {
        {'Html': final String html} => html,
        _ => '',
      },
      // Without the list it is unknown whether there are any.
      files = brightspaceRows(json['Attachments'])
          .map(LearningFile.fromJson)
          .toList() {
    logAnswer('announcement files', '${files.length}');
    if (!requestLogging) return;
    for (final source in pictureSources(html).take(6)) {
      logAnswer('announcement picture', addressShape(source));
    }
  }

  final String title;
  final String id;
  final String html;
  final List<LearningFile> files;

  bool called(String other) => title.isNotEmpty && title == plain(other);

  static String titleOf(Map<String, dynamic> json) =>
      plain(json['Title']?.toString() ?? '');

  static String plain(String title) =>
      title.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();
}
