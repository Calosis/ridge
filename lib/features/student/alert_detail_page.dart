import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/documents/public_documents.dart';
import '../../api/portal/student_portal.dart';
import '../../core/campus_clock.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../notices/notice_look.dart';
import '../notices/ridge_notice.dart';

/// One notice, read in full. Opening it marks it as read at UCT.
class AlertDetailPage extends StatefulWidget {
  const AlertDetailPage({
    super.key,
    required this.alert,
    required this.portal,
    this.onChanged,
  });

  final CampusAlert alert;
  final StudentPortal portal;

  /// Runs once UCT has recorded this notice as read, or deleted it.
  final VoidCallback? onChanged;

  @override
  State<AlertDetailPage> createState() => _AlertDetailPageState();
}

class _AlertDetailPageState extends State<AlertDetailPage> {
  late final int _openedGeneration = widget.portal.generation;
  bool markFailed = false;
  bool deleting = false;

  CampusAlert get alert => widget.alert;

  /// A notice belongs to the session that opened it.
  bool get current =>
      widget.portal.authenticated &&
      widget.portal.generation == _openedGeneration;

  @override
  void initState() {
    super.initState();
    if (!alert.read) markRead();
  }

  Future<void> markRead() async {
    try {
      await widget.portal.markAlertRead(alert.code);
      if (mounted) widget.onChanged?.call();
    } catch (_) {
      if (mounted) setState(() => markFailed = true);
    }
  }

  Future<void> delete() async {
    if (!await confirmDeleteNotice(context) || !mounted || !current) return;

    setState(() => deleting = true);
    try {
      await widget.portal.deleteAlert(alert.code);
      if (!mounted) return;
      RidgeListDetail.close(context);
      widget.onChanged?.call();
    } catch (error) {
      if (mounted) {
        setState(() => deleting = false);
        showRidgeToast(context, undoneWords('Not deleted', error));
      }
    }
  }

  /// The text without what the page shows as something else: a first line that
  /// repeats the title, and a file on a line of its own.
  late final String _text = () {
    final files = {
      for (final link in alert.links)
        if (_Attached.of(link.label, link.url)?.isFile ?? false)
          link.label.trim(),
    };
    final lines = alert.message.split('\n');
    if (lines.length > 1 && _same(lines.first, alert.title)) lines.removeAt(0);
    return lines
        .where((line) => !files.contains(line.trim()))
        .join('\n')
        .trim();
  }();

  static bool _same(String a, String b) {
    String words(String text) =>
        text.toLowerCase().replaceAll(RegExp(r'[\s.:!]+'), ' ').trim();
    return words(a) == words(b);
  }

  /// Where the notice itself leads.
  String? get _action =>
      Uri.tryParse(alert.action)?.scheme == 'https' ? alert.action : null;

  /// Files, and links whose words are not in the text, each once. The others
  /// are where UCT put them, in the text.
  List<_Attached> get _attached {
    final placed = {
      for (final block in proseBlocks(_text, links: alert.links))
        for (final span in block.spans) ?span.link,
    };
    final seen = {?_action};
    return [
      for (final link in alert.links)
        if (_Attached.of(link.label, link.url) case final item?)
          if ((item.isFile || !placed.contains(item.link)) &&
              seen.add(link.url))
            item,
    ];
  }

