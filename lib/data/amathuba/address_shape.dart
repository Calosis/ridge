/// What an address in a text looks like, for a log that must not say what it
/// is: "from the top d2l/le/news/#/x.png ?ou". Only words that every
/// Brightspace uses are kept. Numbers become #, everything else x.
String addressShape(String source) {
  final text = source.trim();
  if (text.isEmpty) return 'empty';
  final uri = Uri.tryParse(text.replaceAll(' ', '%20'));
  if (uri == null) return 'not an address';
  if (uri.hasScheme && !const {'http', 'https'}.contains(uri.scheme)) {
    return const {'data', 'cid', 'blob', 'file', 'mid'}.contains(uri.scheme)
        ? uri.scheme
        : 'another kind of address';
  }

  final start = uri.hasAuthority
      ? 'absolute'
      : text.startsWith('/')
      ? 'from the top'
      : 'relative';
  final names = uri.queryParametersAll.keys.map(
    (name) => _parameters.contains(name.toLowerCase()) ? name : 'x',
  );
  return [
    start,
    uri.pathSegments.map(_part).join('/'),
    if (names.isNotEmpty) '?${names.join('&')}',
  ].join(' ');
}

String _part(String part) {
  final known = part.toLowerCase();
  if (part.isEmpty || part == '..' || _words.contains(known)) return known;
  if (RegExp(r'^\d+$').hasMatch(part)) return '#';

  final ending = RegExp(r'\.([a-z0-9]{2,8})$').firstMatch(known)?[1];
  return [
    // A folder of a course begins with the number of the course.
    if (RegExp(r'^\d+-').hasMatch(part)) '#-',
    'x',
    if (_endings.contains(ending)) '.$ending',
  ].join();
}

const _words = {
  ...{'d2l', 'common', 'le', 'lp', 'lms', 'lor', 'ep', 'api', 'content'},
  ...{'enforced', 'shared', 'news', 'attachments', 'view', 'viewattachment'},
  ...{'viewfile.d2lfile', 'viewfile', 'database', 'img', 'images', 'image'},
  ...{'dialogs', 'quicklink', 'quicklink.d2l', 'managefiles', 'file', 'files'},
  ...{'topics', 'download', 'directfiletopicdownload', 'home', 'widget'},
  ...{'fileviewer', 'viewer', 'dropbox', 'discussions', 'lessons', 'orgunit'},
  ...{'imagebanner', 'theme', 'userfiles', 'user', 'profile', 'main.d2l'},
  ...{'announcements', 'preview', 'temp', 'uploads', 'upload', 'static'},
};

const _endings = {
  ...{'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'svg', 'heic', 'tif', 'tiff'},
  ...{'pdf', 'html', 'htm', 'd2l', 'd2lfile', 'aspx', 'ashx', 'emz', 'wmz'},
};

const _parameters = {
  ...{'ou', 'type', 'fileid', 'id', 'd2lsessionval', '_', 'rcode', 'itemid'},
  ...{'newsid', 'size', 'width', 'height', 'v', 'filename', 'path', 'isinline'},
  ...{'contextid', 'display', 'inline', 'newsitemid', 'ispopup', 'target'},
};
