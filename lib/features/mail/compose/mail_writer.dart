import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show TextEditingController;
import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../../api/mail/outlook_client.dart';
import '../../../data/mail/mail_people.dart';
import '../../../data/mail/mail_writing.dart';
import '../../../data/portal/portal_exception.dart';
import '../mail_date.dart';

/// What the student wants to write.
class MailIntent {
  const MailIntent.write({this.to = const []})
    : kind = null,
      message = null,
      isDraft = false;

  const MailIntent.reply(MailMessage this.message)
    : kind = MailReplyKind.reply,
      to = const [],
      isDraft = false;

  const MailIntent.replyAll(MailMessage this.message)
    : kind = MailReplyKind.replyAll,
      to = const [],
      isDraft = false;

  const MailIntent.forward(MailMessage this.message)
    : kind = MailReplyKind.forward,
      to = const [],
      isDraft = false;

  /// Goes on with a message from Drafts.
  const MailIntent.draft(MailMessage this.message)
    : kind = null,
      to = const [],
      isDraft = true;

  final MailReplyKind? kind;

  /// The message being answered, forwarded or finished.
  final MailMessage? message;
  final List<MailPerson> to;
  final bool isDraft;
}

enum ComposeFileState { adding, added, failed }

/// A file on a message that is being written.
class ComposeFile {
  ComposeFile({
    required this.name,
    required this.size,
    this.contentType = 'application/octet-stream',
    this.bytes,
    this.id,
    this.original = false,
    this.state = ComposeFileState.added,
  });

  final String name;
  final int size;
  final String contentType;

  /// Kept only until the draft in Outlook has the file.
  Uint8List? bytes;

  /// Its id on the draft.
  String? id;

  /// Came with the message that is being forwarded.
  final bool original;
  ComposeFileState state;
  String problem = '';

  /// No answer came to an upload, so the draft may have it already.
  bool _unsure = false;
  bool _removed = false;
}

enum WriterStage {
  loading,

  /// The original or the draft could not be loaded.
  failed,
  writing,
  sending,
  sent,

  /// Outlook did not answer. It may have been sent.
  unsure,

  /// Has formatting only Outlook web can keep. See [MailWriter.webLink].
  elsewhere,

  /// The account changed. Everything typed has been cleared.
  ended,
}

enum DraftState { none, waiting, saving, saved, failed }

/// One message being written, from the first word to Outlook's answer.
///
/// Where the mailbox allows it, the message is a real draft in Outlook, saved
/// while the student types. Otherwise it only exists here, in memory.
class MailWriter extends ChangeNotifier {
  MailWriter({
    required this.client,
    required this.intent,
    this.me = '',
    List<MailMessage> loaded = const [],
  }) : _drafts = client.access.value.organise,
       _generation = client.portal.generation {
    client.portal.addListener(_sessionChanged);
    subject.addListener(_typed);
    text.addListener(_typed);
    people = MailPeople([...loaded, ?intent.message], me: me);
  }

  final OutlookClient client;
  final MailIntent intent;

  /// The student's own address, when it is known.
  String me;
  late final MailPeople people;

  final subject = TextEditingController();
  final text = TextEditingController();
  List<MailPerson> to = const [], cc = const [], bcc = const [];
  final files = <ComposeFile>[];

  WriterStage stage = WriterStage.loading;
  DraftState draftState = DraftState.none;

  /// One sentence about what went wrong, and whether only Outlook web helps.
  String? problem;
  bool notAllowed = false;

  /// After an uncertain send, the draft turned out to have left Drafts.
  bool likelySent = false;

  final int _generation;
  bool _drafts;
  MailMessage? _original;
  MailMessage? _draft;
  String _quoted = '';
  int _version = 0;
  int _saved = -1;
  int _created = -1;
  bool _filling = false;
  bool _disposed = false;

  /// When a send went without an answer.
  DateTime? asked;
  bool _touchedFiles = false;
  String _lastSubject = '', _lastText = '', _saveProblem = '';
  Timer? _timer;
  DateTime? _unsavedSince;
  Future<void>? _saving;
  Future<MailMessage>? _creating;
  Future<void> _fileWork = Future.value();

  static const _pause = Duration(seconds: 3);
  static const _longest = Duration(seconds: 20);

