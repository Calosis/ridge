import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/mail/outlook_client.dart';
import '../../../data/mail/mail_writing.dart';
import '../../../data/portal/portal_exception.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/campus_landscape.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_navigation.dart';
import 'compose_parts.dart';
import 'mail_writer.dart';
import 'recipient_field.dart';
import 'sent_items_sheet.dart';

export 'mail_access_sheet.dart';
export 'mail_writer.dart' show MailIntent;

/// What became of a message.
enum MailComposed {
  sent,

  /// Outlook did not answer. It may have been sent.
  unsure,

  /// It is in Drafts.
  saved,
  discarded,
}

/// How the page was left, for whoever opened it.
class _Left {
  const _Left(this.composed, {this.draftId, this.web});

  final MailComposed? composed;
  final String? draftId;
  final String? web;
}

/// While this is off, writing always happens in Outlook web.
@visibleForTesting
bool mailComposeReady = true;

/// Writes, answers, forwards or finishes a message.
///
/// Where the mailbox does not allow sending, [onWeb] gets the place in Outlook
/// web that is closest to it. Null when nothing happened or Outlook web took
/// over; any other answer means that the folders have changed.
Future<MailComposed?> openMailCompose(
  BuildContext context, {
  required OutlookClient client,
  required MailIntent intent,
  required void Function(String? url) onWeb,
  List<MailMessage> loaded = const [],
  String me = '',
}) async {
  final access = client.access.value;
  final message = intent.message;
  final possible =
      mailComposeReady &&
      access.send &&
      (access.organise ||
          !intent.isDraft &&
              !(intent.kind == MailReplyKind.forward && message!.attachments));
  if (!possible) {
    onWeb(
      message == null
          ? '${outlookComposeLink(to: intent.to).uri}'
          : message.webLink.isEmpty
          ? null
          : message.webLink,
    );
    return null;
  }

  final left = await ridgePush<_Left>(
    context,
    _ComposePage(client: client, intent: intent, loaded: loaded, me: me),
    modal: true,
  );
  if (left == null) return null;
  if (left.web case final web?) onWeb(web.isEmpty ? null : web);
  if (!context.mounted) return left.composed;
  switch (left.composed) {
    case MailComposed.sent:
      showRidgeToast(context, 'Sent', icon: PhosphorIconsFill.paperPlaneTilt);
    case MailComposed.discarded:
      showRidgeToast(context, 'Draft moved to Deleted Items');
    case MailComposed.saved when left.web == null:
      showRidgeToast(
        context,
        'Saved in Drafts',
        icon: PhosphorIconsFill.fileText,
        action: 'Discard',
        onAction: () => unawaited(_discard(context, client, left.draftId!)),
      );
    default:
  }
  return left.composed;
}

Future<void> _discard(
  BuildContext context,
  OutlookClient client,
  String draftId,
) async {
  var said = 'Draft moved to Deleted Items';
  try {
    await client.delete(draftId);
  } on PortalException {
    said = 'That didn’t work. The message is still in Drafts.';
  }
  if (context.mounted) showRidgeToast(context, said);
}

class _ComposePage extends StatefulWidget {
  const _ComposePage({
    required this.client,
    required this.intent,
    required this.loaded,
    required this.me,
  });

  final OutlookClient client;
  final MailIntent intent;
  final List<MailMessage> loaded;
  final String me;

  @override
  State<_ComposePage> createState() => _ComposePageState();
}

