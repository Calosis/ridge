import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../api/mail/mail_image_loader.dart';
import '../../api/mail/outlook_client.dart';
import '../../api/portal/student_portal.dart';
import '../../data/documents/ridge_document.dart';
import '../../data/mail/mail_actions.dart';
import '../../data/mail/mail_document.dart';
import '../../data/mail/mail_download.dart';
import '../../data/mail/mail_writing.dart';
import 'mail_attachments.dart';
import 'mail_content.dart';
import 'mail_deeds.dart';

/// The open message: fetching it, marking it as read, its files and pictures.
///
/// The inbox keeps hold of this, because on a tablet the row and the message
/// are on screen together and have to agree about flags and what is read.
class MailReader extends ChangeNotifier {
  MailReader({
    required this.client,
    required this.row,
    required this.onLoaded,
    required this.onRead,
    required this.deedsFor,
    required this.onDeed,
    required this.onWrite,
    required this.onWeb,
    this.hasOthers = false,
    this.outgoing = false,
  }) : generation = client.portal.generation,
       flagged = row.isFlagged {
    client.portal.addListener(_sessionChanged);
    client.access.addListener(_accessChanged);
    load();
  }

  final OutlookClient client;

  /// The inbox row this was opened from. Its subject and sender show at once,
  /// while the message itself is fetched.
  final MailMessage row;
  final int generation;

  /// The message as Outlook has it now, before it is shown.
  final void Function(MailMessage message) onLoaded;

  /// Marks the message as read, everywhere it shows.
  final Future<MailOutcome> Function() onRead;
  final List<MailDeed> Function() deedsFor;
  final void Function(MailDeed deed) onDeed;
  final void Function(MailReplyKind kind, MailMessage message) onWrite;
  final void Function(String? url) onWeb;

  /// The inbox lists more messages from this conversation.
  final bool hasOthers;

  /// The student wrote it, so it is shown by who it is for.
  final bool outgoing;

  MailMessage? message;
  MailContent? content;
  bool loading = true;
  String? error;

  List<MailAttachment> attachments = [];
  final files = <String, MailFileState>{};
  bool loadingAttachments = true;
  String? attachmentError;
  bool loadingImages = false;
  int missingImages = 0;

  /// The other messages in this conversation. Null until they are asked for:
  /// most messages are read without them.
  List<MailMessage>? others;
  bool loadingOthers = false;
  bool othersFailed = false;

  bool flagged;
  bool _flagTouched = false;

  /// The session this message belongs to has ended.
  bool expired = false;

  final _images = MailImageLoader();
  int _render = 0;
  bool _disposed = false;

  bool get current =>
      !_disposed &&
      !expired &&
      client.portal.authenticated &&
      client.portal.generation == generation;

  void change(void Function() edit) {
    if (_disposed) return;
    edit();
    notifyListeners();
  }

  /// What can be done to this message now.
  List<MailDeed> get deeds => current ? deedsFor() : const [];

  /// Ridge may send from this mailbox.
  bool get writes => client.access.value.send;

  void _accessChanged() => change(() {});

