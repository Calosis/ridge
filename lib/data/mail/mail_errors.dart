import '../portal/portal_exception.dart';
import 'mail_access.dart';

/// Microsoft refused this for the signed-in mailbox. Nothing was changed.
class MailNotAllowed extends PortalException {
  const MailNotAllowed(this.permission)
    : super(
        permission == MailPermission.send
            ? 'Outlook doesn’t let Ridge send from this mailbox. Send it in Outlook instead.'
            : 'Outlook doesn’t let Ridge change this mailbox. You can do it in Outlook.',
        who: 'Outlook',
      );

  final MailPermission permission;

  @override
  Trouble get trouble => Trouble.notAllowed;
}

/// Outlook asked for fewer requests. Nothing was changed.
class MailBusy extends PortalException {
  MailBusy([Duration? wait])
    : super(
        wait == null
            ? 'Outlook is busy right now. Wait a moment, then try again.'
            : 'Outlook is busy right now. Try again in ${_time(wait)}.',
        who: 'Outlook',
      );

  @override
  Trouble get trouble => Trouble.busy;

  static String _time(Duration wait) {
    final seconds = (wait.inMilliseconds / 1000).ceil();
    if (seconds >= 90) return '${(seconds / 60).ceil()} minutes';
    return seconds <= 1 ? 'a second' : '$seconds seconds';
  }
}

/// The message or folder is no longer where Ridge last saw it.
class MailGone extends PortalException {
  const MailGone([
    super.message =
        'This is no longer in your mailbox. Go back and refresh the list.',
  ]) : super(who: 'Outlook');

  @override
  Trouble get trouble => Trouble.gone;
}

/// A message was handed to Outlook and no answer came back. It may have been
/// sent, so it must never be sent again without asking.
class MailOutcomeUnknown extends PortalException {
  const MailOutcomeUnknown([
    super.message =
        'This may have been sent. Check Sent Items before you send it again.',
  ]) : super(who: 'Outlook');
}

/// A change was asked for and no answer came back, so it may have been made.
class MailNoAnswer extends PortalException {
  const MailNoAnswer()
    : super(
        'Outlook didn’t answer. Refresh to see whether this was saved.',
        who: 'Outlook',
      );
}
