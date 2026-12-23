import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../api/mail/outlook_client.dart';
import '../portal/portal_exception.dart';

/// How a [MailChange] ended.
class MailOutcome {
  const MailOutcome({
    this.failed = const [],
    this.message = '',
    this.notAllowed = false,
    this.unsure = false,
    this.retry,
  });

  /// These are back as they were.
  final List<MailMessage> failed;

  /// One short sentence for the student, empty when there is nothing to say.
  /// That includes an account change, which ends every change quietly.
  final String message;

  /// Ridge may not do this in this mailbox. Outlook web can.
  final bool notAllowed;

  /// Outlook did not answer, so the change may have been made after all.
  /// Loading the list again shows which.
  final bool unsure;

  /// Tries the ones that failed again. Null when that cannot help.
  final MailChange Function()? retry;

  bool get ok => failed.isEmpty;
}

/// Something done to one or more messages. It already shows when this exists.
class MailChange {
  MailChange._(this._actions, this._ops, this.label, this.done);

  final MailActions _actions;
  final List<_Op> _ops;

  /// What was done: "Archived", "3 messages moved to Courses".
  final String label;
  final Future<MailOutcome> done;

  /// How many messages it changed. Ones that were already so do not count.
  int get count => _ops.length;

  /// Puts every message back as it was. Safe while the change is still on its
  /// way: it waits its turn, and asks nothing for messages that never changed.
  MailChange undo() => _actions._undo(this);
}

enum _What { read, flag, move }

/// One change to one message.
class _Op {
  _Op(this.entry, this.what, {this.value = false, this.place = ''});

  final _Entry entry;
  final _What what;
  final bool value;
  final String place;

  /// How it showed when this was asked for, to go back to with undo.
  late final bool wasSet;
  late final String wasIn;

  /// Where it was and whether it was read, for the folder counts.
  late bool countedRead;
  late String countedIn;

  /// The change to the same message that has to finish first.
  Future<void>? after;
  final done = Completer<void>();
  bool failed = false;

  /// The folder count this belongs to, until a newer count includes it.
  int? finishedAt;
}

/// What is known about one message, and what is on its way to Outlook.
class _Entry {
  _Entry(this.message, this.place)
    : read = message.isRead,
      flagged = message.isFlagged;

  final MailMessage message;

  /// As Outlook last confirmed.
  bool read;
  bool flagged;
  String place;
  bool moved = false;

  final waiting = <_Op>[];

  _Op? _latest(_What what) => waiting.where((op) => op.what == what).lastOrNull;

  bool get showsRead => _latest(_What.read)?.value ?? read;

  bool get showsFlagged => _latest(_What.flag)?.value ?? flagged;

  String get showsIn => _latest(_What.move)?.place ?? place;

  bool get showsMoved => moved || _latest(_What.move) != null;
}

/// Everything a student can do to messages that exist, for one inbox page.
///
/// A change shows at once and is put back if Outlook refuses it. Messages that
/// moved stay in the lists they were loaded in and are hidden by [shows], so
/// they return to the same place. The folder counts follow along.
class MailActions extends ChangeNotifier {
  MailActions(this.client, {required this.sync, this.onInboxUnread})
    : _generation = client.portal.generation {
    client.portal.addListener(_sessionChanged);
  }

  final OutlookClient client;

  /// Tells every copy of a message what it looks like now, also when a change
  /// is put back.
  final void Function(String id, {bool? read, bool? flagged}) sync;

  /// Outlook accepted a change that makes the inbox count differ by this much.
  final void Function(int by)? onInboxUnread;

  static const _inbox = 'inbox';
  static const _all = '*';

  int _generation;
  bool _disposed = false;
  final _entries = <String, _Entry>{};

  /// Changes the last folder counts do not include yet.
  final _uncounted = <_Op>[];
  final _roles = <MailFolderKind, String>{};
  bool _rolesKnown = false;
  List<MailFolder> _loaded = const [];
  int _clock = 0;
  int _running = 0;
  Completer<void>? _idle;

