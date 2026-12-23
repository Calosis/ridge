import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/mail/outlook_client.dart';
import '../../core/campus_clock.dart';
import '../../data/mail/mail_writing.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_select.dart';
import '../../ui/ridge_skeleton.dart';
import '../../ui/ridge_viewer.dart';
import 'mail_attachments.dart';
import 'mail_content.dart';
import 'mail_conversation.dart';
import 'mail_date.dart';
import 'mail_deeds.dart';
import 'mail_html_view.dart';
import 'mail_letter.dart';
import 'mail_reader.dart';
import 'mail_sender.dart';
import 'mail_widgets.dart';

/// Shows a [MailReader], beside the inbox or over it.
class MailDetailPage extends StatefulWidget {
  const MailDetailPage({super.key, required this.reader});

  final MailReader reader;

  @override
  State<MailDetailPage> createState() => _MailDetailPageState();
}

class _MailDetailPageState extends State<MailDetailPage> {
  late final MailReader reader = widget.reader;
  final scroll = ScrollController();
  final webKey = GlobalKey();
  bool folded = false;
  bool plain = false;

  /// At night, show a designed message in the colours its author chose.
  bool original = false;

  /// List the pictures in the text as files too, to save one.
  bool pictures = false;
  ({MailDesign design, RidgeColors? night, String page})? rendered;

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  /// Pictures and PDFs open in Ridge. Everything else is saved.
  void openFile(MailAttachment file) {
    if (!mailFileOpens(file)) {
      reader.download(file);
      return;
    }
    unawaited(
      RidgeViewer.open(
        context,
        title: file.name,
        who: 'Outlook',
        load: () => reader.read(file),
      ),
    );
  }

  /// A web view scrolls by itself, so the header follows it: out of the way
  /// once reading starts, back again at the top.
  void webScrolled(double y) {
    final body = webKey.currentContext;
    if (body == null || !scroll.hasClients) return;

    final duration = context.reduceMotion
        ? const Duration(milliseconds: 1)
        : RidgeMotion.standard;
    if (!folded && y > 6) {
      folded = true;
      Scrollable.ensureVisible(
        body,
        duration: duration,
        curve: RidgeMotion.curve,
      );
    } else if (folded && y <= 0) {
      folded = false;
      scroll.animateTo(0, duration: duration, curve: RidgeMotion.curve);
    }
  }

  String webPage(MailDesign design) {
    final night = context.isNight && !original ? context.rc : null;
    final last = rendered;
    if (last != null && identical(last.design, design) && last.night == night) {
      return last.page;
    }
    final page = design.page(paper: paper, night: night);
    rendered = (design: design, night: night, page: page);
    return page;
  }

  /// White at night only when the author's own colours were asked for.
  Color get paper => !context.isNight
      ? context.rc.surface
      : original
      ? Colors.white
      : context.rc.canvas;

  void showSender(MailMessage message) => showRidgeSheet<void>(
    context,
    title: mailWriter(message).label,
    builder: (context) => _SenderDetails(message: message),
  );

  List<RidgeOption<VoidCallback>> options(
    MailMessage message,
    MailContent? content,
    List<MailDeed> deeds,
  ) => [
    // Reply all and Forward are in the bar when there is one.
    if (reader.writes && (context.window.short || !_answers(message))) ...[
      if (_answers(message) && _others(message))
        RidgeOption(
          () => reader.onWrite(MailReplyKind.replyAll, message),
          'Reply all',
          icon: PhosphorIconsRegular.arrowBendDoubleUpLeft,
        ),
      RidgeOption(
        () => reader.onWrite(MailReplyKind.forward, message),
        'Forward',
        icon: PhosphorIconsRegular.arrowBendUpRight,
      ),
    ],
    for (final deed in deeds)
      if (const {
        MailDeed.read,
        MailDeed.unread,
        MailDeed.move,
        MailDeed.delete,
      }.contains(deed))
        RidgeOption(
          () => reader.onDeed(deed),
          deed.label,
          icon: deed.icon,
          destructive: deed == MailDeed.delete,
        ),
    if (message.htmlBody != null)
      RidgeOption(
        () => setState(() => plain = !plain),
        plain ? 'Show formatting' : 'Show as plain text',
        icon: plain
            ? PhosphorIconsRegular.article
            : PhosphorIconsRegular.textAlignLeft,
      ),
    if (content is MailDesign && context.isNight)
      RidgeOption(
        () => setState(() => original = !original),
        original ? 'Use night colours' : 'Show original colours',
        icon: original
            ? PhosphorIconsRegular.moon
            : PhosphorIconsRegular.palette,
      ),
    if (reader.attachments.any((file) => mailPictureInText(message, file)))
      RidgeOption(
        () => setState(() => pictures = !pictures),
        pictures ? 'Hide pictures from the file list' : 'Save a picture',
        icon: PhosphorIconsRegular.image,
      ),
    if (message.webLink.isNotEmpty)
      RidgeOption(
        reader.openWeb,
        'Open in Outlook',
        icon: PhosphorIconsRegular.globe,
      ),
  ];

