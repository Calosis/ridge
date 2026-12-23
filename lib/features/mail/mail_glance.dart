import 'package:flutter/foundation.dart';

import '../../api/portal/student_portal.dart';
import '../../data/mail/mail_models.dart';

/// How many unread messages the inbox held, and when Outlook said so.
typedef MailUnread = ({int unread, DateTime at});

/// What other screens may say about the inbox without asking Outlook anything.
///
/// The inbox fills this in from requests it makes anyway. It lives in memory,
/// belongs to one signed-in session, and is null whenever the count is not
/// known. Null is not zero: show nothing rather than "0 unread".
class MailGlance extends ChangeNotifier
    implements ValueListenable<MailUnread?> {
  MailGlance._(this._portal) : _generation = _portal.generation {
    _portal.addListener(_sessionChanged);
  }

  static final _glances = Expando<MailGlance>();

  static ValueListenable<MailUnread?> of(StudentPortal portal) =>
      writer(portal);

  /// For the inbox only. Everything else reads through [of].
  static MailGlance writer(StudentPortal portal) =>
      _glances[portal] ??= MailGlance._(portal);

  final StudentPortal _portal;
  int _generation;
  MailUnread? _value;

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
    if (inbox == null) return;
    final missing =
        inbox.unread == 0 &&
        (messages.any((m) => !m.isRead) ||
            inbox.total == 0 && messages.isNotEmpty);
    _set(missing ? null : (unread: inbox.unread, at: DateTime.now()));
  }

  /// Keeps the count in step after Outlook accepted a change made in Ridge:
  /// -1 for an inbox message marked read, 1 for one marked unread.
  void changed(int by, {required int generation}) {
    final current = value;
    if (generation != _portal.generation || current == null) return;

    _set((unread: (current.unread + by).clamp(0, 1 << 31), at: current.at));
  }
}
