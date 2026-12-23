import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/documents/ridge_document.dart';
import '../../data/mail/mail_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';

enum MailFileState { idle, downloading, saved, failed }

String mailFileSize(int bytes) => bytes < 1024
    ? '$bytes B'
    : bytes < 1024 * 1024
    ? '${(bytes / 1024).ceil()} KB'
    : '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';

/// What a student calls this kind of file, and its pigment.
({String label, RidgeHue hue}) mailFileKind(MailAttachment file) {
  final dot = file.name.lastIndexOf('.');
  final ending = dot < 0 ? '' : file.name.substring(dot + 1).toLowerCase();
  final type = file.contentType.toLowerCase();
  return switch (ending) {
    'pdf' => (label: 'PDF', hue: RidgeHue.protea),
    'doc' ||
    'docx' ||
    'odt' ||
    'rtf' ||
    'txt' => (label: ending.toUpperCase(), hue: RidgeHue.atlantic),
    'xls' ||
    'xlsx' ||
    'csv' ||
    'ods' => (label: ending.toUpperCase(), hue: RidgeHue.fynbos),
    'ppt' ||
    'pptx' ||
    'odp' => (label: ending.toUpperCase(), hue: RidgeHue.disa),
    'zip' ||
    'rar' ||
    '7z' ||
    'gz' => (label: ending.toUpperCase(), hue: RidgeHue.restio),
    _ when !file.isFile && file.downloadable => (
      label: 'MAIL',
      hue: RidgeHue.kelp,
    ),
    _ when type.startsWith('image/') => (
      label: ending.isEmpty ? 'IMAGE' : ending.toUpperCase(),
      hue: RidgeHue.kelp,
    ),
    _ when type == 'application/pdf' => (label: 'PDF', hue: RidgeHue.protea),
    _ => (
      label: ending.isEmpty || ending.length > 5
          ? 'FILE'
          : ending.toUpperCase(),
      hue: RidgeHue.erica,
    ),
  };
}

/// Whether this is a picture that already shows in the text, such as the logo
/// in a signature.
bool mailPictureInText(MailMessage message, MailAttachment file) =>
    file.isInline &&
    message.htmlBody != null &&
    (file.contentType.toLowerCase().startsWith('image/') ||
        RegExp(
          r'\.(png|jpe?g|gif|webp|bmp|avif)$',
          caseSensitive: false,
        ).hasMatch(file.name));

/// Whether a tap shows this file in Ridge. The others are saved.
bool mailFileOpens(MailAttachment file) =>
    file.isFile &&
    file.downloadable &&
    RidgeDocument.canShow(file.name, file.contentType);

/// The files that came with a message, to look at or to save.
class MailAttachments extends StatefulWidget {
  const MailAttachments({
    super.key,
    required this.files,
    required this.states,
    required this.onOpen,
  });

  final List<MailAttachment> files;
  final Map<String, MailFileState> states;
  final ValueChanged<MailAttachment> onOpen;

  @override
  State<MailAttachments> createState() => _MailAttachmentsState();
}

class _MailAttachmentsState extends State<MailAttachments> {
  static const _shown = 3;

  bool all = false;

