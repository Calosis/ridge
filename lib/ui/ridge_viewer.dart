import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../api/documents/public_documents.dart';
import '../api/transport/public_http_client.dart' show TooBigException;
import '../core/paper_reader.dart';
import '../core/screen_privacy.dart';
import '../data/documents/ridge_document.dart';
import '../data/mail/mail_download.dart' show saveMailAttachment;
import '../data/trouble.dart';
import '../theme/ridge_theme.dart';
import 'campus_landscape.dart';
import 'common.dart';
import 'ridge_components.dart';
import 'ridge_navigation.dart';
import 'viewer/paper_view.dart';

/// Shows a picture or a PDF inside Ridge, to read, enlarge and save.
///
/// ```dart
/// RidgeViewer.open(
///   context,
///   title: file.name,
///   who: 'Amathuba',
///   load: () async {
///     final it = await client.downloadLearningFile(path);
///     return RidgeDocument(
///       bytes: it.bytes,
///       name: file.name,
///       contentType: it.contentType,
///     );
///   },
/// );
/// ```
///
/// Ask [RidgeDocument.canShow] first, and save what it cannot show. The page
/// opens at once and [load] runs on it, so there is nothing to wait for before.
/// Whoever owns the session does the fetching: the viewer never sees an address
/// or a cookie. For a file that UCT publishes for everybody use `openLink`.
class RidgeViewer extends StatefulWidget {
  const RidgeViewer({
    super.key,
    required this.title,
    required this.load,
    this.who = 'UCT',
    this.host,
    this.progress,
    this.onSignIn,
    this.onPage,
    this.onSaved,
    this.onDispose,
  });

  final String title;

  /// Fetches the file. Called again after "Try again". What it throws is shown
  /// in the words of `troubleWords`.
  final Future<RidgeDocument> Function() load;

  /// Who is asked, as in the middle of a sentence: "Amathuba", "Outlook".
  final String who;

  /// Where a public document comes from, such as "uct.ac.za".
  final String? host;

  /// How much is here, for a [load] that knows.
  final ValueNotifier<DownloadProgress>? progress;

  /// Signs in to [who] again, and answers whether that worked. Offered when
  /// [load] says that the sign-in ended. Without it the student is sent back to
  /// the page before, which has a way to sign in.
  final Future<bool> Function()? onSignIn;

  /// Opens the address as a web page: when it turns out to be one, and when the
  /// file does not come.
  final VoidCallback? onPage;

  /// The student has saved the file somewhere.
  final VoidCallback? onSaved;

  /// Stops a [load] that nobody waits for any more.
  final VoidCallback? onDispose;

  static Future<void> open(
    BuildContext context, {
    required String title,
    required Future<RidgeDocument> Function() load,
    String who = 'UCT',
    Future<bool> Function()? onSignIn,
  }) => ridgePush<void>(
    context,
    RidgeViewer(title: title, load: load, who: who, onSignIn: onSignIn),
  );

  /// Opens a file from a public page of UCT, see [PublicDocuments.has]. What
  /// turns out to be a web page opens as one.
  static Future<void> openPublic(
    BuildContext context,
    Uri address, {
    String? title,
  }) {
    final documents = PublicDocuments();
    final progress = ValueNotifier<DownloadProgress>(_nothing);
    var closed = false;
    return ridgePush<void>(
      context,
      RidgeViewer(
        title: title ?? documentTitle(address) ?? 'Document',
        host: address.host,
        progress: progress,
        load: () => documents.read(
          address,
          onProgress: (now) {
            if (!closed) progress.value = now;
          },
        ),
        onPage: () => openLink(context, '$address', asPage: true),
        onDispose: () {
          closed = true;
          documents.close();
          progress.dispose();
        },
      ),
    );
  }

  static const DownloadProgress _nothing = (here: 0, all: null);

  @override
  State<RidgeViewer> createState() => _RidgeViewerState();
}

class _RidgeViewerState extends State<RidgeViewer> {
  RidgeDocument? file;
  Paper? paper;

