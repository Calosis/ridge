import 'package:material_ui/material_ui.dart';

import '../../api/portal/student_portal.dart';
import '../../data/portal/student_models.dart';
import '../../ui/common.dart';

class AlertDetailPage extends StatefulWidget {
  const AlertDetailPage({super.key, required this.alert, required this.portal});

  final CampusAlert alert;
  final StudentPortal portal;

  @override
  State<AlertDetailPage> createState() => _AlertDetailPageState();
}

class _AlertDetailPageState extends State<AlertDetailPage> {
  late final int _openedGeneration = widget.portal.generation;
  bool markFailed = false;

  @override
  void initState() {
    super.initState();
    if (!widget.alert.read) markRead();
  }

  Future<void> markRead() async {
    try {
      await widget.portal.markAlertRead(widget.alert.code);
    } catch (_) {
      if (mounted) setState(() => markFailed = true);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.portal,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('UCT alert')),
      body:
          !widget.portal.authenticated ||
              widget.portal.generation != _openedGeneration
          ? const Center(child: Text('Sign in to read this alert.'))
          : PageBody(
              children: [
                Text(
                  widget.alert.title.isEmpty ? 'UCT alert' : widget.alert.title,
                  style: Theme.of(context).textTheme.headlineMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                if (widget.alert.date != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text(
                      '${shortDate(uctTime(widget.alert.date!))} · ${hhmm(widget.alert.date!)} SAST',
                    ),
                  ),
                if (markFailed)
                  const Notice(
                    'The alert is displayed, but it could not be marked as read. Try again from the inbox.',
                  ),
                SelectableText(
                  widget.alert.message,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 20),
                ...widget.alert.links.map(
                  (link) => OutlinedButton.icon(
                    onPressed: () => openLink(context, link.url),
                    icon: const Icon(Icons.open_in_new),
                    label: Text(link.label.isEmpty ? 'Open link' : link.label),
                  ),
                ),
                if (Uri.tryParse(widget.alert.action)?.scheme == 'https')
                  FilledButton(
                    onPressed: () => openLink(context, widget.alert.action),
                    child: const Text('Open alert link'),
                  ),
              ],
            ),
    ),
  );
}
