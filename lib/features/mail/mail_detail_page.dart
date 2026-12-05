import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../api/mail/mail_image_loader.dart';
import '../../api/mail/outlook_client.dart';
import '../../api/portal/student_portal.dart';
import '../../data/mail/mail_document.dart';
import '../../data/mail/mail_download.dart';
import '../../theme/ridge_theme.dart';
import 'mail_date.dart';
import 'mail_html_view.dart';
import 'outlook_web_page.dart';

class MailDetailPage extends StatefulWidget {
  const MailDetailPage({
    super.key,
    required this.client,
    required this.message,
  });

  final OutlookClient client;
  final MailMessage message;

  @override
  State<MailDetailPage> createState() => _MailDetailPageState();
}

class _MailDetailPageState extends State<MailDetailPage> {
  late final int generation;
  MailMessage? message;
  bool loading = true;
  bool marked = false;
  String? error;
  String? readError;
  String? attachmentError;
  List<MailAttachment> attachments = [];
  final imageLoader = MailImageLoader();
  String? document;
  bool loadingAttachments = true;
  bool loadingImages = false;
  bool plain = false;
  int missingImages = 0;
  int renderVersion = 0;
  String? downloading;

  bool get current => mounted && valid;

  void openWeb() => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => OutlookWebPage(
        portal: widget.client.portal,
        url: message?.webLink.isNotEmpty == true ? message!.webLink : null,
      ),
    ),
  );

  Future<void> prepareContent() async {
    final version = ++renderVersion;
    final html = message?.htmlBody;
    final prepared = html == null ? null : prepareMailHtml(html);
    final inline = <String, String>{};
    if (prepared != null) {
      final initial = await prepared.render();
      if (!current || version != renderVersion) return;
      setState(() {
        document = initial.document;
        missingImages = 0;
        loadingImages = prepared.hasImages;
      });
    }
    try {
      final result = await widget.client.attachmentsFor(widget.message.id);
      if (!current || version != renderVersion) return;
      setState(() {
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
          if (!current || version != renderVersion) return;
          if (total + attachment.size > 20 * 1024 * 1024) continue;
          total += attachment.size;
          try {
            final image = await widget.client.inlineImage(
              widget.message.id,
              attachment,
            );
            final data = mailImageData(image.contentType, image.bytes);
            if (data != null) {
              final cid = normaliseContentId(image.contentId);
              if (cid.isNotEmpty) {
                inline[cid] = data;
              }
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
      if (current && version == renderVersion) {
        setState(
          () => attachmentError =
              'Attachments could not load. Retry or use Outlook web.',
        );
      }
    }
    if (!current || version != renderVersion) return;

    setState(() => loadingAttachments = false);
    if (prepared != null && prepared.hasImages) {
      final result = await prepared.render(
        loadImage: (url) async {
          if (!current || version != renderVersion) return null;
          return imageLoader.load(url);
        },
        inlineImages: inline,
      );
      if (!current || version != renderVersion) return;
      setState(() {
        document = result.document;
        missingImages = result.missingImages;
        loadingImages = false;
      });
    }
  }

  Future<void> download(
    MailAttachment attachment,
    VoidCallback updateSheet,
  ) async {
    if (downloading != null || !valid) return;
    if (!attachment.downloadable) {
      openWeb();
      return;
    }

    setState(() => downloading = attachment.id);
    updateSheet();
    try {
      final bytes = await widget.client.attachmentBytes(
        widget.message.id,
        attachment,
      );
      if (!current) return;
      final saved = await saveMailAttachment(
        attachment.downloadName,
        attachment.contentType,
        bytes,
      );
      if (mounted && valid && saved) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Attachment saved.')));
      }
    } catch (_) {
      if (mounted && valid) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not save this attachment. Retry or open Outlook web.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => downloading = null);
        updateSheet();
      }
    }
  }

  void showAttachments() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .65,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Attachments',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Expanded(
                child: ListView(
                  children: attachments
                      .map(
                        (a) => ListTile(
                          leading: Icon(
                            a.isInline
                                ? Icons.image_outlined
                                : Icons.attach_file,
                          ),
                          title: Text(a.name),
                          subtitle: Text(
                            '${a.size < 1024 ? '${a.size} B' : '${(a.size / 1024).ceil()} KB'}${a.isInline ? ' · Inline image' : ''}${!a.downloadable ? ' · Open in Outlook web' : ''}',
                          ),
                          trailing: downloading == a.id
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  a.downloadable
                                      ? Icons.download
                                      : Icons.open_in_browser,
                                ),
                          onTap: downloading != null
                              ? null
                              : () => download(a, () {
                                  if (context.mounted) update(() {});
                                }),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  bool get valid =>
      widget.client.portal.authenticated &&
      widget.client.portal.generation == generation;

  @override
  void initState() {
    super.initState();
    generation = widget.client.portal.generation;
    widget.client.portal.addListener(changed);
    load();
  }

  void changed() {
    if (!valid && mounted) {
      setState(() {
        renderVersion++;
        imageLoader.close();
        document = null;
        attachments = [];
        message = null;
        loading = false;
        error =
            'Your UCT session changed. Close this message and sign in again.';
      });
    }
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.client.message(widget.message.id);
      if (mounted && valid) {
        setState(() => message = result);
        prepareContent();
        await markRead();
      }
    } catch (e) {
      if (mounted && valid) {
        setState(
          () => error = e is PortalException
              ? e.message
              : 'Could not open this message.',
        );
      }
    } finally {
      if (mounted && valid) setState(() => loading = false);
    }
  }

  Future<void> markRead() async {
    if (message?.isRead == true) {
      marked = true;
      return;
    }

    try {
      await widget.client.markRead(widget.message.id);
      if (mounted && valid) {
        setState(() {
          marked = true;
          message?.isRead = true;
          readError = null;
        });
      }
    } catch (_) {
      if (mounted && valid) {
        setState(
          () => readError = 'The message opened, but could not be marked as read. Retry or open Outlook web.',
        );
      }
    }
  }

  @override
  void dispose() {
    renderVersion++;
    imageLoader.close();
    widget.client.portal.removeListener(changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: false,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) Navigator.pop(context, marked);
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Message'),
        actions: [
          if (valid)
            IconButton(
              tooltip: 'Open in Outlook web',
              icon: const Icon(Icons.open_in_browser),
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => OutlookWebPage(
                    portal: widget.client.portal,
                    url: message?.webLink.isNotEmpty == true
                        ? message!.webLink
                        : null,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: AnimatedSwitcher(
        key: ValueKey(valid),
        duration: context.reduceMotion
            ? RidgeMotion.quick
            : RidgeMotion.standard,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child:
              context.reduceMotion ||
                  child.key != const ValueKey('mail-message')
              ? child
              : SlideTransition(
                  position: Tween(
                    begin: const Offset(0, .015),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
        ),
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : error != null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(error!),
                    if (valid)
                      TextButton(onPressed: load, child: const Text('Retry')),
                  ],
                ),
              )
            : !valid
            ? const SizedBox()
            : Column(
                key: const ValueKey('mail-message'),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          message!.subject.isEmpty
                              ? '(No subject)'
                              : message!.subject,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${message!.sender} · ${mailDate(message!.received)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SelectableText(
                          message!.senderAddress,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (readError != null)
                          Row(
                            children: [
                              Expanded(child: Text(readError!, maxLines: 2)),
                              TextButton(
                                onPressed: markRead,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        Wrap(
                          spacing: 8,
                          children: [
                            if (loadingAttachments)
                              const Padding(
                                padding: EdgeInsets.all(8),
                                child: Text('Loading attachments…'),
                              ),
                            if (attachments.isNotEmpty)
                              TextButton.icon(
                                onPressed: showAttachments,
                                icon: const Icon(Icons.attach_file),
                                label: Text(
                                  'Attachments (${attachments.length})',
                                ),
                              ),
                            if (attachmentError != null)
                              TextButton(
                                onPressed: () {
                                  setState(() => loadingAttachments = true);
                                  prepareContent();
                                },
                                child: const Text('Retry attachments'),
                              ),
                            if (message!.htmlBody != null)
                              TextButton.icon(
                                onPressed: () => setState(() => plain = !plain),
                                icon: Icon(
                                  plain
                                      ? Icons.web
                                      : Icons.text_snippet_outlined,
                                ),
                                label: Text(
                                  plain ? 'Formatted email' : 'Plain text',
                                ),
                              ),
                            TextButton(
                              onPressed: openWeb,
                              child: const Text('Full Outlook'),
                            ),
                          ],
                        ),
                        if (attachmentError != null)
                          Text(
                            attachmentError!,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        if (loadingImages) const LinearProgressIndicator(),
                        if (!loadingImages && missingImages > 0)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '$missingImages image(s) could not load.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                              TextButton(
                                onPressed: prepareContent,
                                child: const Text('Retry images'),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: !plain && document != null
                        ? MailHtmlView(document: document!)
                        : SingleChildScrollView(
                            padding: const EdgeInsets.all(20),
                            child: SelectableText(
                              message!.body.isEmpty
                                  ? 'This message has no text content.'
                                  : message!.body,
                            ),
                          ),
                  ),
                ],
              ),
      ),
    ),
  );
}