class _ComposePageState extends State<_ComposePage>
    with WidgetsBindingObserver {
  late final writer = MailWriter(
    client: widget.client,
    intent: widget.intent,
    me: widget.me,
    loaded: widget.loaded,
  );
  final fields = [for (var i = 0; i < 3; i++) GlobalKey<RecipientFieldState>()];
  final scroll = ScrollController();
  final subjectFocus = FocusNode();
  final textFocus = FocusNode();
  final filesKey = GlobalKey();

  bool showsCc = false;
  bool showsBcc = false;
  bool picking = false;
  bool leaving = false;

  /// Something about the fields themselves, before anything is sent.
  String? hint;

  /// Whether Outlook web can do what the hint is about.
  bool hintOnWeb = false;

  bool get writing => writer.stage == WriterStage.writing;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    writer.addListener(_changed);
    unawaited(writer.start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    writer.dispose();
    scroll.dispose();
    subjectFocus.dispose();
    textFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The phone may not come back to this.
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      unawaited(writer.keep());
    }
  }

  void _changed() {
    if (!mounted) return;
    switch (writer.stage) {
      case WriterStage.ended:
        _pop(null);
      case WriterStage.elsewhere:
        _pop(_Left(null, web: writer.webLink));
      case WriterStage.sent:
        _pop(const _Left(MailComposed.sent));
      default:
        setState(() {
          if (writer.cc.isNotEmpty) showsCc = true;
          if (writer.bcc.isNotEmpty) showsBcc = true;
        });
    }
  }

  /// Takes away this page, also when something is open on top of it.
  void _pop(_Left? left) {
    if (leaving) return;
    leaving = true;
    // The first change can come before the page has been built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      final navigator = Navigator.of(context);
      if (route == null || !route.isActive) return;
      if (left == null && !route.isCurrent) {
        navigator.removeRoute(route);
      } else {
        navigator
          ..popUntil((other) => other == route)
          ..pop(left);
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> close() async {
    FocusScope.of(context).unfocus();
    switch (writer.stage) {
      case WriterStage.sending:
        showRidgeToast(context, 'Still sending. This can take a minute.');
        return;
      case WriterStage.unsure:
        _pop(const _Left(MailComposed.unsure));
        return;
      case WriterStage.writing:
        break;
      default:
        _pop(null);
        return;
    }
    // What is still being typed in a recipient field belongs to the draft.
    for (final field in fields) {
      field.currentState?.commit();
    }
    if (!writer.touched) return _pop(null);
    if (writer.blank && !widget.intent.isDraft) {
      return writer.draftId == null ? _pop(null) : await discard(ask: false);
    }
    if (!writer.keepsDrafts) {
      final leave = await showRidgeConfirm(
        context,
        title: 'Leave without sending?',
        message:
            'Ridge can’t save drafts in this mailbox, so what you wrote will '
            'be lost.',
        confirm: 'Leave',
        cancel: 'Keep writing',
        danger: true,
      );
      if (leave) _pop(null);
      return;
    }
    if (writer.adding case final file?) {
      final leave = await showRidgeConfirm(
        context,
        title: 'Leave before it is added?',
        message: '${file.name} is still on its way to your draft.',
        confirm: 'Leave without it',
        cancel: 'Wait',
      );
      if (!leave || !mounted) return;
      writer.dropAdding();
    }
    await writer.save();
    if (!mounted || writer.ended) return;
    if (writer.savedAll) {
      return _pop(_Left(MailComposed.saved, draftId: writer.draftId));
    }
    if (!writer.keepsDrafts) return close();
    final leave = await showRidgeConfirm(
      context,
      title: 'Leave without saving?',
      message:
          '${writer.saveProblem} Your last changes aren’t in Drafts, so you’ll '
          'lose them.',
      confirm: 'Leave',
      cancel: 'Keep writing',
      danger: true,
    );
    if (!leave) return;
    _pop(
      _Left(
        writer.draftId == null ? null : MailComposed.saved,
        draftId: writer.draftId,
      ),
    );
  }

  Future<void> discard({bool ask = true}) async {
    if (ask) {
      final sure = await showRidgeConfirm(
        context,
        title: 'Discard this message?',
        message: writer.keepsDrafts
            ? 'It moves to Deleted Items.'
            : 'What you wrote will be lost.',
        confirm: 'Discard',
        cancel: 'Keep writing',
        danger: true,
      );
      if (!sure || !mounted) return;
    }
    final had = writer.draftId != null || writer.draftState != DraftState.none;
    try {
      await writer.discard();
      _pop(had && ask ? const _Left(MailComposed.discarded) : null);
    } on PortalException catch (error) {
      if (!mounted) return;
      if (ask) {
        showRidgeToast(context, error.message);
      } else {
        _pop(_Left(MailComposed.saved, draftId: writer.draftId));
      }
    }
  }

  Future<void> addFiles() async {
    if (picking) return;
    if (!writer.canAttach) {
      setState(() {
        hintOnWeb = true;
        hint = 'You can’t add files to a reply here. Reply in Outlook instead.';
      });
      return;
    }
    setState(() {
      picking = true;
      hint = null;
    });
    final refused = <String>[];
    var tooLarge = false;
    try {
      final picked = await FilePicker.pickFiles();
      if (!mounted || !writing) return;
      for (final file in picked) {
        // Asked before reading, so that a film does not fill the memory.
        final size = await file.length();
        final problem = size == null
            ? 'Couldn’t open ${file.name}.'
            : writer.refusal(file.name, size);
        if (problem != null) {
          refused.add(problem);
          tooLarge = tooLarge || (size ?? 0) > 0;
          continue;
        }
        final bytes = await file.readAsBytes();
        if (!mounted || !writing) return;
        writer.addFile(file.name, bytes);
      }
      if (picked.isNotEmpty) {
        // The picker leaves copies in the cache.
        unawaited(FilePicker.clearTemporaryFiles().catchError((_) {}));
      }
    } on Exception {
      refused.add('Couldn’t open that file.');
    } finally {
      if (mounted) {
        setState(() {
          picking = false;
          if (refused.isNotEmpty) {
            hint = refused.join(' ');
            hintOnWeb = tooLarge;
          }
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final files = filesKey.currentContext;
          if (files == null || !files.mounted) return;
          Scrollable.ensureVisible(
            files,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            duration: files.reduceMotion ? Duration.zero : RidgeMotion.standard,
          );
        });
      }
    }
  }

  Future<void> send() async {
    if (!writing) return;
    for (final field in fields) {
      final state = field.currentState;
      if (state != null && !state.commit()) {
        state.focus.requestFocus();
        return;
      }
    }
    if (!writer.hasPeople) {
      setState(() {
        hint = 'Add at least one person to send this to.';
        hintOnWeb = false;
      });
      fields.first.currentState?.focus.requestFocus();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => hint = null);
    if (_doubt() case final doubt?) {
      final sure = await showRidgeConfirm(
        context,
        title: doubt.title,
        message: doubt.message,
        confirm: 'Send anyway',
        cancel: 'Keep writing',
      );
      if (!sure || !mounted) return;
    }
    await writer.send();
  }

  ({String title, String message})? _doubt() {
    final doubts = [
      if (writer.noSubject)
        (
          title: 'Send without a subject?',
          message: 'People may miss a message without one.',
        ),
      if (writer.missesFile)
        (
          title: 'Send without a file?',
          message: 'You mention an attachment, but none is added.',
        )
      else if (writer.noText &&
          writer.files.isEmpty &&
          widget.intent.kind != MailReplyKind.forward)
        (
          title: 'Send without any text?',
          message: 'You haven’t written anything yet.',
        ),
    ];
    return doubts.length < 2
        ? doubts.firstOrNull
        : (
            title: 'Send it like this?',
            message: 'There is no subject. ${doubts.last.message}',
          );
  }

  Future<void> sendAgain() async {
    final sure = await showRidgeConfirm(
      context,
      title: 'Send it again?',
      message:
          'If the first one did leave, it arrives twice. Look in Sent Items '
          'first.',
      confirm: 'Send again',
    );
    if (sure && mounted) await writer.sendAgain();
  }

  /// Outlook refused to send for Ridge, so the message moves to where it can
  /// be sent, with as much of it as possible.
  Future<void> finishOnWeb() async {
    if (writer.draftId != null) {
      // Not before everything is there. The page says when it is not.
      if (!await writer.settle() || !mounted) return;
      return _pop(
        _Left(MailComposed.saved, draftId: writer.draftId, web: writer.webLink),
      );
    }
    final words = writer.text.text.trim();
    final link = outlookComposeLink(
      to: writer.to,
      cc: writer.cc,
      bcc: writer.bcc,
      subject: writer.subject.text.trim(),
      body: words,
    );
    final copy = words.isNotEmpty && (writer.isAnswer || !link.complete);
    if (copy) await Clipboard.setData(ClipboardData(text: words));
    if (!mounted) return;
    if (copy || writer.files.isNotEmpty) {
      showRidgeToast(
        context,
        [
          if (copy) 'Your text is copied, ready to paste.',
          if (writer.files.isNotEmpty) 'Add your files again there.',
        ].join(' '),
      );
    }
    _pop(_Left(null, web: writer.isAnswer ? writer.webLink : '${link.uri}'));
  }

  List<MailPerson> suggest(String typed) {
    final found = writer.people.matching(
      typed,
      without: [...writer.to, ...writer.cc, ...writer.bcc],
      most: context.window.short ? 3 : 4,
    );
    // Students know each other's numbers better than their addresses, and one
    // follows from the other:
    // https://icts.uct.ac.za/services-email-uct/uct-email-naming-standard
    final number = typed.trim();
    if (RegExp(r'^[a-zA-Z]{6}\d{3}$').hasMatch(number)) {
      final address = '${number.toLowerCase()}@myuct.ac.za';
      if (found.every((person) => person.key != address)) {
        return [...found, MailPerson(address: address)];
      }
    }
    return found;
  }

  String get title => switch (widget.intent.kind) {
    MailReplyKind.reply => 'Reply',
    MailReplyKind.replyAll => 'Reply to all',
    MailReplyKind.forward => 'Forward',
    null => widget.intent.isDraft ? 'Draft' : 'New message',
  };

  String? get state => switch (writer.stage) {
    WriterStage.sending => 'Sending',
    WriterStage.unsure => null,
    WriterStage.writing when !writer.keepsDrafts =>
      'Ridge can’t save drafts in this mailbox',
    WriterStage.writing => switch (writer.draftState) {
      DraftState.none => 'Saved in Drafts as you write',
      DraftState.waiting || DraftState.saving => 'Saving in Drafts',
      DraftState.saved => 'Saved in Drafts',
      DraftState.failed => 'Not saved',
    },
    _ => null,
  };

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: leaving,
    onPopInvokedWithResult: (popped, _) {
      if (!popped && !leaving) unawaited(close());
    },
    child: RidgePage(
      title: title,
      scrollKey: 'mail-compose',
      subtitle: state,
      close: true,
      onBack: close,
      controller: scroll,
      animateContent: false,
      actions: [
        if (writing || writer.stage == WriterStage.sending) ...[
          if (writer.touched && !context.window.compact)
            RidgeRoundButton(
              icon: PhosphorIconsRegular.trash,
              label: 'Discard',
              onTap: writing ? discard : null,
            ),
          RidgeRoundButton(
            icon: PhosphorIconsRegular.paperclip,
            label: 'Add a file',
            onTap: writing && !picking ? addFiles : null,
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: RidgeButton(
              label: 'Send',
              // The word is enough where the title needs the room.
              icon:
                  MediaQuery.sizeOf(context).width < 360 ||
                      MediaQuery.textScalerOf(context).scale(10) > 13
                  ? null
                  : PhosphorIconsFill.paperPlaneRight,
              small: true,
              loading: !writing,
              onPressed: send,
            ),
          ),
        ],
      ],
      bottomBar: _bar(context),
      children: switch (writer.stage) {
        WriterStage.loading || WriterStage.elsewhere => [
          Semantics(
            label: 'Loading',
            child: SizedBox(
              height: 200,
              child: Center(
                child: RidgeLoader(
                  width: 76,
                  height: 26,
                  color: context.rc.ink2,
                ),
              ),
            ),
          ),
        ],
        WriterStage.failed => [
          RidgeEmpty(
            title: widget.intent.isDraft
                ? 'This draft didn’t open'
                : 'The original didn’t load',
            message: writer.problem ?? '',
            action: RidgeButton(
              label: 'Try again',
              onPressed: () => unawaited(writer.start()),
            ),
          ),
        ],
        // One piece, so that no field is thrown away while it is out of sight.
        _ => [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _letter(context),
          ),
        ],
      },
    ),
  );

  List<Widget> _letter(BuildContext context) {
    final answer = writer.isAnswer;
    final forward = widget.intent.kind == MailReplyKind.forward;
    final empty = !writer.hasPeople && writer.noSubject && writer.noText;
    final line = Divider(
      indent: RidgeSpace.l,
      color: context.rc.line.withValues(alpha: .7),
    );
    RecipientField field(
      int index,
      String label,
      List<MailPerson> people,
      ValueChanged<List<MailPerson>> onChanged, {
      Widget? trailing,
      bool autofocus = false,
    }) => RecipientField(
      key: fields[index],
      label: label,
      people: people,
      enabled: writing,
      autofocus: autofocus,
      suggest: suggest,
      onChanged: (people) {
        hint = null;
        onChanged(people);
      },
      onDone: () =>
          (writer.noSubject ? subjectFocus : textFocus).requestFocus(),
      trailing: trailing,
    );

    Widget? more(String label, VoidCallback show) => !writing
        ? null
        : RidgePress(
            label: 'Add $label',
            onTap: () => setState(show),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48),
              child: Align(
                alignment: Alignment.centerRight,
                widthFactor: 1,
                child: Text(
                  label,
                  style: context.type.label.copyWith(color: context.rc.link),
                ),
              ),
            ),
          );

    final lines = [
      field(
        0,
        'To',
        writer.to,
        (people) => writer.setPeople(to: people),
        autofocus: forward || !answer && empty,
        trailing: showsCc || showsBcc
            ? null
            : more('Cc, Bcc', () => showsCc = showsBcc = true),
      ),
      if (showsCc || showsBcc)
        field(
          1,
          'Cc',
          writer.cc,
          (people) => writer.setPeople(cc: people),
          trailing: showsBcc ? null : more('Bcc', () => showsBcc = true),
        ),
      if (showsBcc)
        field(2, 'Bcc', writer.bcc, (people) => writer.setPeople(bcc: people)),
      LetterField(
        key: const ValueKey('subject'),
        controller: writer.subject,
        focusNode: subjectFocus,
        label: 'Subject',
        hint: 'Subject',
        enabled: writing,
        style: context.type.lead,
        action: TextInputAction.next,
        onSubmitted: (_) => textFocus.requestFocus(),
      ),
      LetterField(
        key: const ValueKey('text'),
        controller: writer.text,
        focusNode: textFocus,
        label: 'Message',
        hint: forward ? 'Add a message' : 'Write your message',
        enabled: writing,
        autofocus: answer && !forward,
        minLines: context.window.short ? 3 : 7,
        style: context.type.body,
      ),
    ];
    return [
      RidgeCard(
        padding: const EdgeInsets.symmetric(vertical: RidgeSpace.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, field) in lines.indexed) ...[
              if (i > 0) line,
              Padding(
                key: ObjectKey(field.key!),
                padding: const EdgeInsets.symmetric(horizontal: RidgeSpace.l),
                child: field,
              ),
            ],
          ],
        ),
      ),
      if (writer.files.isNotEmpty)
        Padding(
          key: filesKey,
          padding: const EdgeInsets.only(top: RidgeSpace.m),
          child: ComposeFiles(
            files: writer.files,
            enabled: writing,
            onRemove: writer.removeFile,
            onRetry: writer.retryFile,
          ),
        ),
      if (answer || writer.quotedText.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: RidgeSpace.m),
          child: QuotedOriginal(
            title: writer.original == null
                ? 'Earlier messages'
                : '${writer.original!.sender} wrote',
            text: writer.quotedText,
            note: writer.losesPictures
                ? 'Pictures from the original may be missing.'
                : null,
          ),
        ),
      if (writing && writer.touched && context.window.compact)
        Padding(
          padding: const EdgeInsets.only(top: RidgeSpace.l),
          child: RidgeButton(
            label: 'Discard',
            icon: PhosphorIconsRegular.trash,
            variant: RidgeButtonStyle.quiet,
            onPressed: discard,
          ),
        ),
    ];
  }

  /// What needs an answer from the student, above the keyboard and wherever
  /// the page is scrolled to.
  Widget? _bar(BuildContext context) {
    final Widget content;
    if (writer.stage == WriterStage.unsure) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: RidgeSpace.s,
        children: [
          RidgeNote(
            writer.likelySent
                ? 'It is no longer in Drafts. Look in Sent Items to be sure.'
                : 'Outlook didn’t answer in time. Look in Sent Items before '
                      'you send it again.',
            title: writer.likelySent
                ? 'It has most likely been sent'
                : 'This may have been sent',
            tone: RidgeTone.caution,
          ),
          RidgeButton(
            label: 'Look in Sent Items',
            onPressed: () => showSentItems(
              context,
              widget.client,
              subject: writer.subject.text,
              since: writer.asked,
            ),
          ),
          if (!writer.likelySent)
            RidgeButton(
              label: 'Send again',
              variant: RidgeButtonStyle.outline,
              onPressed: sendAgain,
            ),
        ],
      );
    } else if (!writing) {
      return null;
    } else if (writer.problem case final problem?) {
      content = RidgeNote(
        problem,
        tone: RidgeTone.error,
        action: writer.notAllowed ? 'Open in Outlook' : null,
        onAction: finishOnWeb,
        onDismiss: writer.clearProblem,
      );
    } else if (hint case final hint?) {
      content = RidgeNote(
        hint,
        tone: RidgeTone.caution,
        action: hintOnWeb ? 'Open in Outlook' : null,
        onAction: finishOnWeb,
        onDismiss: () => setState(() => this.hint = null),
      );
    } else if (writer.draftState == DraftState.failed) {
      content = RidgeNote(
        writer.saveProblem,
        title: 'Your last changes aren’t saved',
        tone: RidgeTone.caution,
        action: 'Try again',
        onAction: () => unawaited(writer.save()),
      );
    } else {
      return null;
    }
    final media = MediaQuery.of(context);
    return RidgeActionBar(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: (media.size.height - media.viewInsets.bottom) * .55,
        ),
        child: SingleChildScrollView(
          child: Semantics(liveRegion: true, container: true, child: content),
        ),
      ),
    );
  }
}
