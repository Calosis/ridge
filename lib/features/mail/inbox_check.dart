import '../../api/mail/outlook_client.dart';
import '../../api/portal/student_portal.dart';
import 'mail_glance.dart';

/// Asks Outlook how many messages are unread, so that Home can say it before
/// anybody has opened Mail.
///
/// One small request: two numbers of the inbox, nothing of a message. While
/// Mail is open it counts for itself, and this keeps quiet.
class InboxCheck {
  InboxCheck(this._portal, {this._client, this._now = DateTime.now});

  /// How long an answer is good for while Ridge stays open.
  static const _lasts = Duration(minutes: 2);

  final StudentPortal _portal;
  final DateTime Function() _now;
  OutlookClient? _client;
  bool _closed = false;

  /// The session that the rest is about.
  int? _generation;
  Future<void>? _running;
  DateTime? _answered;

  /// There is no mail to be had with this sign-in. Asking every few minutes
  /// would not change that, but the student may have connected it since.
  bool _refused = false;

  /// [asked] when the student wants to know now.
  Future<void> refresh({bool asked = false}) async {
    if (_closed || !_portal.authenticated) return;

    if (_generation != _portal.generation) {
      _generation = _portal.generation;
      _running = null;
      _answered = null;
      _refused = false;
    }
    final glance = MailGlance.writer(_portal);
    if (glance.inUse) return;
    if (_running case final running?) return running;
    if (!asked) {
      if (_refused && glance.value == null) return;
      if (_answered case final at?) {
        final since = _now().difference(at);
        if (!since.isNegative && since < _lasts) return;
      }
    }

    late final Future<void> running;
    running = _ask(glance, _portal.generation).whenComplete(() {
      if (identical(_running, running)) _running = null;
    });
    return _running = running;
  }

  Future<void> _ask(MailGlance glance, int generation) async {
    final before = glance.changes;
    try {
      final client = _client ??= OutlookClient(portal: _portal);
      final unread = await client.unreadInInbox();
      if (_closed || generation != _portal.generation) return;

      _answered = _now();
      _refused = false;
      // Whatever was read or counted in the meantime knows better.
      if (!glance.inUse && glance.changes == before) {
        glance.counted(unread, generation: generation);
      }
    } on MailConnectionRequired {
      if (generation == _portal.generation) _refused = true;
    } on Exception {
      // Nobody asked for this, so nobody is told. The next turn tries again.
    }
  }

  void dispose() {
    _closed = true;
    _client?.close();
  }
}