  @override
  Widget build(BuildContext context) {
    // Never hides a single file behind a button of the same size.
    final some = !all && widget.files.length > _shown + 1;
    final busy = widget.states.containsValue(MailFileState.downloading);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RidgeResize(
          child: RidgeGroup(
            inset: 66,
            children: [
              for (final file
                  in some ? widget.files.take(_shown) : widget.files)
                _FileRow(
                  key: ValueKey(file.id),
                  file: file,
                  state: widget.states[file.id] ?? MailFileState.idle,
                  onTap: busy && !mailFileOpens(file)
                      ? null
                      : () => widget.onOpen(file),
                ),
            ],
          ),
        ),
        if (some)
          RidgeButton(
            label: 'Show all ${widget.files.length} files',
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: () => setState(() => all = true),
          ),
      ],
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    super.key,
    required this.file,
    required this.state,
    required this.onTap,
  });

  final MailAttachment file;
  final MailFileState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final kind = mailFileKind(file);
    final size = mailFileSize(file.size);
    final saves = file.downloadable && !mailFileOpens(file);
    final detail = switch (state) {
      _ when !file.downloadable => 'Opens in Outlook',
      MailFileState.idle => file.isInline ? '$size, in the message' : size,
      MailFileState.downloading => 'Downloading $size',
      MailFileState.saved => 'Saved, $size',
      MailFileState.failed => 'Didn’t save. Tap to try again.',
    };
    return MergeSemantics(
      child: Semantics(
        liveRegion: state != MailFileState.idle,
        child: RidgeRow(
          // Very large text on a phone needs the room for the name, which ends
          // in the same letters.
          leading:
              context.window.compact &&
                  MediaQuery.textScalerOf(context).scale(16) > 26
              ? null
              : _Sheet(label: kind.label, paint: c.paint(kind.hue)),
          title: file.name,
          titleLines: MediaQuery.textScalerOf(context).scale(16) > 21 ? 4 : 2,
          subtitle: detail,
          onTap: onTap,
          trailing: SizedBox(
            width: 34,
            height: 24,
            child: AnimatedSwitcher(
              duration: context.reduceMotion
                  ? Duration.zero
                  : RidgeMotion.quick,
              child: KeyedSubtree(
                key: ValueKey(state),
                child: Center(
                  child: switch (state) {
                    MailFileState.downloading => const RidgeLoader(
                      width: 34,
                      height: 14,
                    ),
                    MailFileState.saved => Icon(
                      PhosphorIconsFill.checkCircle,
                      size: 20,
                      color: c.fynbos,
                    ),
                    MailFileState.failed => Icon(
                      PhosphorIconsFill.warningCircle,
                      size: 20,
                      color: c.signal,
                    ),
                    MailFileState.idle => Icon(
                      saves
                          ? PhosphorIconsRegular.downloadSimple
                          : PhosphorIconsRegular.caretRight,
                      size: saves ? 19 : 16,
                      color: c.ink3,
                      semanticLabel: saves ? 'Save' : null,
                    ),
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small sheet of paper with its corner turned down.
class _Sheet extends StatelessWidget {
  const _Sheet({required this.label, required this.paint});

  final String label;
  final RidgePaint paint;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      painter: _SheetPainter(paint),
      child: Container(
        width: 36,
        height: 44,
        alignment: const Alignment(0, .55),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            textScaler: TextScaler.noScaling,
            style: context.type.micro.copyWith(
              color: paint.tone,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    ),
  );
}

class _SheetPainter extends CustomPainter {
  const _SheetPainter(this.paper);

  final RidgePaint paper;

  @override
  void paint(Canvas canvas, Size size) {
    const fold = 11.0, corner = Radius.circular(RidgeRadius.tag);
    final sheet = Path()
      ..moveTo(corner.x, 0)
      ..lineTo(size.width - fold, 0)
      ..lineTo(size.width, fold)
      ..lineTo(size.width, size.height - corner.y)
      ..arcToPoint(Offset(size.width - corner.x, size.height), radius: corner)
      ..lineTo(corner.x, size.height)
      ..arcToPoint(Offset(0, size.height - corner.y), radius: corner)
      ..lineTo(0, corner.y)
      ..arcToPoint(Offset(corner.x, 0), radius: corner);
    final turned = Path()
      ..moveTo(size.width - fold, 0)
      ..lineTo(size.width, fold)
      ..lineTo(size.width - fold + 3, fold)
      ..arcToPoint(
        Offset(size.width - fold, fold - 3),
        radius: const Radius.circular(RidgeSpace.xs),
      )
      ..close();
    canvas
      ..drawPath(sheet, Paint()..color = paper.wash)
      ..drawPath(turned, Paint()..color = paper.tone.withValues(alpha: .55));
  }

  @override
  bool shouldRepaint(covariant _SheetPainter old) =>
      old.paper.wash != paper.wash || old.paper.tone != paper.tone;
}

/// Holds the place of the first file while the list is on its way.
class MailAttachmentSkeleton extends StatelessWidget {
  const MailAttachmentSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const RidgeCard(
    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: RidgeSkeleton(
      child: Row(
        children: [
          SkeletonBlock(width: 36, height: 44, radius: RidgeRadius.tag),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FractionallySizedBox(
                  widthFactor: .7,
                  child: SkeletonBlock(height: 13),
                ),
                SizedBox(height: 9),
                SkeletonBlock(width: 56, height: 11),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
