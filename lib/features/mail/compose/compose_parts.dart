import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/mail/mail_models.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/campus_landscape.dart';
import '../../../ui/ridge_components.dart';
import '../mail_attachments.dart';
import '../mail_content.dart' show quotedLine;
import 'mail_writer.dart';

/// The subject or the message itself, straight on the sheet like a letter.
class LetterField extends StatelessWidget {
  const LetterField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    required this.style,
    this.focusNode,
    this.enabled = true,
    this.autofocus = false,
    this.minLines = 1,
    this.action,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String label;
  final String hint;
  final TextStyle style;
  final bool enabled;
  final bool autofocus;
  final int minLines;
  final TextInputAction? action;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    // design: a letter has no boxes around its lines, RidgeTextField does
    child: TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      autofocus: autofocus,
      minLines: minLines,
      maxLines: null,
      textInputAction: action,
      keyboardType: action == null ? TextInputType.multiline : null,
      onSubmitted: onSubmitted,
      textCapitalization: TextCapitalization.sentences,
      // Room to see what comes next while typing at the bottom.
      scrollPadding: const EdgeInsets.all(RidgeSpace.xxl),
      style: style,
      decoration: InputDecoration(
        isDense: true,
        filled: false,
        hintText: hint,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
      ),
    ),
  );
}

/// The files on a message, each with a way to take it off again.
class ComposeFiles extends StatelessWidget {
  const ComposeFiles({
    super.key,
    required this.files,
    required this.enabled,
    required this.onRemove,
    required this.onRetry,
  });

  final List<ComposeFile> files;
  final bool enabled;
  final ValueChanged<ComposeFile> onRemove;
  final ValueChanged<ComposeFile> onRetry;

  @override
  Widget build(BuildContext context) => RidgeGroup(
    inset: 72,
    children: [
      for (final file in files)
        _FileRow(
          key: ObjectKey(file),
          file: file,
          onRemove: enabled ? () => onRemove(file) : null,
          onRetry: enabled ? () => onRetry(file) : null,
        ),
    ],
  );
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    super.key,
    required this.file,
    required this.onRemove,
    required this.onRetry,
  });

  final ComposeFile file;
  final VoidCallback? onRemove;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final failed = file.state == ComposeFileState.failed;
    final adding = file.state == ComposeFileState.adding;
    final kind = mailFileKind(
      MailAttachment.fromJson({
        'id': '',
        'name': file.name,
        'contentType': file.contentType,
      }),
    );
    final paint = c.paint(kind.hue);
    final size = mailFileSize(file.size);
    return Padding(
      padding: const EdgeInsets.fromLTRB(RidgeSpace.m, 10, 6, 10),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Container(
              width: 46,
              height: 46,
              padding: const EdgeInsets.all(RidgeSpace.xs),
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: paint.wash,
                shape: ridgeShape(RidgeRadius.tile),
              ),
              child: FittedBox(
                child: Text(
                  kind.label,
                  style: context.type.micro.copyWith(color: paint.tone),
                ),
              ),
            ),
          ),
          const SizedBox(width: RidgeSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  file.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.label,
                ),
                Text(
                  failed
                      ? file.problem
                      : adding
                      ? 'Adding $size'
                      : file.original
                      ? '$size, from the original'
                      : size,
                  style: context.type.meta.copyWith(
                    color: failed ? c.signal : null,
                  ),
                ),
              ],
            ),
          ),
          if (adding)
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(left: RidgeSpace.s),
                child: RidgeLoader(width: 30, height: 12, color: c.ink2),
              ),
            ),
          if (failed)
            RidgeRoundButton(
              icon: PhosphorIconsBold.arrowClockwise,
              label: 'Try ${file.name} again',
              color: c.link,
              background: Colors.transparent,
              onTap: onRetry,
            ),
          RidgeRoundButton(
            icon: PhosphorIconsBold.x,
            label: 'Remove ${file.name}',
            color: c.ink2,
            background: Colors.transparent,
            onTap: onRemove,
          ),
        ],
      ),
    );
  }
}

/// What will stand under the student's words. Closed, so that it does not get
/// in the way, but always there to be checked.
class QuotedOriginal extends StatelessWidget {
  const QuotedOriginal({
    super.key,
    required this.title,
    required this.text,
    this.note,
  });

  final String title;
  final String text;

  /// What may go wrong with it. Never folded away.
  final String? note;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RidgeFolds([
        RidgeFold(
          title: title,
          summary: quotedLine(text),
          icon: PhosphorIconsRegular.quotes,
          child: text.trim().isEmpty
              ? Text('It has no text.', style: context.type.meta)
              : RidgeWords(
                  child: Text(
                    text,
                    style: context.type.body.copyWith(color: context.rc.ink2),
                  ),
                ),
        ),
      ]),
      if (note case final note?)
        Padding(
          padding: const EdgeInsets.fromLTRB(RidgeSpace.l, 10, RidgeSpace.l, 0),
          child: Text(note, style: context.type.meta),
        ),
    ],
  );
}