  /// Why there is nothing to see: from the way here, or from the file itself.
  Object? trouble;
  int _turn = 0;
  bool saving = false;
  bool opening = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _turn++;
    paper?.close();
    widget.onDispose?.call();
    super.dispose();
  }

  Future<void> _load() async {
    final turn = ++_turn;
    widget.progress?.value = RidgeViewer._nothing;
    setState(() => trouble = null);
    try {
      final file = await widget.load();
      if (turn != _turn) return;
      this.file = file;
      await _show(turn, file);
    } on NotADocument {
      if (turn == _turn) _leaveForPage();
    } catch (error) {
      if (turn == _turn) setState(() => trouble = error);
    }
  }

  Future<void> _show(int turn, RidgeDocument file, [String? password]) async {
    final next = switch (file.kind) {
      DocumentKind.picture => await PicturePaper.open(file.bytes),
      DocumentKind.pdf => await PaperReader.instance.open(
        file.bytes,
        password: password,
      ),
      _ => null,
    };
    if (turn != _turn) return next?.close();
    setState(() {
      paper = next;
      trouble = null;
    });
  }

  Future<void> _unlock(String password) async {
    final turn = _turn, file = this.file;
    if (opening || file == null) return;
    setState(() => opening = true);
    try {
      await _show(turn, file, password);
    } catch (error) {
      if (turn == _turn) setState(() => trouble = error);
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  void _leaveForPage() {
    final page = widget.onPage;
    if (page == null || !(ModalRoute.of(context)?.isCurrent ?? false)) {
      setState(() => trouble = Trouble.changed);
      return;
    }
    Navigator.pop(context);
    page();
  }

  Future<void> _save() async {
    final file = this.file;
    if (file == null || saving) return;
    setState(() => saving = true);
    var words = 'Saved';
    try {
      // Null when the student closed the phone's own dialog again.
      if (!await saveMailAttachment(file.name, file.contentType, file.bytes)) {
        words = '';
      } else {
        widget.onSaved?.call();
      }
    } catch (_) {
      words =
          'Not saved. Check that your phone has space left, then try again.';
    }
    if (!mounted) return;
    setState(() => saving = false);
    if (words.isEmpty) return;
    showRidgeToast(
      context,
      words,
      icon: words == 'Saved'
          ? PhosphorIconsFill.checkCircle
          : PhosphorIconsRegular.warningCircle,
    );
  }

  Future<void> _signIn() async {
    if (await widget.onSignIn!() && mounted) unawaited(_load());
  }

  bool get _loading => file == null && trouble == null;

  /// From 0 to 1, or 0 when nobody knows how much is coming.
  double get _part => switch (widget.progress?.value) {
    (:final here, all: final all?) when all > 0 =>
      (here / all).clamp(0, 1).toDouble(),
    _ => 0,
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.progress ?? kAlwaysDismissedAnimation,
    builder: (context, _) => RidgeWebPage(
      title: widget.title,
      titleLines: 2,
      toEdge: true,
      host: widget.host,
      progress: _loading ? _part : null,
      close: true,
      actions: [
        if (file != null)
          RidgeRoundButton(
            icon: PhosphorIconsRegular.downloadSimple,
            label: 'Save',
            onTap: saving ? null : _save,
          ),
      ],
      child: ClipRect(
        child: AnimatedSwitcher(
          duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
          child: _body(context),
        ),
      ),
    ),
  );

  Widget _body(BuildContext context) {
    if (paper case final paper?) {
      return PaperView(
        paper,
        key: ValueKey(paper),
        title: widget.title,
        whole: file?.kind == DocumentKind.picture,
        onLost: () => setState(() {
          this.paper = null;
          paper.close();
          trouble = const PaperException(PaperTrouble.broken);
        }),
      );
    }
    final kind = file?.kind;
    final message = switch (trouble) {
      null when _loading => _Coming(
        key: const ValueKey('loading'),
        progress: widget.progress?.value ?? RidgeViewer._nothing,
      ),
      null when kind == DocumentKind.other || kind == DocumentKind.page =>
        _saveInstead(
          'Ridge can’t show this kind of file',
          'Save it, then open it in another app.',
        ),
      null => const SizedBox.expand(),
      PaperException(
        trouble: PaperTrouble.locked || PaperTrouble.wrongPassword,
      ) =>
        _Password(
          wrong:
              trouble is PaperException &&
              (trouble! as PaperException).trouble ==
                  PaperTrouble.wrongPassword,
          opening: opening,
          onOpen: _unlock,
        ),
      PaperException(trouble: PaperTrouble.sealed) => _saveInstead(
        'This document has a password',
        'Ridge can’t open it on this phone. Save it, then open it in another '
            'app.',
      ),
      PaperException(trouble: PaperTrouble.unsupported) => _saveInstead(
        'This phone can’t show PDFs in Ridge',
        'Save it, then open it in another app.',
      ),
      PaperException() => _saveInstead(
        'Ridge can’t show this file',
        'It may be damaged. Save it and try another app.',
      ),
      TooBigException() => RidgeEmpty(
        icon: PhosphorIconsDuotone.files,
        title: 'This file is too big for Ridge',
        message: 'Open it on UCT’s site instead.',
        action: widget.onPage == null
            ? null
            : RidgeButton(
                label: 'Open on UCT’s site',
                variant: RidgeButtonStyle.tonal,
                onPressed: widget.onPage,
              ),
      ),
      final trouble when troubleOf(trouble) == Trouble.signIn => RidgeEmpty(
        icon: PhosphorIconsDuotone.signIn,
        title: 'Your ${widget.who} sign-in ended',
        message: 'Sign in again to see this file.',
        action: widget.onSignIn == null
            ? RidgeButton(
                label: 'Go back',
                variant: RidgeButtonStyle.tonal,
                onPressed: () => Navigator.maybePop(context),
              )
            : RidgeButton(
                label: 'Sign in to ${widget.who} again',
                onPressed: _signIn,
              ),
      ),
      final trouble => RidgeTrouble(
        trouble,
        what: 'this file',
        who: widget.who,
        onRetry: _load,
        onOpen: widget.onPage,
      ),
    };
    if (_loading) return SafeArea(top: false, child: message);
    return SafeArea(
      key: ValueKey(message.runtimeType),
      top: false,
      child: Center(child: SingleChildScrollView(child: message)),
    );
  }

  Widget _saveInstead(String title, String message) => RidgeEmpty(
    icon: PhosphorIconsDuotone.file,
    title: title,
    message: message,
    action: RidgeButton(
      label: 'Save',
      icon: PhosphorIconsRegular.downloadSimple,
      variant: RidgeButtonStyle.tonal,
      loading: saving,
      onPressed: _save,
    ),
  );
}

/// The file on its way. A big one says how big, and that it can be left.
class _Coming extends StatelessWidget {
  const _Coming({super.key, required this.progress});

  final DownloadProgress progress;

  /// Smaller files are here before anybody has read a number.
  static const _big = 2 * 1000 * 1000;

  static String _megabytes(int bytes) => (bytes / 1e6).toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final (:here, :all) = progress;
    final big = (all ?? here) >= _big;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const RidgeLoader(),
          if (big) ...[
            const SizedBox(height: RidgeSpace.l),
            Text(
              all == null
                  ? '${_megabytes(here)} MB'
                  : '${_megabytes(here)} of ${_megabytes(all)} MB',
              style: context.type.figure(20, tabular: true),
            ),
            RidgeButton(
              label: 'Stop',
              variant: RidgeButtonStyle.quiet,
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ],
      ),
    );
  }
}