  bool get ended => stage == WriterStage.ended;

  /// Whether what is typed is kept in Outlook's Drafts.
  bool get keepsDrafts => _drafts;

  String? get draftId => _draft?.id;

  bool get isAnswer => intent.kind != null;

  MailMessage? get original => _original;

  /// The words that stay underneath, as plain text.
  String get quotedText => _plainQuote ??= switch (_original) {
    MailMessage(:final htmlBody?) => htmlToText(htmlBody),
    MailMessage(:final body) => body.trim(),
    null => _quoted.isEmpty ? '' : htmlToText(_quoted),
  };

  String? _plainQuote;

  /// Answering without a draft cannot carry files or pictures along: Graph
  /// documents neither for its direct reply.
  bool get canAttach => _drafts || !isAnswer;

  bool get losesPictures =>
      !_drafts &&
      isAnswer &&
      (_original?.htmlBody?.contains(RegExp('cid:', caseSensitive: false)) ??
          false);

  /// Where Outlook web can take over.
  String get webLink => _draft?.webLink ?? _original?.webLink ?? '';

  /// Whether anything would be lost by leaving.
  bool get touched => _version > 0 || _touchedFiles;

  /// Nothing of the student's own is in it.
  bool get blank =>
      text.text.trim().isEmpty &&
      !files.any((file) => !file.original) &&
      (isAnswer ||
          subject.text.trim().isEmpty &&
              to.isEmpty &&
              cc.isEmpty &&
              bcc.isEmpty);

  bool get hasPeople => to.isNotEmpty || cc.isNotEmpty || bcc.isNotEmpty;

  bool get noSubject => subject.text.trim().isEmpty;

  bool get noText => text.text.trim().isEmpty;

  bool get missesFile => files.isEmpty && mentionsAttachment(text.text);

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _sessionChanged() {
    if (_generation == client.portal.generation || ended) return;

    _timer?.cancel();
    stage = WriterStage.ended;
    _filling = true;
    subject.clear();
    text.clear();
    to = cc = bcc = const [];
    files.clear();
    _original = _draft = null;
    _quoted = '';
    _plainQuote = null;
    _copies = const [];
    problem = null;
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    client.portal.removeListener(_sessionChanged);
    subject.dispose();
    text.dispose();
    super.dispose();
  }

  // Opening

  /// Fills in what is known. Only asks Outlook for what is missing.
  Future<void> start() async {
    stage = WriterStage.loading;
    problem = null;
    _changed();
    try {
      final message = intent.message;
      if (message == null) {
        to = distinctPeople(intent.to);
        stage = WriterStage.writing;
      } else if (intent.isDraft) {
        await _openDraft(message);
      } else {
        await _openAnswer(message, intent.kind!);
      }
    } on PortalException catch (error) {
      if (ended) return;
      stage = WriterStage.failed;
      problem = error.message;
    }
    _changed();
  }

  Future<void> _openDraft(MailMessage row) async {
    final draft = await client.message(row.id);
    if (ended) return;

    _draft = draft;
    if (!_drafts) {
      stage = WriterStage.elsewhere;
      return;
    }
    final opened = openMailDraft(draft);
    if (opened == null) {
      stage = WriterStage.elsewhere;
      return;
    }
    final attached = draft.attachments
        ? await client.attachmentsFor(draft.id)
        : const <MailAttachment>[];
    if (ended) return;

    to = draft.to ?? const [];
    cc = draft.cc ?? const [];
    bcc = draft.bcc ?? const [];
    files.addAll([
      for (final file in attached)
        if (!file.isInline) _existing(file),
    ]);
    _quoted = opened.quoted;
    _fill(draft.subject, opened.text);
    _saved = _version;
    draftState = DraftState.saved;
    stage = WriterStage.writing;
  }