  String _actionLabel(String url) {
    final label = alert.links
        .where((link) => link.url == url && link.label.isNotEmpty)
        // A bare address is no better than the site's name.
        .where((link) => !link.label.startsWith('http'))
        .firstOrNull
        ?.label;
    return _sentence(
      label ?? 'Open ${Uri.parse(url).host.replaceFirst('www.', '')}',
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.portal,
    builder: (context, _) {
      if (!current) {
        // Neither the title nor the text may outlive the session.
        return const RidgePage(
          title: 'Notice',
          children: [
            RidgeEmpty(
              title: 'This notice is closed',
              message: 'Your UCT sign-in changed. Open it again from Notices.',
            ),
          ],
        );
      }
      final date = alert.date;
      return RidgePage(
        title: alertTitle(alert),
        longTitle: true,
        paint: uctPagePaint(context),
        seed: 'uct',
        header: RidgeByline(
          name: 'UCT',
          detail: date == null
              ? null
              : '${noticeDay(date, ClockScope.now(context))}, ${hhmm(date)}',
          icon: uctNoticeIcon,
        ),
        actions: [
          RidgeRoundButton(
            icon: PhosphorIconsRegular.trash,
            label: 'Delete notice',
            color: Colors.white,
            background: Colors.white.withValues(alpha: .16),
            onTap: deleting ? null : delete,
          ),
        ],
        children: [
          if (markFailed)
            const Padding(
              padding: EdgeInsets.only(top: RidgeSpace.s, bottom: RidgeSpace.l),
              child: RidgeNote(
                'UCT couldn’t mark this as read, so it stays new in your list.',
              ),
            ),
          const SizedBox(height: RidgeSpace.s),
          if (_text.isEmpty)
            const RidgeNote('UCT sent this notice without any text.')
          else
            RidgeReading(
              folds: false,
              child: RidgeProse.structured(_text, links: alert.links),
            ),
          if (_attached case final attached when attached.isNotEmpty) ...[
            const SizedBox(height: RidgeSpace.m),
            RidgeGroup(
              children: [
                for (final item in attached)
                  RidgeRow(
                    title: item.title,
                    subtitle: item.from,
                    icon: item.icon,
                    color: context.rc.link,
                    external: linkLeaves(item.link),
                    onTap: () =>
                        openLink(context, '${item.link}', title: item.title),
                  ),
              ],
            ),
          ],
          if (_action case final url?) ...[
            const SizedBox(height: RidgeSpace.l),
            RidgeButton(
              label: _actionLabel(url),
              icon: linkLeaves(Uri.parse(url))
                  ? PhosphorIconsRegular.arrowUpRight
                  : PublicDocuments.has(Uri.parse(url))
                  ? PhosphorIconsRegular.fileText
                  : PhosphorIconsRegular.globeSimple,
              expand: true,
              onPressed: () => openLink(context, url),
            ),
          ],
        ],
      );
    },
  );
}

/// Links are cut from the middle of sentences. A row or a button starts its
/// own.
String _sentence(String text) =>
    text.characters.first.toUpperCase() + text.characters.skip(1).string;

/// A file or a page that comes with a notice.
class _Attached {
  const _Attached(this.title, this.link, this.kind);

  /// Null when the address cannot be opened.
  static _Attached? of(String label, String url) {
    final link = Uri.tryParse(url);
    if (link == null || link.scheme != 'https') return null;

    final file = link.pathSegments.where((part) => part.isNotEmpty).lastOrNull;
    final kind = _kinds[file?.split('.').last.toLowerCase()];
    final words = label.trim().replaceAll(RegExp(r'\s+'), ' ');
    return _Attached(
      words.isNotEmpty && !words.startsWith('http')
          ? _sentence(words)
          : kind != null
          ? file!
          : shortAddress(url),
      link,
      kind,
    );
  }

  static const _kinds = {
    'pdf': ('PDF', PhosphorIconsDuotone.filePdf),
    'doc': ('Word document', PhosphorIconsDuotone.fileDoc),
    'docx': ('Word document', PhosphorIconsDuotone.fileDoc),
    'xls': ('Spreadsheet', PhosphorIconsDuotone.fileXls),
    'xlsx': ('Spreadsheet', PhosphorIconsDuotone.fileXls),
    'csv': ('Spreadsheet', PhosphorIconsDuotone.fileCsv),
    'ppt': ('Slides', PhosphorIconsDuotone.filePpt),
    'pptx': ('Slides', PhosphorIconsDuotone.filePpt),
    'zip': ('Zip file', PhosphorIconsDuotone.fileZip),
    'ics': ('Calendar file', PhosphorIconsDuotone.calendarPlus),
    'jpg': ('Picture', PhosphorIconsDuotone.fileImage),
    'jpeg': ('Picture', PhosphorIconsDuotone.fileImage),
    'png': ('Picture', PhosphorIconsDuotone.fileImage),
  };

  final String title;
  final Uri link;
  final (String, IconData)? kind;

  bool get isFile => kind != null;
  IconData get icon => kind?.$2 ?? PhosphorIconsDuotone.link;

  /// "PDF from uct.ac.za".
  String get from {
    final host = link.host.replaceFirst('www.', '');
    return kind == null ? host : '${kind!.$1} from $host';
  }
}

Future<bool> confirmDeleteNotice(BuildContext context) => showRidgeConfirm(
  context,
  title: 'Delete this notice?',
  message: 'This removes it from your UCT inbox for good.',
  confirm: 'Delete notice',
  danger: true,
);