  Future<void> choose(List<RidgeOption<VoidCallback>> options) async {
    final run = await showRidgeOptions<VoidCallback>(
      context,
      title: 'Message options',
      options: options,
    );
    if (mounted && reader.current) run?.call();
  }

  /// Whether there is anyone to answer.
  static bool _answers(MailMessage message) =>
      message.webLink.isNotEmpty && !mailNoReply(message.senderAddress);

  /// Someone besides the sender and the student was on it. Outlook does not
  /// always say, and then the choice stays.
  static bool _others(MailMessage message) =>
      message.to == null || message.to!.length + (message.cc?.length ?? 0) > 1;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: reader,
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    if (reader.expired) {
      return RidgePage(
        title: 'Message',
        children: [
          RidgeEmpty(
            title: 'This message is closed',
            message: 'Your UCT sign-in ended or changed. Go back to your mail.',
            action: RidgeButton(
              label: 'Close message',
              variant: RidgeButtonStyle.tonal,
              onPressed: () => Navigator.maybePop(context),
            ),
          ),
        ],
      );
    }

    final message = reader.message ?? reader.row;
    final content = plain ? null : reader.content;
    final short = context.window.short;
    final loaded = reader.message != null;
    final reply = loaded && _answers(message);
    final deeds = reader.deeds;
    final put = deeds
        .where((d) => d == MailDeed.archive || d == MailDeed.inbox)
        .firstOrNull;
    final options = loaded
        ? this.options(message, content, deeds)
        : const <RidgeOption<VoidCallback>>[];
    final person = mailPerson(message, outgoing: reader.outgoing);
    Widget button(IconData icon, String label, VoidCallback? onTap) =>
        RidgeRoundButton(
          icon: icon,
          label: label,
          color: Colors.white,
          background: Colors.white.withValues(alpha: .16),
          onTap: onTap,
        );
    final byline = RidgeByline(
      name: mailRowName(message, outgoing: reader.outgoing),
      detail: [
        mailWhen(
          reader.outgoing ? message.sent ?? message.received : message.received,
          ClockScope.now(context),
        ),
        // A name is easy to make up. From outside UCT the address goes with it.
        if (!reader.outgoing &&
            message.senderAddress.isNotEmpty &&
            !mailFromUct(message.senderAddress) &&
            person.label != message.senderAddress)
          message.senderAddress,
      ].join(', '),
      icon: mailPersonIcon(person),
      trailing: Icon(
        PhosphorIconsBold.caretDown,
        size: 15,
        color: Colors.white.withValues(alpha: .86),
      ),
    );
    return RidgePage(
      title: message.subject.isEmpty ? '(No subject)' : message.subject,
      longTitle: true,
      paint: mailPersonPaint(context, person),
      seed: mailSeed(person),
      controller: scroll,
      header: PreferredSize(
        preferredSize: byline.preferredSize,
        child: Semantics(
          container: true,
          hint: 'Sender details',
          child: RidgePress(
            onTap: () => showSender(message),
            depth: .985,
            child: byline,
          ),
        ),
      ),
      actions: [
        if (deeds.contains(MailDeed.flag) || deeds.contains(MailDeed.unflag))
          button(
            reader.flagged ? PhosphorIconsFill.flag : PhosphorIconsRegular.flag,
            reader.flagged ? MailDeed.unflag.label : MailDeed.flag.label,
            () =>
                reader.onDeed(reader.flagged ? MailDeed.unflag : MailDeed.flag),
          ),
        // A bar at the bottom would take a third of a phone on its side.
        if (reply && short)
          button(
            PhosphorIconsRegular.arrowBendUpLeft,
            reader.writes ? 'Reply' : 'Reply in Outlook',
            reader.writes
                ? () => reader.onWrite(MailReplyKind.reply, message)
                : reader.openWeb,
          )
        else if (put != null)
          button(put.icon, put.label, () => reader.onDeed(put)),
        // Outlook web alone needs no menu, and Reply already leads there.
        if (options.length > 1)
          button(
            PhosphorIconsBold.dotsThree,
            'Message options',
            () => choose([
              if (reply && short && put != null)
                RidgeOption(
                  () => reader.onDeed(put),
                  put.label,
                  icon: put.icon,
                ),
              ...options,
            ]),
          )
        else if (options.isNotEmpty && (reader.writes || !reply))
          button(
            options.single.icon!,
            options.single.label,
            options.single.value,
          ),
      ],
      bottomBar: MailBottomBar(
        child: !reply || short
            ? null
            : RidgeActionBar(
                child: reader.writes
                    ? _ReplyBar(
                        all: _others(message),
                        onWrite: (kind) => reader.onWrite(kind, message),
                      )
                    : Align(
                        alignment: AlignmentDirectional.centerStart,
                        heightFactor: 1,
                        child: RidgeButton(
                          label: 'Reply in Outlook',
                          icon: PhosphorIconsRegular.arrowBendUpLeft,
                          variant: RidgeButtonStyle.tonal,
                          expand: context.window.compact,
                          onPressed: reader.openWeb,
                        ),
                      ),
              ),
      ),
      slivers: [
        SliverPadding(
          padding: ridgeGutters(context),
          sliver: SliverToBoxAdapter(child: _above(message, content)),
        ),
        if (content is MailDesign)
          SliverLayoutBuilder(
            builder: (context, constraints) => SliverToBoxAdapter(
              child: SizedBox(
                key: webKey,
                height:
                    constraints.viewportMainAxisExtent -
                    MediaQuery.paddingOf(context).top -
                    56,
                child: MailHtmlView(
                  document: webPage(content),
                  paper: paper,
                  onScroll: webScrolled,
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: ridgeGutters(context),
            sliver: SliverToBoxAdapter(
              child: AnimatedSwitcher(
                duration: context.reduceMotion
                    ? Duration.zero
                    : RidgeMotion.standard,
                switchInCurve: RidgeMotion.curve,
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topLeft,
                  children: [...previous, ?current],
                ),
                child: KeyedSubtree(
                  key: ValueKey((
                    reader.loading,
                    reader.error,
                    plain,
                    content == null,
                  )),
                  child: SizedBox(
                    width: double.infinity,
                    child: _body(message, content),
                  ),
                ),
              ),
            ),
          ),
        if (content is! MailDesign && (!reply || short)) const MailBottomRoom(),
      ],
    );
  }

  /// What belongs to the message but is not what it says.
  Widget _above(MailMessage message, MailContent? content) {
    final files = [
      for (final file in reader.attachments)
        if (pictures || !mailPictureInText(message, file)) file,
    ];

    Widget gap(Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: RidgeSpace.l),
      child: child,
    );
    final parts = reader.message == null
        ? const <Widget>[]
        : _parts(message, files, gap);
    return RidgeResize(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // A designed message starts right under the header.
          if (parts.isNotEmpty || content is! MailDesign)
            const SizedBox(height: RidgeSpace.l),
          ...parts,
        ],
      ),
    );
  }

  List<Widget> _parts(
    MailMessage message,
    List<MailAttachment> files,
    Widget Function(Widget child) gap,
  ) => [
    if (files.isNotEmpty)
      gap(MailAttachments(files: files, states: reader.files, onOpen: openFile))
    else if (reader.loadingAttachments && message.attachments)
      gap(const MailAttachmentSkeleton()),
    if (reader.attachmentError case final message?)
      gap(
        RidgeNote(message, action: 'Try again', onAction: reader.retryContent),
      )
    else if (reader.loadingImages)
      gap(
        Semantics(
          liveRegion: true,
          child: Row(
            children: [
              const RidgeLoader(width: 34, height: 14),
              const SizedBox(width: 10),
              Flexible(
                child: Text('Loading pictures', style: context.type.meta),
              ),
            ],
          ),
        ),
      )
    else if (reader.missingImages > 0)
      gap(
        Row(
          children: [
            Flexible(
              child: Text(
                reader.missingImages == 1
                    ? 'One picture didn’t load.'
                    : '${reader.missingImages} pictures didn’t load.',
                style: context.type.meta,
              ),
            ),
            const SizedBox(width: RidgeSpace.s),
            RidgeButton(
              label: 'Try again',
              variant: RidgeButtonStyle.quiet,
              small: true,
              onPressed: reader.retryContent,
            ),
          ],
        ),
      ),
  ];

  Widget _body(MailMessage message, MailContent? content) {
    if (reader.loading) return const _BodySkeleton();
    if (reader.error case final error?) {
      return _NotOpened(
        preview: message.preview,
        error: error,
        onRetry: reader.load,
        onWeb: reader.openWeb,
      );
    }
    if (content is MailLetter) {
      final MailLetter(:html, :foot, :earlier, :pictures) = content;
      return _Letter(
        text: html.isEmpty ? const MailNoText() : MailWritten(html, pictures),
        under: MailUnder(
          reader: reader,
          foot: foot,
          footText: foot == null
              ? null
              : MailWritten(foot.text, pictures, quiet: true),
          quoted: earlier == null
              ? null
              : MailWritten(earlier, pictures, quiet: true),
          quotedText: content.earlierLine,
        ),
      );
    }
    // Formatting is worked out in a moment. Do not flash the plain version.
    if (message.htmlBody != null && !plain) return const _BodySkeleton();
    final (text: fresh, :earlier) = splitPlainMail(message.body);
    final (:text, :foot) = splitPlainFoot(fresh);
    return _Letter(
      text: MailPlain(text),
      under: MailUnder(
        reader: reader,
        foot: foot,
        footText: foot == null ? null : RidgeProse.structured(foot.text),
        quoted: earlier == null ? null : RidgeProse(earlier),
        quotedText: earlier == null ? null : quotedLine(earlier),
      ),
    );
  }
}