/// Asks for the password of a document. It goes to the phone's reader and
/// nowhere else, and is forgotten when the document closes.
class _Password extends StatefulWidget {
  const _Password({
    required this.wrong,
    required this.opening,
    required this.onOpen,
  });

  final bool wrong;
  final bool opening;
  final ValueChanged<String> onOpen;

  @override
  State<_Password> createState() => _PasswordState();
}

class _PasswordState extends State<_Password> {
  final typed = TextEditingController();

  @override
  void dispose() {
    typed.dispose();
    super.dispose();
  }

  void _open() {
    if (typed.text.isNotEmpty) widget.onOpen(typed.text);
  }

  @override
  Widget build(BuildContext context) => PrivateScreen(
    child: Padding(
      padding: const EdgeInsets.all(RidgeSpace.gutter),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: RidgeCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: RidgeSpace.l,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'This document has a password',
                  style: context.type.heading,
                ),
              ),
              RidgeTextField(
                label: 'Password',
                controller: typed,
                obscure: true,
                autofocus: true,
                enabled: !widget.opening,
                error: widget.wrong ? 'Wrong password. Try again.' : null,
                textInputAction: TextInputAction.go,
                onSubmitted: (_) => _open(),
              ),
              RidgeButton(
                label: 'Open',
                expand: true,
                loading: widget.opening,
                onPressed: _open,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
