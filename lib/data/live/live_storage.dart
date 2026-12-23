import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:path_provider/path_provider.dart';

/// The last good reply of one source, as the server sent it.
///
/// The reply itself is kept rather than what was read from it, so that a newer
/// version of Ridge reads it with a newer parser, also without a connection.
@immutable
class SavedReply {
  const SavedReply({
    required this.address,
    required this.checkedAt,
    required this.bytes,
    this.etag,
    this.modified,
  });

  final Uri address;
  final DateTime checkedAt;
  final Uint8List bytes;

  /// What the server wants to hear back to answer "not modified".
  final String? etag;
  final String? modified;

  SavedReply checkedAgain(DateTime at) => SavedReply(
    address: address,
    checkedAt: at,
    bytes: bytes,
    etag: etag,
    modified: modified,
  );

  static const _format = 1;

  /// One line of JSON about the reply, then the reply.
  Uint8List encode() => Uint8List.fromList(
    gzip.encode([
      ...utf8.encode(
        jsonEncode({
          'format': _format,
          'address': '$address',
          'checked': checkedAt.toUtc().toIso8601String(),
          'length': bytes.length,
          'etag': ?etag,
          'modified': ?modified,
        }),
      ),
      0x0a,
      ...bytes,
    ]),
  );

  /// Throws a [FormatException] when this is not such a file, or half of one.
  static SavedReply decode(Uint8List file) {
    final data = Uint8List.fromList(gzip.decode(file));
    final end = data.indexOf(0x0a);
    if (end < 0) throw const FormatException('No header');
    final about = jsonDecode(utf8.decode(data.sublist(0, end)));
    if (about
        case {
          'format': _format,
          'address': final String address,
          'checked': final String checked,
          'length': final int length,
        }
        when length == data.length - end - 1) {
      return SavedReply(
        address: Uri.parse(address),
        checkedAt: DateTime.parse(checked),
        bytes: data.sublist(end + 1),
        etag: about['etag'] as String?,
        modified: about['modified'] as String?,
      );
    }
    throw const FormatException('Not a saved reply');
  }
}

/// Keeps the last good reply of each source on the phone.
///
/// Public pages only: nothing in here belongs to an account, so signing out
/// leaves it alone. The system may clear it whenever it needs the room.
abstract interface class LiveStorage {
  /// Files in the app's cache folder.
  factory LiveStorage.files({Future<Directory> Function()? folder}) =
      _FileStorage;

  /// Gone when the app closes. For tests.
  factory LiveStorage.memory() = _MemoryStorage;

  /// Null when there is none, or none that can still be read.
  Future<SavedReply?> read(String id);

  /// Never throws: a page that cannot be saved is still shown.
  Future<void> write(String id, SavedReply reply);

  /// Removes all but the [newest] copies whose id starts with [prefix].
  Future<void> trim(String prefix, int newest);
}

class _MemoryStorage implements LiveStorage {
  final _saved = <String, SavedReply>{};

  @override
  Future<SavedReply?> read(String id) async => _saved[id];

  @override
  Future<void> write(String id, SavedReply reply) async => _saved[id] = reply;

  @override
  Future<void> trim(String prefix, int newest) async {
    final old =
        _saved.entries.where((entry) => entry.key.startsWith(prefix)).toList()
          ..sort((a, b) => b.value.checkedAt.compareTo(a.value.checkedAt));
    for (final entry in old.skip(newest)) {
      _saved.remove(entry.key);
    }
  }
}

class _FileStorage implements LiveStorage {
  _FileStorage({Future<Directory> Function()? folder})
    : _cache = folder ?? getApplicationCacheDirectory;

  final Future<Directory> Function() _cache;
  static const _extension = '.reply';

  /// Where there is no folder, copies last as long as the app is open.
  final _fallback = _MemoryStorage();
  Future<Directory?>? _opened;

  Future<Directory?> _folder() => _opened ??= _open();

  Future<Directory?> _open() async {
    try {
      return Directory('${(await _cache()).path}/live');
    } on MissingPluginException {
      return null;
    } on MissingPlatformDirectoryException {
      return null;
    }
  }

  @override
  Future<SavedReply?> read(String id) async {
    final folder = await _folder();
    if (folder == null) return _fallback.read(id);

    try {
      final file = File('${folder.path}/$id$_extension');
      return SavedReply.decode(await file.readAsBytes());
    } on FileSystemException {
      return null;
    } on FormatException {
      // Written by another version, or cut short.
      return null;
    }
  }

  @override
  Future<void> write(String id, SavedReply reply) async {
    final folder = await _folder();
    if (folder == null) return _fallback.write(id, reply);

    try {
      // Made again every time, because the system may have cleared it.
      await folder.create(recursive: true);
      final file = File('${folder.path}/$id$_extension');
      final next = File('${file.path}.next');
      await next.writeAsBytes(reply.encode(), flush: true);
      await next.rename(file.path);
    } on FileSystemException {
      // No room, or no longer there. The next check tries again.
    }
  }

  @override
  Future<void> trim(String prefix, int newest) async {
    final folder = await _folder();
    if (folder == null) return _fallback.trim(prefix, newest);

    try {
      final files = <(DateTime, File)>[];
      await for (final entry in folder.list()) {
        final name = entry.uri.pathSegments.last;
        if (entry is File &&
            name.startsWith(prefix) &&
            name.endsWith(_extension)) {
          files.add((await entry.lastModified(), entry));
        }
      }
      files.sort((a, b) => b.$1.compareTo(a.$1));
      for (final (_, file) in files.skip(newest)) {
        await file.delete();
      }
    } on FileSystemException {
      // Cleared in the meantime.
    }
  }
}
