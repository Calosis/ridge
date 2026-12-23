import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/library/library_client.dart';
import '../../app/campus_store.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'library_account.dart';
import 'library_cover.dart';
import 'library_details.dart';
import 'library_loans.dart';
import 'service_pages.dart';
import 'service_widgets.dart';

/// One book, article or recording: can I get it, and where is it?
class LibraryRecordPage extends StatefulWidget {
  const LibraryRecordPage({
    super.key,
    required this.record,
    required this.store,
    required this.onSave,
    required this.saved,
    this.list,
    this.onCheck,
  });

  final LibraryRecord record;
  final CampusStore store;
  final VoidCallback onSave;
  final bool saved;

  /// Keeps the bookmark here and the one in the list beside it the same.
  final LibraryReadingList? list;

  /// Set when the record was saved earlier, so its availability is not known.
  /// Looks it up in the catalogue again.
  final void Function(BuildContext context)? onCheck;

  @override
  State<LibraryRecordPage> createState() => _LibraryRecordPageState();
}

class _LibraryRecordPageState extends State<LibraryRecordPage> {
  late bool _saved = widget.saved;

  bool get saved => widget.list?.contains(record) ?? _saved;

  LibraryRecord get record => widget.record;

  void toggle() {
    final saving = !saved;
    widget.onSave();
    setState(() => _saved = saving);
    showRidgeToast(
      context,
      saving ? 'Saved to your reading list' : 'Removed from your reading list',
    );
  }

  Future<void> copy(String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      showRidgeToast(context, message, icon: PhosphorIconsFill.checkCircle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final contents = libraryText(record.display['contents']);
    // Nothing is known about where a saved record is now.
    final checked = widget.onCheck == null;
    final copies = otherCopies(record);
    if (checked) {
      copies.sort((a, b) => (a.available ? 0 : 1) - (b.available ? 0 : 1));
    }
    final details = [
      for (final (key, label) in const [
        ('title', 'Full title'),
        ('contributor', 'With'),
        ('subject', 'Subjects'),
        ('language', 'Language'),
        ('format', 'Format'),
        ('identifier', 'ISBN and other numbers'),
      ])
        if (_value(key) case final value when value.isNotEmpty) (label, value),
    ];
    return RidgePage(
      title: record.mainTitle,
      longTitle: record.mainTitle.length > 48,
      subtitle: record.subtitle.isEmpty ? null : record.subtitle,
      actions: [
        ListenableBuilder(
          listenable: Listenable.merge([widget.list]),
          builder: (context, _) => SaveButton(
            saved: saved,
            label: 'Save to reading list',
            savedLabel: 'Remove from reading list',
            background: null,
            onTap: toggle,
          ),
        ),
      ],
      children: [
        const SizedBox(height: 6),
        RidgeColumns(
          flow: true,
          maxColumns: 2,
          minWidth: 280,
          children: [
            _Access(
              record: record,
              store: widget.store,
              onCheck: checked ? null : () => widget.onCheck!(context),
              onCopy: (mark) => copy(mark, 'Shelf mark copied'),
            ),
            if (copies.isNotEmpty) _OtherCopies(copies, checked: checked),
            _About(
              record,
              kind: checked || !LibraryCopy.fromJson(record.location).isEmpty,
              onCite: () => copy(record.citation, 'Citation copied'),
            ),
            if (contents.isNotEmpty || details.isNotEmpty)
              RidgeFolds([
                if (contents.isNotEmpty)
                  RidgeFold(
                    title: 'Contents',
                    child: Text(contents, style: context.type.body),
                  ),
                if (details.isNotEmpty)
                  RidgeFold(
                    title: 'Details',
                    summary: [
                      for (final (label, _) in details)
                        details.first.$1 == label ? label : label.toLowerCase(),
                    ].join(', '),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (index, (label, value)) in details.indexed)
                          LibraryFact(
                            label,
                            value,
                            last: index == details.length - 1,
                          ),
                      ],
                    ),
                  ),
              ]),
          ],
        ),
      ],
    );
  }

  // The author, publisher and year stand in the card about it.
  String _value(String key) => switch (key) {
    'title' => record.mainTitle == record.title ? '' : record.title,
    'contributor' => record.contributor,
    _ => libraryText(record.display[key]),
  };
}