  void _sessionChanged() {
    if (_generation == client.portal.generation) return;

    _generation = client.portal.generation;
    _entries.clear();
    _uncounted.clear();
    _roles.clear();
    _rolesKnown = false;
    _loaded = const [];
    // Nobody waits for what the last account still had on its way.
    _running = 0;
    _idle?.complete();
    _idle = null;
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  /// Completes when nothing of this account is on its way any more. Close the
  /// client after this, or leaving the page would cancel what was asked for.
  Future<void> get idle =>
      _running == 0 ? Future.value() : (_idle ??= Completer()).future;

  @override
  void dispose() {
    _disposed = true;
    client.portal.removeListener(_sessionChanged);
    super.dispose();
  }

  // Folders

  /// The same folder has a well-known name and an id.
  String _folder(String folder) {
    for (final kind in MailFolderKind.values) {
      if (kind != MailFolderKind.other && kind.wellKnown == folder) {
        return _roles[kind] ?? folder;
      }
    }
    return folder;
  }

  bool _same(String a, String b) => _folder(a) == _folder(b);

  /// Whether [message] belongs in the list of [folder], given what was done to
  /// it here. All mail leaves out what was deleted.
  bool shows(MailMessage message, String folder) {
    final entry = _entries[message.id];
    if (entry == null || !entry.showsMoved) return true;
    return folder == _all
        ? !_same(entry.showsIn, MailFolderKind.deleted.wellKnown)
        : _same(entry.showsIn, folder);
  }

  /// Applies changes that are still on their way to messages that were just
  /// loaded, which may be older than the change.
  void settle(Iterable<MailMessage> fresh) {
    for (final message in fresh) {
      final entry = _entries[message.id];
      if (entry == null || entry.waiting.isEmpty) continue;
      message
        ..isRead = entry.showsRead
        ..isFlagged = entry.showsFlagged;
    }
  }

  static const _names = {
    'inbox': MailFolderKind.inbox,
    'sent items': MailFolderKind.sent,
    'drafts': MailFolderKind.drafts,
    'archive': MailFolderKind.archive,
    'junk email': MailFolderKind.junk,
    'deleted items': MailFolderKind.deleted,
  };

  /// The folders as last loaded, with the changes since then counted in.
  List<MailFolder> get folders {
    final kinds = {for (final entry in _roles.entries) entry.value: entry.key};
    return [
      for (final folder in _loaded)
        () {
          var unread = folder.unread, total = folder.total;
          for (final op in _uncounted) {
            final (int read, int all) = _difference(op, folder.id);
            unread += read;
            total += all;
          }
          return folder.copyWith(
            unread: unread < 0 ? 0 : unread,
            total: total < 0 ? 0 : total,
            kind: kinds[folder.id],
          );
        }(),
    ];
  }

  (int, int) _difference(_Op op, String folder) {
    switch (op.what) {
      case _What.flag:
        return (0, 0);
      case _What.read:
        return (
          op.value != op.countedRead && _same(op.countedIn, folder)
              ? (op.value ? -1 : 1)
              : 0,
          0,
        );
      case _What.move:
        final by =
            (_same(op.place, folder) ? 1 : 0) -
            (_same(op.countedIn, folder) ? 1 : 0);
        return (op.countedRead ? 0 : by, by);
    }
  }

  /// Asks Outlook for the folders and their counts.
  Future<List<MailFolder>> loadFolders() async {
    final generation = _generation, started = ++_clock;
    final loaded = await client.folders();
    if (generation != _generation) return folders;

    _loaded = loaded;
    _uncounted.removeWhere(
      (op) => op.finishedAt != null && op.finishedAt! < started,
    );
    for (final folder in loaded) {
      final kind = _names[folder.name.trim().toLowerCase()];
      if (kind != null) _roles[kind] = folder.id;
    }
    if (!_rolesKnown) unawaited(_findRoles());
    _changed();
    return folders;
  }

  /// A mailbox in another language names these folders differently.
  Future<void> _findRoles() async {
    final generation = _generation;
    _rolesKnown = true;
    try {
      for (final kind in _names.values) {
        if (_roles.containsKey(kind)) continue;
        final id = await client.folderId(kind);
        if (generation != _generation || _disposed) return;
        if (id != null) _roles[kind] = id;
      }
      _changed();
    } on PortalException {
      // Names are enough until the next time the folders are loaded.
      if (generation == _generation) _rolesKnown = false;
    }
  }

  // Changes

  MailChange setRead(
    List<MailMessage> messages,
    bool read, {
    required String from,
  }) => _apply(
    _What.read,
    messages,
    from: from,
    value: read,
    label: (count) {
      final word = read ? 'read' : 'unread';
      return count == 1 ? 'Marked as $word' : '$count marked as $word';
    },
  );

  MailChange setFlagged(
    List<MailMessage> messages,
    bool flagged, {
    required String from,
  }) => _apply(
    _What.flag,
    messages,
    from: from,
    value: flagged,
    label: (count) => count == 1
        ? (flagged ? 'Flagged' : 'Flag removed')
        : '$count ${flagged ? 'flagged' : 'flags removed'}',
  );

  MailChange archive(List<MailMessage> messages, {required String from}) =>
      _apply(
        _What.move,
        messages,
        from: from,
        place: MailFolderKind.archive.wellKnown,
        label: (count) => count == 1 ? 'Archived' : '$count messages archived',
      );

  /// To Deleted Items, where Outlook keeps them. Never for good.
  MailChange delete(List<MailMessage> messages, {required String from}) =>
      _apply(
        _What.move,
        messages,
        from: from,
        place: MailFolderKind.deleted.wellKnown,
        label: (count) => count == 1
            ? 'Moved to Deleted Items'
            : '$count messages moved to Deleted Items',
      );

  MailChange move(
    List<MailMessage> messages,
    MailFolder to, {
    required String from,
  }) => _apply(
    _What.move,
    messages,
    from: from,
    place: to.id,
    label: (count) => count == 1
        ? 'Moved to ${to.name}'
        : '$count messages moved to ${to.name}',
  );

  MailChange _apply(
    _What what,
    List<MailMessage> messages, {
    required String from,
    required String Function(int count) label,
    bool value = false,
    String place = '',
  }) {
    final ops = <_Op>[];
    for (final message in messages) {
      final entry = _entry(message, from);
      final already = switch (what) {
        _What.read => entry.showsRead == value,
        _What.flag => entry.showsFlagged == value,
        _What.move => _same(entry.showsIn, place),
      };
      if (already) continue;
      ops.add(_Op(entry, what, value: value, place: place));
    }
    return _start(ops, label(ops.isEmpty ? messages.length : ops.length));
  }

  _Entry _entry(MailMessage message, String from) {
    // In the inbox, every message says which id the inbox has.
    if (from == _inbox &&
        message.folderId.isNotEmpty &&
        !(_entries[message.id]?.showsMoved ?? false)) {
      _roles.putIfAbsent(MailFolderKind.inbox, () => message.folderId);
    }
    final entry = _entries.putIfAbsent(
      message.id,
      () => _Entry(
        message,
        message.folderId.isNotEmpty
            ? message.folderId
            : from == _all
            ? _inbox
            : from,
      ),
    );
    if (entry.waiting.isEmpty) {
      // It may have been loaded again since the last change.
      entry
        ..read = message.isRead
        ..flagged = message.isFlagged;
    }
    return entry;
  }

  MailChange _undo(MailChange change) => _start([
    for (final op in change._ops)
      if (!op.failed && _entries[op.entry.message.id] == op.entry)
        _Op(op.entry, op.what, value: op.wasSet, place: op.wasIn),
  ], 'Undone');

  MailChange _start(List<_Op> ops, String label) {
    for (final op in ops) {
      final entry = op.entry;
      op
        ..wasSet = op.what == _What.flag ? entry.showsFlagged : entry.showsRead
        ..wasIn = entry.showsIn
        ..countedRead = entry.showsRead
        ..countedIn = entry.showsIn
        ..after = entry.waiting.lastOrNull?.done.future;
      entry.waiting.add(op);
      _uncounted.add(op);
      _show(entry);
    }
    if (ops.isNotEmpty) _changed();
    return MailChange._(this, ops, label, _finish(ops, label));
  }

  void _show(_Entry entry) {
    if (_disposed) return;
    sync(entry.message.id, read: entry.showsRead, flagged: entry.showsFlagged);
  }

  Future<MailOutcome> _finish(List<_Op> ops, String label) async {
    if (ops.isEmpty) return const MailOutcome();

    _running++;
    final generation = _generation;
    final errors = <Object>[];
    final queue = ops.iterator;
    Future<void> worker() async {
      while (queue.moveNext()) {
        final op = queue.current;
        await op.after;
        final error = await _run(op, generation);
        op.done.complete();
        if (error != null) errors.add(error);
      }
    }

    // Leaves room for reading while a long selection is on its way.
    await Future.wait([for (var i = 0; i < 3; i++) worker()]);
    if (generation != _generation) {
      return MailOutcome(failed: [for (final op in ops) op.entry.message]);
    }
    if (--_running == 0) {
      _idle?.complete();
      _idle = null;
    }
    final failed = ops.where((op) => op.failed).toList();
    if (failed.isEmpty) return const MailOutcome();

    final notAllowed = errors.any((error) => error is MailNotAllowed);
    return MailOutcome(
      failed: [for (final op in failed) op.entry.message],
      message: _message(failed, ops.length, errors),
      notAllowed: notAllowed,
      unsure: errors.any((error) => error is MailNoAnswer),
      retry: notAllowed || errors.every((error) => error is MailGone)
          ? null
          // The offer can outlive the account it was made to.
          : () => _start([
              if (generation == _generation)
                for (final op in failed)
                  _Op(op.entry, op.what, value: op.value, place: op.place),
            ], label),
    );
  }

  static String _message(List<_Op> failed, int all, List<Object> errors) {
    for (final error in errors) {
      if (error is MailNotAllowed || error is MailBusy) {
        return (error as PortalException).message;
      }
    }
    final didnt = switch (failed.first.what) {
      _What.move => 'didn’t move',
      _What.flag => 'didn’t keep that flag',
      _What.read => 'didn’t change',
    };
    if (all > 1) return '${failed.length} of $all messages $didnt.';
    return switch (errors.firstOrNull) {
      final MailNoAnswer error => error.message,
      final MailGone error => error.message,
      _ => 'That message $didnt.',
    };
  }

  /// Sends one change, and returns what went wrong. An account change ends it
  /// without a trace.
  Future<Object?> _run(_Op op, int generation) async {
    final entry = op.entry;
    Object? problem;
    var place = op.place;
    if (generation != _generation) return null;
    // An undo after a change that failed has nothing left to do.
    final needed = switch (op.what) {
      _What.read => entry.read != op.value,
      _What.flag => entry.flagged != op.value,
      _What.move => !_same(entry.place, op.place),
    };
    if (needed) {
      try {
        final id = entry.message.id;
        switch (op.what) {
          case _What.read:
            await client.setRead(id, op.value);
          case _What.flag:
            await client.setFlagged(id, op.value);
          case _What.move:
            place = await client.move(id, op.place);
        }
      } catch (error) {
        problem = error;
      }
    }
    if (generation != _generation) return null;

    final wasUnread = !entry.read, wasIn = entry.place;
    entry.waiting.remove(op);
    op
      ..failed = problem != null
      ..countedRead = !wasUnread
      ..countedIn = wasIn
      ..finishedAt = ++_clock;
    if (problem != null || !needed) _uncounted.remove(op);
    if (problem == null && needed) {
      switch (op.what) {
        case _What.read:
          entry.read = op.value;
        case _What.flag:
          entry.flagged = op.value;
        case _What.move:
          _learn(op.place, place);
          entry
            ..place = place
            ..moved = true;
      }
      final before = wasUnread && _same(wasIn, _inbox) ? 1 : 0;
      final after = !entry.read && _same(entry.place, _inbox) ? 1 : 0;
      if (before != after) onInboxUnread?.call(after - before);
    }
    _show(entry);
    _changed();
    return problem;
  }

  /// Moving to "archive" answers with the id of that folder.
  void _learn(String asked, String now) {
    if (asked == now) return;
    for (final kind in MailFolderKind.values) {
      if (kind != MailFolderKind.other && kind.wellKnown == asked) {
        _roles[kind] = now;
      }
    }
  }
}
