import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/library/library_client.dart';
import '../../app/campus_store.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'service_pages.dart';

class LibraryRecordPage extends StatelessWidget {
  const LibraryRecordPage({
    super.key,
    required this.record,
    required this.store,
    required this.onSave,
    required this.saved,
  });

  final LibraryRecord record;
  final CampusStore store;
  final VoidCallback onSave;
  final bool saved;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return RidgePage(
      title: 'Resource details',
      children: [
        Text(record.title, style: RidgeType.display(28)),
        const SizedBox(height: 20),
        RidgeCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final key in [
                'creator',
                'contributor',
                'publisher',
                'creationdate',
                'language',
                'format',
                'subject',
                'description',
                'contents',
                'identifier',
              ])
                if (libraryText(record.display[key]).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          key == 'creationdate'
                              ? 'PUBLISHED'
                              : key.toUpperCase(),
                          style: RidgeType.mono(size: 10, color: c.kelp),
                        ),
                        const SizedBox(height: 5),
                        SelectableText(
                          libraryText(record.display[key]),
                          style: TextStyle(color: c.ink2, height: 1.5),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
        if (record.location.isNotEmpty) ...[
          const RidgeSection('Find it in the library'),
          RidgeCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final key in [
                  'mainLocation',
                  'subLocation',
                  'callNumber',
                  'availabilityStatus',
                ])
                  if (libraryText(record.location[key]).isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        libraryText(record.location[key]),
                        style: TextStyle(color: c.ink2, height: 1.5),
                      ),
                    ),
              ],
            ),
          ),
        ],
        const RidgeSection('Read & access'),
        if (record.links.isEmpty)
          const RidgeNote(
            'No direct reading link was supplied for this resource. Availability and library holdings can vary by collection.',
          ),
        for (final link in record.links)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: RidgeButton(
              label: link.label.isEmpty ? 'Open resource' : link.label,
              variant: RidgeButtonStyle.tonal,
              icon: PhosphorIconsRegular.arrowUpRight,
              onPressed: () => openServiceLink(
                context,
                store,
                link.url,
                title: record.title,
              ),
            ),
          ),
        const RidgeSection('Keep this resource'),
        RidgeButton(
          label: saved ? 'Remove from saved' : 'Save to reading list',
          onPressed: () {
            onSave();
            Navigator.pop(context);
          },
          variant: RidgeButtonStyle.tonal,
        ),
        const SizedBox(height: 12),
        RidgeButton(
          label: 'Copy citation',
          icon: PhosphorIconsRegular.copy,
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: record.citation));
            if (context.mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('Citation copied.')));
            }
          },
          variant: RidgeButtonStyle.tonal,
        ),
      ],
    );
  }
}
