import 'package:flutter/foundation.dart';

import '../../api/portal/student_portal.dart';
import '../../data/mail/mail_models.dart';

/// How many unread messages the inbox held, and when Outlook said so.
typedef MailUnread = ({int unread, DateTime at});

/// What other screens may say about the inbox without asking Outlook anything.
///
/// The inbox fills this in from requests it makes anyway, and the `InboxCheck`
/// while Mail is closed. It lives in memory, belongs to one signed-in session,
/// and is null whenever the count is not known. Null is not zero: show nothing
/// rather than "0 unread".
class MailGlance extends ChangeNotifier
    implements ValueListenable<MailUnread?> {
  MailGlance._(this._portal) : _generation = _portal.generation {
    _portal.addListener(_sessionChanged);
  }

  static final _glances = Expando<MailGlance>();

  static ValueListenable<MailUnread?> of(StudentPortal portal) =>
      writer(portal);

  /// For the inbox and its check only. Everything else reads through [of].
  static MailGlance writer(StudentPortal portal) =>
      _glances[portal] ??= MailGlance._(portal);

  final StudentPortal _portal;
  int _generation;
  MailUnread? _value;
  int _open = 0;

  /// Mail is open, or still finishing what was asked for in it, and counts for
  /// itself.
  bool get inUse => _open > 0;

  void opened() => _open++;

  void closed() => _open--;

  /// Goes up with everything that Mail finds out, so that an older answer can
  /// tell that it is late.
  int get changes => _changes;
  int _changes = 0;

  /// Checked against the session on every read, because a sign-out moves the
  /// generation before it tells its listeners.
  @override
  MailUnread? get value => _generation == _portal.generation ? _value : null;

  void _sessionChanged() {
    if (_generation == _portal.generation) return;

    _generation = _portal.generation;
    if (_value == null) return;
    _value = null;
    notifyListeners();
  }

  void _set(MailUnread? next) {
    if (next == _value) return;
    _value = next;
    notifyListeners();
  }

  /// Records a successful inbox load made under [generation].
  ///
  /// [inbox] is null when the folder list has no inbox. A missing count
  /// reaches us as zero, so a zero that the [messages] contradict is unknown.
  void inboxLoaded({
    required int generation,
    required MailFolder? inbox,
    required Iterable<MailMessage> messages,
  }) {
    if (generation != _portal.generation) return;

    _sessionChanged();
    _changes++;
    if (inbox == null) return;
    final missing =
        inbox.unread == 0 &&
        (messages.any((m) => !m.isRead) ||
            inbox.total == 0 && messages.isNotEmpty);
    _set(missing ? null : (unread: inbox.unread, at: DateTime.now()));
  }

  /// Records what Outlook answered to the question for this number alone, or
  /// null when it did not say.
  void counted(int? unread, {required int generation}) {
    if (generation != _portal.generation) return;

    _sessionChanged();
    _set(unread == null ? null : (unread: unread, at: DateTime.now()));
  }

  /// Keeps the count in step after Outlook accepted a change made in Ridge:
  /// -1 for an inbox message marked read, 1 for one marked unread.
  void changed(int by, {required int generation}) {
    if (generation != _portal.generation) return;
    _changes++;
    final current = value;
    if (current == null) return;

    _set((unread: (current.unread + by).clamp(0, 1 << 31), at: current.at));
  }
}
