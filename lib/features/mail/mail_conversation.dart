import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../data/mail/mail_document.dart';
import '../../data/mail/mail_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import 'mail_content.dart';
import 'mail_date.dart';
import 'mail_letter.dart';
import 'mail_reader.dart';
import 'mail_widgets.dart';

/// Under the letter, folded until it is wanted: what was said before, and the
/// signature.
class MailUnder extends StatelessWidget {
  const MailUnder({
    super.key,
    required this.reader,
    this.foot,
    this.footText,
    this.quoted,
    this.quotedText,
  });

  final MailReader reader;
  final MailFoot? foot;
  final Widget? footText;

  /// The conversation quoted in this message.
  final Widget? quoted;

  /// How that starts.
  final String? quotedText;

  @override
  Widget build(BuildContext context) {
    final foot = this.foot;
    final folds = [
      if (reader.hasOthers || quoted != null)
        RidgeFold(
          title: reader.hasOthers
              ? 'Rest of the conversation'
              : 'Earlier messages',
          summary: quotedText,
          icon: PhosphorIconsRegular.chatsCircle,
          child: _Earlier(reader: reader, quoted: quoted),
        ),
      if (foot != null)
        RidgeFold(
          title: foot.title,
          summary: foot.summary,
          icon: foot.signature
              ? PhosphorIconsRegular.signature
              : PhosphorIconsRegular.scales,
          child: footText!,
        ),
    ];
    return folds.isEmpty ? const SizedBox.shrink() : RidgeFolds(folds);
  }
}

/// The real messages of the conversation, and the text quoted under this one
/// when those cannot be had.
class _Earlier extends StatefulWidget {
  const _Earlier({required this.reader, this.quoted});

  final MailReader reader;
  final Widget? quoted;

  @override
  State<_Earlier> createState() => _EarlierState();
}

class _EarlierState extends State<_Earlier> {
  @override
  void initState() {
    super.initState();
    if (widget.reader.others == null) {
      scheduleMicrotask(widget.reader.loadOthers);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reader = widget.reader;
    final others = reader.others ?? const [];
    if (reader.loadingOthers) {
      return const Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: RidgeSpace.m),
          child: RidgeLoader(width: 34, height: 14),
        ),
      );
    }
    if (others.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, message) in others.indexed) ...[
            if (i > 0) const Divider(indent: 54),
            _ThreadMessage(
              key: ValueKey(message.id),
              message: message,
              open: others.length == 1,
            ),
          ],
        ],
      );
    }
    final quoted = widget.quoted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (reader.othersFailed)
          Padding(
            padding: EdgeInsets.only(bottom: quoted == null ? 0 : RidgeSpace.l),
            child: RidgeNote(
              'The rest of the conversation didn’t load.',
              action: 'Try again',
              onAction: reader.loadOthers,
            ),
          ),
        if (quoted != null)
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                // design: the grey line of a quoted mail, as in every mail app
                left: BorderSide(color: context.rc.line, width: 2),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.only(left: 14),
              child: quoted,
            ),
          )
        else if (!reader.othersFailed)
          Text(
            'There are no other messages in this conversation now.',
            style: context.type.meta,
          ),
      ],
    );
  }
}

class _ThreadMessage extends StatefulWidget {
  const _ThreadMessage({super.key, required this.message, required this.open});

  final MailMessage message;
  final bool open;

  @override
  State<_ThreadMessage> createState() => _ThreadMessageState();
}

class _ThreadMessageState extends State<_ThreadMessage> {
  late bool open = widget.open;
  late final body = _read();

  /// Without its pictures: opening one message must not fetch another's.
  Future<MailContent?> _read() async {
    final html = widget.message.htmlBody;
    if (html == null) return null;
    return MailContent.of((await prepareMailHtml(html).render()).document);
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final person = mailPerson(message);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            expanded: open,
            child: RidgePress(
              onTap: () => setState(() => open = !open),
              depth: .985,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64),
                child: RidgeByline(
                  name: person.label,
                  detail: mailWhen(
                    message.sent ?? message.received,
                    ClockScope.now(context),
                  ),
                  icon: mailPersonIcon(person),
                  paint: mailPersonPaint(context, person),
                  trailing: AnimatedRotation(
                    turns: open ? .5 : 0,
                    duration: context.reduceMotion
                        ? Duration.zero
                        : RidgeMotion.standard,
                    curve: RidgeMotion.curve,
                    child: Icon(
                      PhosphorIconsBold.caretDown,
                      size: 14,
                      color: context.rc.ink3,
                    ),
                  ),
                ),
              ),
            ),
          ),
          RidgeResize(
            alignment: Alignment.topLeft,
            child: open
                ? Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 14),
                    child: FutureBuilder(
                      future: body,
                      builder: (context, state) => switch (state.data) {
                        final MailLetter letter when letter.html.isNotEmpty =>
                          MailWritten(letter.html, letter.pictures),
                        _ when state.connectionState != ConnectionState.done =>
                          const SizedBox(height: RidgeSpace.xl),
                        // A designed message is only shown as it was meant to
                        // look when it is opened by itself.
                        _ => MailPlain(
                          splitPlainFoot(splitPlainMail(message.body).text)
                              .text,
                        ),
                      },
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}