  Future<void> _openAnswer(MailMessage message, MailReplyKind kind) async {
    var original = message;
    if (original.cc == null ||
        original.body.isEmpty && original.htmlBody == null) {
      original = await client.message(message.id);
      if (ended) return;
    }
    if (me.isEmpty && kind == MailReplyKind.replyAll) {
      // Without it the student would answer themselves too.
      me = (await client.identity()).address;
      if (ended) return;
    }
    _original = original;
    if (kind != MailReplyKind.forward) {
      final people = replyRecipients(
        original,
        all: kind == MailReplyKind.replyAll,
        me: me,
      );
      to = people.to;
      cc = people.cc;
    }
    _fill(mailReplySubject(original.subject, kind), '');
    stage = WriterStage.writing;
    if (kind == MailReplyKind.forward && original.attachments) {
      unawaited(_showOriginalFiles(original));
    }
  }

  Future<void> _showOriginalFiles(MailMessage original) async {
    try {
      final attached = await client.attachmentsFor(original.id);
      if (ended || files.any((file) => file.original)) return;
      files.insertAll(0, [
        for (final file in attached)
          if (!file.isInline) _existing(file, original: true, id: null),
      ]);
      _changed();
    } on PortalException {
      // They come along all the same, and are listed once the draft exists.
    }
  }

  static ComposeFile _existing(
    MailAttachment file, {
    bool original = false,
    String? id = '',
  }) => ComposeFile(
    name: file.name,
    size: file.size,
    contentType: file.contentType,
    id: id == null ? null : file.id,
    original: original,
  );

  void _fill(String title, String words) {
    _filling = true;
    subject.text = _lastSubject = title;
    text.text = _lastText = words;
    _filling = false;
  }

  // Editing

  void _typed() {
    if (_filling) return;
    // Moving the cursor also calls this.
    if (subject.text == _lastSubject && text.text == _lastText) return;
    _lastSubject = subject.text;
    _lastText = text.text;
    _edited();
  }

  void setPeople({
    List<MailPerson>? to,
    List<MailPerson>? cc,
    List<MailPerson>? bcc,
  }) {
    this.to = to ?? this.to;
    this.cc = cc ?? this.cc;
    this.bcc = bcc ?? this.bcc;
    _edited();
  }

  void _edited() {
    _version++;
    problem = null;
    if (_drafts) {
      draftState = DraftState.waiting;
      final now = DateTime.now();
      final since = _unsavedSince ??= now;
      final left = _longest - now.difference(since);
      _timer?.cancel();
      _timer = Timer(
        left < Duration.zero
            ? Duration.zero
            : left < _pause
            ? left
            : _pause,
        () => unawaited(save()),
      );
    }
    _changed();
  }

  /// Why the last save did not work.
  String get saveProblem => _saveProblem;

  void clearProblem() {
    problem = null;
    notAllowed = false;
    _changed();
  }

  // Drafts

  /// Saves what has changed. Whether it worked is in [draftState].
  Future<void> save() {
    _timer?.cancel();
    if (!_drafts || ended || _version == _saved) return Future.value();
    return _saving ??= _saveAll().whenComplete(() => _saving = null);
  }

  /// Saves, unless nothing was written yet. For when the app is left.
  Future<void> keep() async {
    if (touched && stage == WriterStage.writing) await save();
  }

  /// A file that has not reached the draft yet.
  ComposeFile? get adding =>
      files.where((f) => f.state == ComposeFileState.adding).firstOrNull;

  bool get savedAll => _version == _saved || _version == 0 && _draft == null;

  Future<void> _saveAll() async {
    // Typing goes on while a save is on its way.
    while (_version != _saved && !ended) {
      final version = _version;
      _unsavedSince = null;
      draftState = DraftState.saving;
      _changed();
      try {
        final draft = await _ensureDraft();
        if (ended) return;
        if (isAnswer || _created != version) {
          await client.updateDraft(draft.id, _json());
        }
        if (ended) return;
        _saved = version;
        draftState = DraftState.saved;
      } on PortalException catch (error) {
        if (ended) return;
        if (!_drafts) {
          draftState = DraftState.none;
        } else {
          draftState = DraftState.failed;
          _saveProblem = error is MailGone
              ? 'This draft was sent or deleted somewhere else.'
              : error.message;
        }
        break;
      }
    }
    _changed();
  }

  Map<String, dynamic> _json() => {
    'subject': subject.text.trim(),
    'body': {
      'contentType': 'html',
      'content': mailBody(text.text, quoted: _quoted),
    },
    'toRecipients': [for (final person in to) person.toJson()],
    'ccRecipients': [for (final person in cc) person.toJson()],
    'bccRecipients': [for (final person in bcc) person.toJson()],
  };

