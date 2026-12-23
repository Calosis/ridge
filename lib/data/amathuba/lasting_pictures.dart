import 'package:html/parser.dart';

import 'course_address.dart';

/// Where the pictures of a text are, in their order. Empty for one that does
/// not say.
List<String> pictureSources(String html) => [
  for (final picture in parseFragment(html).querySelectorAll('img'))
    picture.attributes['src']?.trim() ?? '',
];

/// Pulse can hand out a text whose pictures are still in the folder for
/// uploads, long after that was emptied. The news of the course has the same
/// text with the same pictures, so the one in the same place is the one that
/// [temporary] was. Null when the news has none, or a temporary one as well.
CourseAddress? lastingPicture(
  Uri temporary, {
  required String text,
  required String news,
}) {
  final ours = pictureSources(text), theirs = pictureSources(news);
  if (ours.length != theirs.length) return null;

  final at = ours.indexWhere(
    (source) => CourseAddress(source).uri == temporary,
  );
  if (at < 0) return null;

  final found = CourseAddress(theirs[at]);
  return const {
        CourseAddressKind.tempFile,
        CourseAddressKind.mailPart,
        CourseAddressKind.none,
      }.contains(found.kind)
      ? null
      : found;
}