/// Can I get it, where is it, and what do I do: beside its cover, so that a
/// student on the way to the shelf needs nothing else.
class _Access extends StatelessWidget {
  const _Access({
    required this.record,
    required this.store,
    required this.onCheck,
    required this.onCopy,
  });

  final LibraryRecord record;
  final CampusStore store;
  final VoidCallback? onCheck;
  final ValueChanged<String> onCopy;

  @override
  Widget build(BuildContext context) {
    final availability = LibraryAvailability.of(record);
    final copy = LibraryCopy.fromJson(record.location);
    final links = record.links;
    final lost =
        onCheck == null &&
        copy.isEmpty &&
        links.isEmpty &&
        availability.access != LibraryAccess.online;

    return RidgeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              // Large text: the answer gets the whole width, above the cover.
              final above =
                  box.maxWidth / MediaQuery.textScalerOf(context).scale(1) <
                  220;
              final status = onCheck == null ? _Status(availability) : null;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (above && status != null) ...[
                    status,
                    const SizedBox(height: 14),
                  ],
                  Row(
                    children: [
                      LibraryCover(record, width: 88),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!above && status != null) ...[
                              status,
                              if (copy.library.isNotEmpty)
                                const SizedBox(height: 10),
                            ],
                            if (copy.library.isNotEmpty)
                              Text(copy.library, style: context.type.lead),
                            if (copy.shelf.isNotEmpty)
                              Text(copy.shelf, style: context.type.meta),
                            if (copy.isEmpty && (above || status == null))
                              Text(record.kind, style: context.type.lead),
                            if (lost)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  'A librarian can help you find a copy.',
                                  style: context.type.meta,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          if (copy.callNumber.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: RidgeSpace.l),
              child: _ShelfMark(
                copy.callNumber,
                onCopy: () => onCopy(copy.callNumber),
              ),
            ),
          if (onCheck != null)
            Padding(
              padding: const EdgeInsets.only(top: RidgeSpace.l),
              child: RidgeButton(
                label: 'Check if it’s on the shelf',
                onPressed: onCheck,
                expand: true,
              ),
            ),
          for (final (index, link) in links.indexed)
            Padding(
              padding: EdgeInsets.only(
                top: index == 0 && onCheck == null ? RidgeSpace.l : 10,
              ),
              child: RidgeButton(
                label: link.label.isEmpty ? 'Read online' : link.label,
                icon: serviceLinkLeaves(link.url)
                    ? PhosphorIconsRegular.arrowUpRight
                    : PhosphorIconsRegular.bookOpenText,
                expand: true,
                variant: index == 0 && onCheck == null
                    ? RidgeButtonStyle.primary
                    : RidgeButtonStyle.tonal,
                onPressed: () => openServiceLink(
                  context,
                  store,
                  link.url,
                  title: record.mainTitle,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// What to look for on the spines, large enough to read at arm's length.
class _ShelfMark extends StatelessWidget {
  const _ShelfMark(this.mark, {required this.onCopy});

  final String mark;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return RidgePress(
      onTap: onCopy,
      depth: .985,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
        decoration: ShapeDecoration(
          color: context.isNight ? c.sunk : c.canvas,
          shape: ridgeShape(RidgeRadius.tile),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Shelf mark', style: context.type.micro),
                  const SizedBox(height: 4),
                  Text(
                    mark,
                    style: context.type.figure(25).copyWith(height: 1.15),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Icon(
              PhosphorIconsRegular.copy,
              size: 19,
              color: c.ink3,
              semanticLabel: 'Copy',
            ),
          ],
        ),
      ),
    );
  }
}

/// Where else it is. One on the shelf comes first.
class _OtherCopies extends StatelessWidget {
  const _OtherCopies(this.copies, {required this.checked});

  final List<LibraryCopy> copies;
  final bool checked;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const RidgeSection('Other copies', first: true),
      RidgeGroup(
        inset: 16,
        children: [
          for (final copy in copies)
            RidgeRow(
              title: copy.library.isEmpty ? copy.shelf : copy.library,
              subtitle: [
                if (copy.library.isNotEmpty && copy.shelf.isNotEmpty)
                  copy.shelf,
                if (copy.callNumber.isNotEmpty) copy.callNumber,
              ].join('\n'),
              trailing: !checked || copy.status.isEmpty
                  ? null
                  : copy.available
                  ? RidgeTag('On the shelf', color: context.rc.fynbos)
                  : copy.status == 'unavailable'
                  ? Text('Not on the shelf', style: context.type.meta)
                  : null,
            ),
        ],
      ),
    ],
  );
}

/// Is this the right one? Who wrote it, and what it is about.
class _About extends StatelessWidget {
  const _About(this.record, {required this.kind, required this.onCite});