  Future<MailMessage> _ensureDraft() async {
    if (_draft case final draft?) return draft;
    return _creating ??= _createDraft().whenComplete(() => _creating = null);
  }

  Future<MailMessage> _createDraft() async {
    final kind = intent.kind;
    try {
      _created = _version;
      final draft = kind == null
          ? await client.createDraft(_json())
          : await client.createReply(intent.message!.id, kind);
      if (ended) return draft;
      if (kind != null) {
        _quoted =
            draft.htmlBody ??
            mailQuote(_original!, sent: mailFullDate(_original!.received));
      }
      _draft = draft;
      if (kind == MailReplyKind.forward && _original!.attachments) {
        try {
          await _claimOriginals(draft);
        } on PortalException {
          // Asked for again when one has to go.
        }
      }
      return draft;
    } on MailNotAllowed {
      // Outlook has the last word. Go on in memory.
      _drafts = false;
      rethrow;
    }
  }

  /// Outlook copied the files of the original, and the copies have new ids.
  Future<void> _claimOriginals(MailMessage draft) async {
    final copies = [
      for (final file in await client.attachmentsFor(draft.id))
        if (!file.isInline) file,
    ];
    if (ended) return;
    final mine = files.where((file) => file.original && file.id == null);
    if (mine.isEmpty && !files.any((file) => file.original)) {
      files.insertAll(0, [
        for (final file in copies) _existing(file, original: true),
      ]);
    }
    _copies = copies;
    for (final file in mine) {
      _claim(file);
    }
    _changed();
  }

  List<MailAttachment> _copies = const [];

  void _claim(ComposeFile file) {
    final taken = {for (final other in files) ?other.id};
    file.id ??= _copies
        .where((copy) => copy.name == file.name && !taken.contains(copy.id))
        .firstOrNull
        ?.id;
  }

  /// Moves the draft to Deleted Items.
  Future<void> discard() async {
    _timer?.cancel();
    _saved = _version;
    await _saving;
    await _fileWork;
    if (_draft case final draft? when !ended) await client.delete(draft.id);
  }

  // Files

  int get _filesSize => files.fold(0, (sum, file) => sum + file.size);

  /// Why a file cannot be added here, or null when it can.
  String? refusal(String name, int size) {
    if (size == 0) return '$name is empty.';
    if (size >= MailLimits.file) {
      return '$name is too big. Ridge can add files up to 3 MB. Use Outlook for '
          'bigger ones.';
    }
    final limit = _drafts ? MailLimits.draftFiles : MailLimits.directFiles;
    if (_filesSize + size > limit) {
      return '$name doesn’t fit. All files together can be up to '
          '${_drafts ? 25 : 2.7} MB.';
    }
    return null;
  }

  void addFile(String name, Uint8List bytes) {
    final file = ComposeFile(
      name: name,
      size: bytes.length,
      contentType: mailContentType(name),
      bytes: bytes,
      state: _drafts ? ComposeFileState.adding : ComposeFileState.added,
    );
    files.add(file);
    _touchedFiles = true;
    problem = null;
    if (_drafts) _queue(() => _upload(file));
    _changed();
  }

  void retryFile(ComposeFile file) {
    if (file.state != ComposeFileState.failed) return;
    file
      ..state = ComposeFileState.adding
      ..problem = '';
    _queue(() => _upload(file));
    _changed();
  }

  void removeFile(ComposeFile file) {
    files.remove(file);
    file._removed = true;
    _touchedFiles = true;
    problem = null;
    if (_drafts && (file.id != null || file.original || file._unsure)) {
      _queue(() => _detach(file));
    }
    _changed();
  }

  /// Finishes the uploads that were started and saves the text.
  Future<bool> settle() async {
    await _fileWork;
    await save();
    return !ended && savedAll;
  }

  /// Stops the uploads that have not finished.
  void dropAdding() {
    for (final file in [...files]) {
      if (file.state == ComposeFileState.adding) removeFile(file);
    }
  }

  void _queue(Future<void> Function() work) =>
      _fileWork = _fileWork.then((_) => ended ? null : work());