  void _sessionChanged() {
    if (_disposed || expired || current) return;

    _render++;
    _images.close();
    change(() {
      expired = true;
      loading = false;
      content = null;
      message = null;
      others = null;
      attachments = [];
      files.clear();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _render++;
    _images.close();
    client.portal.removeListener(_sessionChanged);
    client.access.removeListener(_accessChanged);
    super.dispose();
  }

  /// The message changed in the list, or a change made here was put back.
  void sync({bool? read, bool? flagged}) {
    if (_disposed) return;
    final readNow = read != null && message != null && message!.isRead != read;
    final flagNow = flagged != null && flagged != this.flagged;
    if (!readNow && !flagNow) return;

    change(() {
      if (readNow) {
        message!.isRead = read;
      }
      if (flagNow) {
        _flagTouched = true;
        this.flagged = flagged;
        message?.isFlagged = flagged;
      }
    });
  }

  void openWeb() {
    final link = message?.webLink ?? '';
    onWeb(link.isEmpty ? null : link);
  }

  Future<void> load() async {
    change(() {
      loading = true;
      error = null;
    });
    try {
      final result = await client.message(row.id);
      if (!current) return;
      // A flag set while this was on its way is newer than the answer.
      if (_flagTouched) result.isFlagged = flagged;
      change(() {
        message = result;
        flagged = result.isFlagged;
        loading = false;
      });
      onLoaded(result);
      prepareContent();
      await _markRead();
    } catch (e) {
      if (!current) return;
      change(() {
        loading = false;
        error = troubleWords(e, who: 'Outlook');
      });
    }
  }

  /// When it fails the message stays unread in the list, and "Mark as read" is
  /// among its options. Nobody asked for this, so nobody is told.
  Future<void> _markRead() async {
    if (message!.isRead || !client.access.value.mark) return;
    await onRead();
  }

  Future<void> loadOthers() async {
    final conversation = message?.conversationId ?? '';
    if (loadingOthers || conversation.isEmpty || !current) return;

    change(() {
      loadingOthers = true;
      othersFailed = false;
    });
    try {
      final result = await client.conversation(conversation);
      if (!current) return;
      change(
        () => others = [
          for (final other in result)
            if (other.id != row.id) other,
        ],
      );
    } catch (_) {
      if (current) change(() => othersFailed = true);
    } finally {
      if (current) change(() => loadingOthers = false);
    }
  }

  Future<void> prepareContent() async {
    final version = ++_render;
    bool valid() => current && version == _render;
    final html = message?.htmlBody;
    final prepared = html == null ? null : prepareMailHtml(html);
    final inline = <String, String>{};
    if (prepared != null) {
      final initial = await prepared.render();
      if (!valid()) return;
      change(() {
        content = MailContent.of(initial.document);
        missingImages = 0;
        loadingImages = prepared.hasImages;
      });
    }
    try {
      final result = await client.attachmentsFor(row.id);
      if (!valid()) return;
      change(() {
        attachments = result;
        attachmentError = null;
      });
      if (prepared?.hasInlineImages == true) {
        final names = <String, int>{};
        for (final attachment in result) {
          names.update(
            attachment.name,
            (count) => count + 1,
            ifAbsent: () => 1,
          );
        }
        var total = 0;
        for (final attachment in result.where(
          (a) =>
              a.isInline &&
              a.isFile &&
              (a.contentType.startsWith('image/') ||
                  RegExp(
                    r'\.(png|jpe?g|gif|webp|bmp|avif)$',
                    caseSensitive: false,
                  ).hasMatch(a.name)),
        )) {
          if (!valid()) return;
          if (total + attachment.size > 20 * 1024 * 1024) continue;
          total += attachment.size;
          try {
            final image = await client.inlineImage(row.id, attachment);
            final data = mailImageData(image.contentType, image.bytes);
            if (data != null) {
              final cid = normaliseContentId(image.contentId);
              if (cid.isNotEmpty) inline[cid] = data;
              // Some Exchange signatures omit contentId but retain the filename.
              if (names[attachment.name] == 1) {
                inline.putIfAbsent(
                  normaliseContentId(attachment.name),
                  () => data,
                );
              }
            }
          } catch (_) {
            /* Missing images are reported after rendering. */
          }
        }
      }
    } catch (_) {
      if (valid()) {
        change(() => attachmentError = 'The attachments didn’t load.');
      }
    }
    if (!valid()) return;

    change(() => loadingAttachments = false);
    if (prepared != null && prepared.hasImages) {
      final result = await prepared.render(
        loadImage: (url) async => valid() ? _images.load(url) : null,
        inlineImages: inline,
      );
      if (!valid()) return;
      change(() {
        content = MailContent.of(result.document);
        missingImages = result.missingImages;
        loadingImages = false;
      });
    }
  }

  void retryContent() {
    change(() {
      loadingAttachments = true;
      attachmentError = null;
    });
    prepareContent();
  }

  /// The file itself, to show. It belongs to the account this message is in:
  /// when that has changed in the meantime, nothing of it is shown.
  Future<RidgeDocument> read(MailAttachment attachment) async {
    try {
      final bytes = await client.attachmentBytes(row.id, attachment);
      if (current) {
        return RidgeDocument(
          bytes: bytes,
          name: attachment.downloadName,
          contentType: attachment.contentType,
        );
      }
    } catch (_) {
      if (current) rethrow;
    }
    throw Trouble.signIn;
  }

  Future<void> download(MailAttachment attachment) async {
    if (!current || files.containsValue(MailFileState.downloading)) return;
    if (!attachment.downloadable) {
      openWeb();
      return;
    }

    void show(MailFileState state) {
      if (current) change(() => files[attachment.id] = state);
    }

    show(MailFileState.downloading);
    try {
      final bytes = await client.attachmentBytes(row.id, attachment);
      if (!current) return;
      final saved = await saveMailAttachment(
        attachment.downloadName,
        attachment.contentType,
        bytes,
      );
      show(saved ? MailFileState.saved : MailFileState.idle);
    } catch (_) {
      show(MailFileState.failed);
    }
  }
}
