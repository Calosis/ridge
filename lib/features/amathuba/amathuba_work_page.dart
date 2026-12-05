import 'package:material_ui/material_ui.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/amathuba/learning_api.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../services/uct_web_page.dart';
import 'learning_content.dart';

/// The complete activity list is a destination within the learning overview.
class AmathubaWorkPage extends StatefulWidget {
  const AmathubaWorkPage({
    super.key,
    required this.client,
    this.initialItems,
    this.pendingItems,
    this.initialFilter = AmathubaWorkFilter.toDo,
  });

  final AmathubaClient client;
  final List<AmathubaActivity>? initialItems;
  final Future<List<AmathubaActivity>>? pendingItems;
  final AmathubaWorkFilter initialFilter;

  @override
  State<AmathubaWorkPage> createState() => _WorkState();
}

class _WorkState extends State<AmathubaWorkPage> {
  late List<AmathubaActivity>? items = widget.initialItems;
  late bool showingSnapshot =
      widget.initialItems != null && widget.pendingItems != null;
  late AmathubaWorkFilter filter = widget.initialFilter;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    if (items == null || widget.pendingItems != null) {
      refresh(pending: widget.pendingItems);
    }
  }

  Future<void> refresh({Future<List<AmathubaActivity>>? pending}) async {
    if (busy) return;

    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await (pending ?? widget.client.activities());
      if (mounted) {
        setState(() {
          items = result;
          showingSnapshot = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = learningError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = filterAmathubaWork(items ?? [], filter, DateTime.now());
    return Scaffold(
      appBar: AppBar(
        title: const Text('Upcoming work'),
        actions: [
          IconButton(
            tooltip: 'Refresh work',
            onPressed: busy ? null : refresh,
            icon: const Icon(Icons.sync),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Activities across your courses. Past 14 and next 28 days. Completion here is separate from an assignment submission receipt.',
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in AmathubaWorkFilter.values)
                  ChoiceChip(
                    label: Text(switch (option) {
                      AmathubaWorkFilter.toDo => 'To do',
                      AmathubaWorkFilter.dueSoon => 'Due in 7 days',
                      AmathubaWorkFilter.overdue => 'Overdue',
                      AmathubaWorkFilter.completed => 'Completed',
                    }),
                    selected: filter == option,
                    selectedColor: context.rc.primary,
                    labelStyle: TextStyle(
                      color: filter == option
                          ? context.rc.onPrimary
                          : context.rc.ink,
                    ),
                    checkmarkColor: context.rc.onPrimary,
                    onSelected: (_) => setState(() => filter = option),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (error != null) ...[
              Text(error!),
              TextButton(
                onPressed: busy ? null : refresh,
                child: const Text('Retry'),
              ),
            ],
            if (busy) const Center(child: RidgeLoader()),
            if (showingSnapshot)
              const Text('Showing the learning snapshot from the overview.'),
            if (items != null && visible.isEmpty && !showingSnapshot)
              const RidgeEmpty(
                title: 'Nothing here',
                message:
                    'No activities match this filter in the synced date range.',
              ),
            for (final item in visible)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: LearningCard(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      item.completed
                          ? Icons.task_alt
                          : Icons.assignment_outlined,
                    ),
                    title: Text(item.title),
                    subtitle: Text(
                      '${item.course}\n${item.due == null ? 'No due date' : '${MaterialLocalizations.of(context).formatMediumDate(uctTime(item.due!))}, ${uctTime(item.due!).year} · ${TimeOfDay.fromDateTime(uctTime(item.due!)).format(context)}'}',
                    ),
                    onTap:
                        Uri.tryParse(item.url ?? '')?.scheme == 'https' &&
                            Uri.tryParse(item.url ?? '')?.host ==
                                'amathuba.uct.ac.za'
                        ? () => ridgePush(
                            context,
                            UctWebPage(title: item.title, url: item.url!),
                          )
                        : null,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