/// Reply first and widest. The other two keep their names where there is room.
class _ReplyBar extends StatelessWidget {
  const _ReplyBar({required this.all, required this.onWrite});

  final bool all;
  final ValueChanged<MailReplyKind> onWrite;

  @override
  Widget build(BuildContext context) {
    final compact = context.window.compact;
    final reply = RidgeButton(
      label: 'Reply',
      icon: PhosphorIconsRegular.arrowBendUpLeft,
      variant: RidgeButtonStyle.tonal,
      expand: compact,
      onPressed: () => onWrite(MailReplyKind.reply),
    );
    Widget other(MailReplyKind kind, String label, IconData icon) => compact
        ? RidgeRoundButton(
            icon: icon,
            label: label,
            size: 48,
            onTap: () => onWrite(kind),
          )
        : RidgeButton(
            label: label,
            icon: icon,
            variant: RidgeButtonStyle.tonal,
            onPressed: () => onWrite(kind),
          );
    final others = [
      if (all)
        other(
          MailReplyKind.replyAll,
          'Reply all',
          PhosphorIconsRegular.arrowBendDoubleUpLeft,
        ),
      other(
        MailReplyKind.forward,
        'Forward',
        PhosphorIconsRegular.arrowBendUpRight,
      ),
    ];
    return compact
        ? Row(
            spacing: RidgeSpace.s,
            children: [
              Expanded(child: reply),
              ...others,
            ],
          )
        : Wrap(
            spacing: RidgeSpace.s,
            runSpacing: RidgeSpace.s,
            children: [reply, ...others],
          );
  }
}