  Future<void> _upload(ComposeFile file) async {
    if (file._removed) return;
    try {
      final draft = await _ensureDraft();
      if (ended || file._removed) return;
      if (file._unsure) {
        _copies = await client.attachmentsFor(draft.id);
        _claim(file);
      }
      if (file.id == null) {
        final added = await client.attach(
          draft.id,
          file.name,
          file.contentType,
          file.bytes!,
        );
        file.id = added.id;
      }
      if (ended) return;
      file
        ..bytes = null
        ..state = ComposeFileState.added;
      if (file._removed) await _detach(file);
    } on PortalException catch (error) {
      if (ended) return;
      if (!_drafts) {
        file.state = ComposeFileState.added;
      } else {
        file
          .._unsure = error is MailNoAnswer
          ..state = ComposeFileState.failed
          ..problem = error.message;
      }
    }
    _changed();
  }

  Future<void> _detach(ComposeFile file) async {
    try {
      final draft = await _ensureDraft();
      if (file.id == null) {
        _copies = await client.attachmentsFor(draft.id);
        _claim(file);
      }
      if (file.id case final id? when !ended) await client.detach(draft.id, id);
    } on MailGone {
      // Not there any more, which is what was asked for.
    } on PortalException {
      if (ended) return;
      // It would still be sent, so it has to be seen.
      file
        .._removed = false
        ..state = ComposeFileState.failed
        ..problem = 'Still attached. Remove it again.';
      files.add(file);
      _changed();
    }
  }

  // Sending

  /// Hands the message to Outlook once. Only ever called from a tap.
  Future<void> send() async {
    if (stage != WriterStage.writing) return;

    _timer?.cancel();
    stage = WriterStage.sending;
    problem = null;
    notAllowed = false;
    _changed();
    final started = DateTime.now().toUtc();
    try {
      problem = await _send();
      if (ended) return;
      stage = problem == null ? WriterStage.sent : WriterStage.writing;
      if (likelySent) stage = WriterStage.unsure;
    } on MailOutcomeUnknown {
      if (ended) return;
      asked ??= started;
      stage = WriterStage.unsure;
    } on PortalException catch (error) {
      if (ended) return;
      stage = WriterStage.writing;
      notAllowed = error is MailNotAllowed;
      problem = error.message;
    }
    _changed();
  }

  /// Returns why it was not even tried, or null when Outlook accepted it.
  Future<String?> _send() async {
    if (_drafts) {
      await _fileWork;
      final failed = files.where((f) => f.state == ComposeFileState.failed);
      if (failed.isNotEmpty) {
        return '${failed.first.name} isn’t ready. Try it again or remove it.';
      }
      if (asked != null && await _left()) {
        likelySent = true;
        return 'This message is no longer in Drafts, so it has most likely '
            'been sent.';
      }
      if (_version != _saved) await save();
      if (ended) return null;
      if (_drafts && _version != _saved) return _saveProblem;
    }
    if (_drafts) {
      await client.sendDraft((await _ensureDraft()).id);
      return null;
    }
    final kind = intent.kind;
    if (kind != null &&
        (files.isNotEmpty ||
            kind == MailReplyKind.forward && _original!.attachments)) {
      notAllowed = true;
      return 'Ridge can’t send files along with this from your mailbox. Use '
          'Outlook instead.';
    }
    if (kind == null) {
      await client.sendMail({
        ..._json(),
        if (files.isNotEmpty)
          'attachments': [
            for (final file in files)
              OutlookClient.fileJson(file.name, file.contentType, file.bytes!),
          ],
      });
    } else {
      final original = _original!;
      if (_quoted.isEmpty) {
        _quoted = mailQuote(original, sent: mailFullDate(original.received));
      }
      await client.sendReply(original.id, kind, _json());
    }
    return null;
  }

  /// Whether Outlook has taken the message out of Drafts after all.
  Future<bool> _left() async {
    try {
      return !(await client.message(_draft!.id)).isDraft;
    } on MailGone {
      return true;
    }
  }

  /// Sends it a second time. The student has been told that it may arrive
  /// twice.
  Future<void> sendAgain() async {
    if (stage != WriterStage.unsure) return;
    stage = WriterStage.writing;
    await send();
  }
}
