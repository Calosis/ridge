import 'package:material_ui/material_ui.dart';

import '../../ui/common.dart';

Future<void> showLibrarySearch(BuildContext context) async {
  final controller = TextEditingController();
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Find it in the library'),
      content: SizedBox(
        width: 450,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Search books, articles and more in UCT’s Primo catalogue.',
            ),
            const SizedBox(height: 20),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Title, author or subject',
                prefixIcon: Icon(Icons.search),
              ),
              onSubmitted: (_) =>
                  _searchLibrary(dialogContext, controller.text),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => _searchLibrary(dialogContext, controller.text),
          child: const Text('Search Primo ↗'),
        ),
      ],
    ),
  );
  // The closing route animates after showDialog resolves.
  await Future<void>.delayed(const Duration(milliseconds: 300));
  controller.dispose();
}

void _searchLibrary(BuildContext context, String query) {
  final uri = Uri.https('uct.primo.exlibrisgroup.com', '/discovery/search', {
    'vid': '27UCT_INST:27UCT',
    'lang': 'en',
    if (query.trim().isNotEmpty) 'query': 'any,contains,${query.trim()}',
  });
  openLink(context, uri.toString());
}