  final LibraryRecord record;

  /// Says what it is. Without a place to find it, the first card does that.
  final bool kind;
  final VoidCallback onCite;

  @override
  Widget build(BuildContext context) {
    final description = libraryText(record.display['description']);
    final published = [
      record.publisher,
      record.date,
    ].where((s) => s.isNotEmpty).join(', ');
    return RidgeCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (record.author.isNotEmpty)
                      Text(record.author, style: context.type.lead),
                    if (published.isNotEmpty)
                      Text(published, style: context.type.meta),
                  ],
                ),
              ),
              if (kind) ...[
                const SizedBox(width: RidgeSpace.m),
                RidgeTag(record.kind),
              ],
            ],
          ),
          if (description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: _Passage(description),
            ),
          const SizedBox(height: 10),
          Divider(color: context.rc.line.withValues(alpha: .7)),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RidgeButton(
              label: 'Copy citation',
              icon: PhosphorIconsRegular.quotes,
              variant: RidgeButtonStyle.quiet,
              small: true,
              onPressed: onCite,
            ),
          ),
        ],
      ),
    );
  }
}

/// The colour and the mark for whether it can be had.
(Color, IconData) availabilityLook(BuildContext context, LibraryAccess access) {
  final c = context.rc;
  return switch (access) {
    LibraryAccess.shelf => (c.fynbos, PhosphorIconsFill.checkCircle),
    LibraryAccess.online => (c.link, PhosphorIconsFill.globeSimple),
    LibraryAccess.unavailable => (c.ink2, PhosphorIconsFill.clock),
    LibraryAccess.unknown => (c.ink2, PhosphorIconsRegular.question),
  };
}

class _Status extends StatelessWidget {
  const _Status(this.availability);

  final LibraryAvailability availability;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = availabilityLook(context, availability.access);
    return Row(
      children: [
        Icon(icon, size: inlineIcon(context, 22), color: color),
        const SizedBox(width: 9),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              availability.label,
              style: context.type.heading.copyWith(color: color),
            ),
          ),
        ),
      ],
    );
  }
}

/// Long catalogue text, folded to a few lines until asked for.
class _Passage extends StatefulWidget {
  const _Passage(this.text);

  final String text;

  @override
  State<_Passage> createState() => _PassageState();
}

class _PassageState extends State<_Passage> {
  static const _lines = 4;
  bool open = false;

  @override
  Widget build(BuildContext context) {
    final style = context.type.body;
    return LayoutBuilder(
      builder: (context, box) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: _lines,
        )..layout(maxWidth: box.maxWidth);
        final long = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RidgeResize(
              curve: RidgeMotion.enter,
              child: SizedBox(
                width: double.infinity,
                child: Text(
                  widget.text,
                  maxLines: open ? null : _lines,
                  overflow: open ? null : TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            ),
            if (long)
              RidgeButton(
                label: open ? 'Show less' : 'Read more',
                variant: RidgeButtonStyle.quiet,
                small: true,
                onPressed: () => setState(() => open = !open),
              ),
          ],
        );
      },
    );
  }
}
