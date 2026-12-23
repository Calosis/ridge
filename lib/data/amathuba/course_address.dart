import 'dart:convert';
import 'dart:typed_data';

/// Where a picture or a file in the text of a course is kept, because each
/// place is asked in another way. [name] is all the log says about an address.
enum CourseAddressKind {
  /// In the text itself.
  embedded('in the text'),

  /// Among the files of the course, under `/content/`.
  courseFile('course file'),

  /// What the editor of Amathuba stored for one text.
  storedFile('stored file'),

  /// Where the editor keeps a picture until the text is saved. A text can
  /// still point there when it is long gone.
  tempFile('temporary file'),

  /// A link the editor made to a file of the course.
  fileLink('file link'),
  api('api'),

  /// Any other address of Amathuba. It is asked without a sign-in: a text that
  /// somebody else wrote must not make the student's account do anything.
  page('other address'),

  /// Another site.
  web('other site'),

  /// Part of a mail that the text was pasted from. It never came along.
  mailPart('part of a mail'),
  none('no address');

  const CourseAddressKind(this.name);

  final String name;

  /// Whether Amathuba only gives it to someone who is signed in.
  bool get needsSignIn => switch (this) {
    courseFile || storedFile || tempFile || fileLink || api => true,
    _ => false,
  };
}

/// Where something in the text of a course is, and how to ask for it.
class CourseAddress {
  const CourseAddress._(this.kind, this.uri);

  /// What a lecturer or a student wrote, as Amathuba itself would read it.
  factory CourseAddress(String source) {
    final text = source.trim();
    final uri = text.isEmpty ? null : Uri.tryParse(text.replaceAll(' ', '%20'));
    if (uri == null) return const CourseAddress._(CourseAddressKind.none, null);
    switch (uri.scheme.toLowerCase()) {
      case 'data':
        return CourseAddress._(CourseAddressKind.embedded, uri);
      case 'cid' || 'mid':
        return CourseAddress._(CourseAddressKind.mailPart, uri);
      case '' || 'http' || 'https':
        break;
      default:
        return const CourseAddress._(CourseAddressKind.none, null);
    }

    var full = origin.resolveUri(uri).removeFragment();
    if (full.scheme == 'http') full = full.replace(scheme: 'https');
    if (full.host != origin.host) {
      return CourseAddress._(CourseAddressKind.web, full);
    }
    return allows(full)
        ? CourseAddress._(_kindOf(full), full)
        : const CourseAddress._(CourseAddressKind.none, null);
  }

  static final origin = Uri.https('amathuba.uct.ac.za', '/');

  final CourseAddressKind kind;
  final Uri? uri;

  static CourseAddressKind _kindOf(Uri uri) {
    final path = uri.path.toLowerCase();
    if (path.startsWith('/content/') || path.startsWith('/shared/')) {
      return CourseAddressKind.courseFile;
    }
    if (path.startsWith('/d2l/common/viewfile.d2lfile/')) {
      return CourseAddressKind.storedFile;
    }
    if (_uploaded.hasMatch(path)) return CourseAddressKind.tempFile;
    if (path.startsWith('/d2l/api/')) return CourseAddressKind.api;
    final linked =
        path == '/d2l/common/dialogs/quicklink/quicklink.d2l' &&
        uri.queryParameters['type']?.toLowerCase() == 'coursefile';
    return linked || _topicFile.hasMatch(path)
        ? CourseAddressKind.fileLink
        : CourseAddressKind.page;
  }

  static final _uploaded = RegExp(r'^/d2l/lp/files/temp/[^/]+/view$');

  static final _topicFile = RegExp(
    r'^/d2l/le/content/\d+/topics/files/download/\d+/directfiletopicdownload$',
  );

  /// Whether the student's sign-in may go to [uri]: Amathuba's own host and
  /// nowhere else, and none of the pages that begin or end a sign-in. A text
  /// that somebody else wrote decides what is asked here.
  static bool allows(Uri uri) =>
      isAmathuba(uri) &&
      !isSignIn(uri) &&
      !uri.pathSegments.any((part) => part == '..' || part == '.');

  static bool isAmathuba(Uri uri) =>
      uri.scheme == 'https' &&
      uri.host == origin.host &&
      uri.port == 443 &&
      uri.userInfo.isEmpty;

  /// Where Amathuba sends whoever is not signed in.
  static bool isSignIn(Uri uri) => RegExp(
    r'^/+d2l/+(?:login|logout|lp/+(?:auth|logout|logon))',
    caseSensitive: false,
  ).hasMatch(uri.path);

  /// The bytes of an [CourseAddressKind.embedded] picture, or null.
  Uint8List? get embedded {
    try {
      return uri?.data?.contentAsBytes();
    } on FormatException {
      return null;
    }
  }
}

/// The empty picture Amathuba answers with, as if all were well, when it does
/// not want to give a stored one: wide, see-through and very small.
bool isStandIn(Uint8List bytes) {
  if (bytes.length < 24 || bytes.length > 8000) return false;
  if (ascii.decode(bytes.sublist(1, 4), allowInvalid: true) != 'PNG') {
    return false;
  }
  final size = ByteData.sublistView(bytes, 16, 24);
  return size.getUint32(0) == 980 && size.getUint32(4) == 200;
}
