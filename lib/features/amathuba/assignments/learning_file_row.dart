import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../../../core/campus_clock.dart';
import '../../../data/documents/ridge_document.dart';
import '../../../data/mail/mail_download.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/campus_landscape.dart';
import '../../../ui/ridge_components.dart';
import '../files_saved.dart';
import '../reading/open_course_file.dart';

/// "PDF · 1.2 MB". Leaves out what Amathuba did not say.
String learningFileFacts(LearningFile file) {
  final size = file.size;
  return [
    _extension(file.name)?.toUpperCase() ?? 'File',
    if (size != null)
      size < 1024
          ? '$size B'
          : size < 1024 * 1024
          ? '${(size / 1024).round()} KB'
          : '${(size / (1024 * 1024)).toStringAsFixed(1)} MB',
  ].join(' · ');
}

String? _extension(String name) =>
    RegExp(r'\.([A-Za-z0-9]{1,5})$').firstMatch(name)?.group(1)?.toLowerCase();

/// The icon and colour of a kind of file, from its name.
(IconData, RidgeHue) learningFileLook(String name) => switch (_extension(
  name,
)) {
  'pdf' => (PhosphorIconsDuotone.filePdf, RidgeHue.disa),
  'doc' ||
  'docx' ||
  'odt' ||
  'rtf' => (PhosphorIconsDuotone.fileDoc, RidgeHue.atlantic),
  'xls' ||
  'xlsx' ||
  'csv' ||
  'ods' => (PhosphorIconsDuotone.fileXls, RidgeHue.fynbos),
  'ppt' || 'pptx' || 'odp' => (PhosphorIconsDuotone.filePpt, RidgeHue.protea),
  'zip' ||
  'rar' ||
  '7z' ||
  'gz' ||
  'tar' => (PhosphorIconsDuotone.fileZip, RidgeHue.restio),
  'png' ||
  'jpg' ||
  'jpeg' ||
  'gif' ||
  'webp' ||
  'heic' => (PhosphorIconsDuotone.fileImage, RidgeHue.kelp),
  'java' ||
  'py' ||
  'c' ||
  'h' ||
  'cpp' ||
  'cs' ||
  'js' ||
  'ts' ||
  'm' ||
  'r' ||
  'sql' ||
  'json' ||
  'ipynb' ||
  'html' => (PhosphorIconsDuotone.fileCode, RidgeHue.erica),
  'mp4' ||
  'mov' ||
  'm4v' ||
  'mkv' ||
  'webm' ||
  'avi' => (PhosphorIconsDuotone.playCircle, RidgeHue.disa),
  'mp3' || 'm4a' || 'wav' => (PhosphorIconsDuotone.playCircle, RidgeHue.erica),
  'txt' || 'md' => (PhosphorIconsDuotone.fileText, RidgeHue.atlantic),
  _ => (PhosphorIconsDuotone.file, RidgeHue.kelp),
};

/// "Saved today", "Saved 12 Oct". Nobody knows whether it is still there.
String _savedWords(DateTime day, DateTime now) {
  final today =
      (day.year, day.month, day.day) == (now.year, now.month, now.day);
  if (today) return 'Saved today';
  final month = campusMonths[day.month - 1].substring(0, 3);
  return 'Saved ${day.day} $month${day.year == now.year ? '' : ' ${day.year}'}';
}

enum _Download { idle, busy, saved, failed }

/// A file from Amathuba. A picture or a PDF opens in Ridge, where it can be
/// saved. Any other kind goes to the system's save dialog, and the row itself
/// says how that went.
class LearningFileRow extends StatefulWidget {
  const LearningFileRow({
    super.key,
    required this.file,
    required this.client,
    required this.path,
    this.shelf = FileShelf.assignments,
  });

  final LearningFile file;
  final AmathubaClient client;
  final Future<String> Function() path;
  final FileShelf shelf;

  @override
  State<LearningFileRow> createState() => _LearningFileRowState();
}

class _LearningFileRowState extends State<LearningFileRow> {
  _Download state = _Download.idle;
  String? message;

  /// On campus, when this row was last drawn.
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    FilesSaved.instance.load();
  }

  void _remember(String? student) => unawaited(
    FilesSaved.instance.add(
      widget.shelf,
      widget.file.id,
      _now,
      student: student,
    ),
  );

  bool get opens => RidgeDocument.canShow(widget.file.name);

  void open() {
    final LearningFileRow(:file, :client, :path) = widget;
    final student = FilesSaved.instance.student;
    unawaited(
      openCourseFile(
        context,
        client: client,
        title: file.name,
        onSaved: () => _remember(student),
        load: () async {
          final it = await client.downloadLearningFile(await path());
          return RidgeDocument(
            bytes: it.bytes,
            name: file.name,
            contentType: it.contentType,
          );
        },
      ),
    );
  }

  Future<void> download() async {
    if (state == _Download.busy) return;

    setState(() {
      state = _Download.busy;
      message = null;
    });
    final student = FilesSaved.instance.student;
    var next = _Download.idle;
    String? note;
    try {
      final file = await widget.client.downloadLearningFile(
        await widget.path(),
      );
      if (!mounted) return;
      final saved = await saveMailAttachment(
        widget.file.name,
        file.contentType,
        file.bytes,
      );
      next = saved ? _Download.saved : _Download.idle;
      note = saved ? 'Saved' : 'Download cancelled';
      if (saved) _remember(student);
    } catch (error) {
      next = _Download.failed;
      note =
          '${undoneWords('Not downloaded', error, who: 'Amathuba')} Tap to try again.';
    }
    if (mounted) {
      setState(() {
        state = next;
        message = note;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    _now = ClockScope.now(context);
    return ListenableBuilder(
      listenable: FilesSaved.instance,
      builder: (context, _) =>
          _row(context, FilesSaved.instance.day(widget.shelf, widget.file.id)),
    );
  }

  Widget _row(BuildContext context, DateTime? day) {
    final c = context.rc;
    final (icon, hue) = learningFileLook(widget.file.name);
    final facts = [
      learningFileFacts(widget.file),
      if (day != null && state != _Download.busy) _savedWords(day, _now),
    ].join(' · ');
    return MergeSemantics(
      child: Semantics(
        liveRegion: message != null,
        child: RidgeRow(
          title: widget.file.name,
          subtitle: switch (state) {
            _Download.busy => 'Downloading · $facts',
            _Download.failed => message,
            _Download.saved when day != null => facts,
            _ => message == null ? facts : '$message · $facts',
          },
          subtitleLines: 5,
          titleLines: 3,
          leading: RidgeGlyph(icon, color: c.paint(hue).tone),
          onTap: opens
              ? open
              : state == _Download.busy
              ? null
              : download,
          trailing: SizedBox(
            width: 36,
            height: 24,
            child: AnimatedSwitcher(
              duration: RidgeMotion.standard,
              child: KeyedSubtree(
                key: ValueKey(state),
                child: switch (state) {
                  _Download.busy => RidgeLoader(
                    width: 36,
                    height: 14,
                    color: c.link,
                  ),
                  _Download.saved => Icon(
                    PhosphorIconsFill.checkCircle,
                    size: 21,
                    color: c.fynbos,
                  ),
                  _Download.failed => Icon(
                    PhosphorIconsFill.warningCircle,
                    size: 21,
                    color: c.signal,
                  ),
                  _Download.idle => Icon(
                    opens
                        ? PhosphorIconsRegular.caretRight
                        : PhosphorIconsRegular.downloadSimple,
                    size: opens ? 17 : 21,
                    color: c.ink2,
                  ),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