/// What was written, on its own sheet, and what belongs under it.
class _Letter extends StatelessWidget {
  const _Letter({required this.text, required this.under});

  final Widget text;
  final Widget under;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RidgeReading(folds: false, child: text),
      const SizedBox(height: RidgeSpace.m),
      under,
    ],
  );
}

/// The message did not open. What the inbox knew of it is still something to
/// read.
class _NotOpened extends StatelessWidget {
  const _NotOpened({
    required this.preview,
    required this.error,
    required this.onRetry,
    required this.onWeb,
  });

  final String preview;
  final String error;
  final VoidCallback onRetry;
  final VoidCallback onWeb;

  @override
  Widget build(BuildContext context) => RidgeCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (preview.trim().isNotEmpty) ...[
          Text('The first lines', style: context.type.lead),
          const SizedBox(height: 6),
          Text(preview.trim(), style: context.type.body.copyWith(height: 1.62)),
          const Divider(height: 36),
        ],
        RidgeEmpty(
          compact: true,
          icon: PhosphorIconsDuotone.cloudSlash,
          title: 'This message didn’t open',
          message: error,
          action: Wrap(
            alignment: WrapAlignment.center,
            spacing: RidgeSpace.s,
            runSpacing: RidgeSpace.s,
            children: [
              RidgeButton(label: 'Try again', onPressed: onRetry),
              RidgeButton(
                label: 'Open in Outlook',
                variant: RidgeButtonStyle.quiet,
                onPressed: onWeb,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _BodySkeleton extends StatelessWidget {
  const _BodySkeleton();

  @override
  Widget build(BuildContext context) {
    final line = context.type.body.copyWith(height: 1.62);
    return RidgeReading(
      folds: false,
      child: RidgeSkeleton(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final fill in [
              .38,
              0.0,
              1.0,
              .94,
              .62,
              0.0,
              .97,
              .9,
              .99,
              .45,
            ])
              fill == 0
                  ? const SizedBox(height: RidgeSpace.l)
                  : MailSkeletonLine(line, fill: fill),
          ],
        ),
      ),
    );
  }
}

/// Who a message is from and for, in full.
class _SenderDetails extends StatelessWidget {
  const _SenderDetails({required this.message});

  final MailMessage message;

  /// A course list can have hundreds of people on it.
  static const _shown = 8;

  @override
  Widget build(BuildContext context) {
    Widget section(String label, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: RidgeSpace.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: context.type.micro),
          const SizedBox(height: 3),
          ...children,
        ],
      ),
    );
    Widget fact(String label, String value) =>
        section(label, [SelectableText(value, style: context.type.body)]);
    // Outlook leaves these out of some messages. Say nothing rather than
    // "to nobody".
    Widget? people(String label, List<MailPerson>? list) =>
        list == null || list.isEmpty
        ? null
        : section(label, [
            for (final (i, person) in list.take(_shown).indexed) ...[
              if (i > 0) const SizedBox(height: RidgeSpace.s),
              SelectableText(person.label, style: context.type.body),
              if (person.name.isNotEmpty && person.address.isNotEmpty)
                SelectableText(person.address, style: context.type.meta),
            ],
            if (list.length > _shown)
              Padding(
                padding: const EdgeInsets.only(top: RidgeSpace.s),
                child: Text(
                  'and ${list.length - _shown} more',
                  style: context.type.meta,
                ),
              ),
          ]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (message.senderAddress.isNotEmpty)
          fact('From', message.senderAddress),
        ?people('To', message.to),
        ?people('Cc', message.cc),
        if (message.received == null && message.sent != null)
          fact('Sent', mailFullDate(message.sent))
        else
          fact('Received', mailFullDate(message.received)),
        if (message.senderAddress.isNotEmpty)
          RidgeButton(
            label: 'Copy address',
            icon: PhosphorIconsRegular.copySimple,
            variant: RidgeButtonStyle.tonal,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: message.senderAddress));
              showRidgeToast(
                context,
                'Address copied',
                icon: PhosphorIconsFill.checkCircle,
              );
              Navigator.pop(context);
            },
          ),
      ],
    );
  }
}
