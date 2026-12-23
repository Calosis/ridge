import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/live/live.dart';
import '../../data/practical/guide_article.dart';
import '../../data/practical/guide_shapes.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'guide_steps.dart';
import 'guide_text.dart';

/// The parts of a page one under the other, for a card or an open fold. Draws
/// no surface of its own and leaves no space at the end.
class GuideShapes extends StatelessWidget {
  const GuideShapes(
    this.shapes, {
    super.key,
    required this.store,
    required this.paint,
    this.progress,
    this.name = '',
  });

  final List<GuideShape> shapes;
  final CampusStore store;
  final RidgePaint paint;
  final GuideProgress? progress;

  /// Tells the steps in here from others on the same page.
  final String name;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, shape) in shapes.indexed) ...[
        if (index > 0) SizedBox(height: _gap(shapes[index - 1], shape)),
        _view(shape),
      ],
    ],
  );

  static double _gap(GuideShape before, GuideShape shape) =>
      switch ((before, shape)) {
        (HeadingShape(), _) => RidgeSpace.xs,
        (_, HeadingShape()) => RidgeSpace.xl,
        (TextShape(introduces: true), _) => RidgeSpace.s,
        _ => RidgeSpace.m,
      };

  Widget _view(GuideShape shape) => switch (shape) {
    HeadingShape(:final text) => _SmallHeading(text),
    TextShape(introduces: true, :final spans) => _Quiet(spans, store: store),
    TextShape(aside: true, :final spans) => _Quiet(spans, store: store),
    TextShape(:final spans) => _Paragraph(spans, store: store),
    NoticeShape() => GuideNotice(shape, store: store),
    StepsShape(:final list) => GuideSteps(
      list,
      store: store,
      paint: paint,
      progress: progress,
      name: name,
    ),
    CasesShape(:final cases) => _Ruled([
      for (final item in cases) GuideCaseRow(item, store: store, paint: paint),
    ]),
    WaysShape(:final ways) => _Ruled(indent: 34, [
      for (final way in ways) GuideWayRow(way, store: store),
    ]),
    CountsShape(:final counts) => _Counts(counts),
    PlacesShape(:final places) => _Places(places),
    NamesShape(:final names) => _Names(names),
    PairsShape(:final pairs) => _Ruled([
      for (final pair in pairs) _Pair(pair.label, pair.value, store: store),
    ]),
    PointsShape(:final items, :final numbered) => _Points(
      items,
      numbered: numbered,
      store: store,
    ),
    TableShape(:final rows) => _Table(rows),
    PricesShape(:final boards) => _Prices(boards),
  };
}

/// Rows of one kind with a hairline between them.
class _Ruled extends StatelessWidget {
  const _Ruled(this.rows, {this.indent = 0});

  final List<Widget> rows;
  final double indent;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, row) in rows.indexed) ...[
        if (index > 0)
          Divider(indent: indent, color: context.rc.line.withValues(alpha: .7)),
        row,
      ],
    ],
  );
}

class _SmallHeading extends StatelessWidget {
  const _SmallHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, child: Text(text, style: context.type.lead));
}

/// Introduces something, or stands beside it.
class _Quiet extends StatelessWidget {
  const _Quiet(this.spans, {required this.store});

  final List<LiveSpan> spans;
  final CampusStore store;

  @override
  Widget build(BuildContext context) =>
      GuideText(spans, store: store, style: context.type.meta);
}

/// Running text. A long paragraph gets a breath where a sentence ends.
class _Paragraph extends StatelessWidget {
  const _Paragraph(this.spans, {required this.store});

  final List<LiveSpan> spans;
  final CampusStore store;

  @override
  Widget build(BuildContext context) {
    final parts = <List<LiveSpan>>[];
    var rest = spans;
    while (rest.isNotEmpty) {
      final (part, more) = beginningOf(rest, length: 170);
      parts.add(part);
      rest = more;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, part) in parts.indexed)
          Padding(
            padding: EdgeInsets.only(top: index == 0 ? 0 : 10),
            child: GuideText(part, store: store),
          ),
      ],
    );
  }
}

/// What the page itself sets apart. What binds a student is always in view,
/// the rest of a long one on request.
class GuideNotice extends StatefulWidget {
  const GuideNotice(this.notice, {super.key, required this.store});

  final NoticeShape notice;
  final CampusStore store;

  @override
  State<GuideNotice> createState() => _GuideNoticeState();
}

class _GuideNoticeState extends State<GuideNotice> {
  var _all = false;

  @override
  Widget build(BuildContext context) {
    final NoticeShape(:title, :spans) = widget.notice;
    final (beginning, rest) = beginningOf(spans, always: isBinding);
    final paint = context.rc.paint(RidgeHue.restio);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: paint.wash,
        shape: ridgeShape(RidgeRadius.control),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                PhosphorIconsFill.megaphoneSimple,
                size: 18,
                color: paint.tone,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(title, style: context.type.label),
                    ),
                  if (spans.isNotEmpty)
                    RidgeResize(
                      child: GuideText(
                        _all ? spans : beginning,
                        store: widget.store,
                        style: context.type.meta.copyWith(
                          color: context.rc.ink,
                        ),
                      ),
                    ),
                  if (rest.isNotEmpty)
                    RidgeButton(
                      label: _all ? 'Show less' : 'Read more',
                      variant: RidgeButtonStyle.quiet,
                      small: true,
                      onPressed: () => setState(() => _all = !_all),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One case: its name, what it costs, and what UCT says about it. Of a long
/// one the first sentence, and the others at a tap.
class GuideCaseRow extends StatefulWidget {
  const GuideCaseRow(
    this.item, {
    super.key,
    required this.store,
    required this.paint,
  });

  final GuideCase item;
  final CampusStore store;
  final RidgePaint paint;

  @override
  State<GuideCaseRow> createState() => _GuideCaseRowState();
}

class _GuideCaseRowState extends State<GuideCaseRow> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final GuideCase(:name, :spans, :ways, :more, :cost, :free) = widget.item;
    final (beginning, rest) = beginningOf(spans, length: 120);
    final folds = rest.isNotEmpty;
    final head = Row(
      children: [
        Expanded(child: Text(name, style: context.type.label)),
        if (cost != null || free) ...[
          const SizedBox(width: RidgeSpace.m),
          Text(cost ?? 'Free', style: context.type.figure(20)),
        ],
        if (folds) ...[
          const SizedBox(width: RidgeSpace.m),
          AnimatedRotation(
            turns: _open ? .5 : 0,
            duration: context.reduceMotion
                ? Duration.zero
                : RidgeMotion.standard,
            curve: RidgeMotion.curve,
            child: Icon(
              PhosphorIconsRegular.caretDown,
              size: 16,
              color: c.ink3,
            ),
          ),
        ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (folds)
          Semantics(
            container: true,
            expanded: _open,
            child: RidgePress(
              depth: .985,
              onTap: () => setState(() => _open = !_open),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: head,
                ),
              ),
            ),
          )
        else
          Padding(padding: const EdgeInsets.only(top: 14), child: head),
        Padding(
          padding: EdgeInsets.only(top: folds ? 0 : 4, bottom: 14),
          child: RidgeResize(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (spans.isNotEmpty)
                  GuideText(
                    beginning,
                    store: widget.store,
                    style: context.type.meta,
                  ),
                if (_open)
                  for (final sentence in sentenceSpans(rest))
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: GuideText(
                        sentence,
                        store: widget.store,
                        style: context.type.meta,
                      ),
                    ),
                if (more.isNotEmpty) ...[
                  const SizedBox(height: RidgeSpace.s),
                  GuideShapes(more, store: widget.store, paint: widget.paint),
                ],
                for (final way in ways) GuideWayRow(way, store: widget.store),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A link, a number or an address as a row to tap.
class GuideWayRow extends StatelessWidget {
  const GuideWayRow(this.way, {super.key, required this.store});

  final GuideWay way;
  final CampusStore store;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final GuideWay(:label, :link, :note, :spans) = way;
    if (link == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: GuideText(spans ?? [LiveSpan(label)], store: store),
      );
    }
    final (icon, opens) = switch (link.scheme) {
      'tel' => (PhosphorIconsRegular.phone, false),
      'mailto' => (PhosphorIconsRegular.envelopeSimple, false),
      _ when GuideLink.leadsToFile(link) => (
        PhosphorIconsRegular.filePdf,
        true,
      ),
      _ => (PhosphorIconsRegular.link, true),
    };
    return RidgePress(
      depth: .985,
      onTap: () => openGuideLink(context, store, link, title: label),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            children: [
              Icon(icon, size: 20, color: c.link),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: context.type.label.copyWith(color: c.link),
                    ),
                    if (note.isNotEmpty) Text(note, style: context.type.meta),
                  ],
                ),
              ),
              if (opens) ...[
                const SizedBox(width: RidgeSpace.m),
                Icon(
                  guideLinkLeaves(link)
                      ? PhosphorIconsRegular.arrowUpRight
                      : PhosphorIconsRegular.caretRight,
                  size: 16,
                  color: c.ink3,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Counts extends StatelessWidget {
  const _Counts(this.counts);

  final List<({String count, String what})> counts;

  @override
  Widget build(BuildContext context) => RidgeColumns(
    minWidth: 132,
    gap: RidgeSpace.s,
    stretch: false,
    children: [
      for (final (:count, :what) in counts)
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: RidgeSpace.xs),
            child: Row(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 28),
                  child: Text(count, style: context.type.figure(22)),
                ),
                const SizedBox(width: RidgeSpace.s),
                Expanded(child: Text(what, style: context.type.meta)),
              ],
            ),
          ),
        ),
    ],
  );
}

/// A building, and every room in it on one line instead of one each.
class _Places extends StatelessWidget {
  const _Places(this.places);

  final List<({String name, List<String> rooms})> places;

  @override
  Widget build(BuildContext context) => _Ruled([
    for (final (:name, :rooms) in places)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(name, style: context.type.label),
            if (rooms.isNotEmpty)
              Text(rooms.join(' · '), style: context.type.meta),
          ],
        ),
      ),
  ]);
}

/// A few names run on in a line. Many stand under each other, to run a finger
/// down.
class _Names extends StatelessWidget {
  const _Names(this.names);

  final List<String> names;

  @override
  Widget build(BuildContext context) {
    final style = context.type.meta.copyWith(color: context.rc.ink);
    if (names.join().length <= 130) {
      return Text(
        names.join(' · '),
        semanticsLabel: names.join(', '),
        style: style,
      );
    }
    return RidgeColumns(
      minWidth: 260,
      maxColumns: 2,
      runGap: RidgeSpace.xs + 2,
      stretch: false,
      children: [for (final name in names) Text(name, style: style)],
    );
  }
}

class _Pair extends StatelessWidget {
  const _Pair(this.label, this.value, {required this.store});

  final String label;
  final List<LiveSpan> value;
  final CampusStore store;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: context.type.meta),
        GuideText(
          value,
          store: store,
          style: context.type.meta.copyWith(color: context.rc.ink),
        ),
      ],
    ),
  );
}

/// A list as it stands: the sentence that says it, and quieter what explains
/// it. A long one starts with a few and opens on request.
class _Points extends StatefulWidget {
  const _Points(this.items, {required this.numbered, required this.store});

  final List<LiveItem> items;
  final bool numbered;
  final CampusStore store;

  @override
  State<_Points> createState() => _PointsState();
}

class _PointsState extends State<_Points> {
  static const _few = 5;
  var _all = false;

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    // Two or three more lines are no reason for a button.
    final all = _all || items.length <= _few + 2;
    return RidgeResize(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GuidePoints(
            all ? items : items.take(_few),
            numbered: widget.numbered,
            store: widget.store,
          ),
          if (!all)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: RidgeButton(
                label: 'Show all ${items.length}',
                variant: RidgeButtonStyle.quiet,
                small: true,
                onPressed: () => setState(() => _all = true),
              ),
            ),
        ],
      ),
    );
  }
}

/// The items of a list with everything nested in them.
class GuidePoints extends StatelessWidget {
  const GuidePoints(
    this.items, {
    super.key,
    this.numbered = false,
    required this.store,
  });

  final Iterable<LiveItem> items;
  final bool numbered;
  final CampusStore store;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, item) in items.indexed)
        Padding(
          padding: EdgeInsets.only(top: index == 0 ? 0 : 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (numbered)
                Padding(
                  padding: const EdgeInsets.only(right: RidgeSpace.s),
                  child: Text(
                    '${index + 1}.',
                    style: context.type.body.copyWith(color: context.rc.ink3),
                  ),
                )
              else
                const _Dot(),
              Expanded(child: _Point(item, store: store)),
            ],
          ),
        ),
    ],
  );
}

class _Dot extends StatelessWidget {
  const _Dot();

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      // Halfway up the first line, at any text size.
      top: MediaQuery.textScalerOf(context).scale(22.5) / 2 - 3,
      right: 12,
    ),
    child: Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(color: context.rc.ink3, shape: BoxShape.circle),
    ),
  );
}

class _Point extends StatelessWidget {
  const _Point(this.item, {required this.store});

  final LiveItem item;
  final CampusStore store;

  @override
  Widget build(BuildContext context) {
    final sentences = sentenceSpans(item.spans);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, sentence) in sentences.indexed)
          GuideText(
            sentence,
            store: store,
            style: index == 0 ? null : context.type.meta,
          ),
        if (item.nested case final nested?)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: GuideShapes(
              [shapeOfList(nested, inside: true)],
              store: store,
              paint: context.rc.paint(RidgeHue.atlantic),
            ),
          ),
      ],
    );
  }
}

/// Two columns read as names and values. More become an entry per row, with
/// the heading of a column in front of what stands in it.
class _Table extends StatelessWidget {
  const _Table(this.rows);

  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    final pairs = rows.length == 1 || rows.every((row) => row.length == 2);
    return _Ruled([
      if (pairs)
        for (final row in rows)
          _entry(context, row.first, [
            row.skip(1).where((cell) => cell.isNotEmpty).join(', '),
          ])
      else
        for (final row in rows.skip(1))
          _entry(context, row.first, [
            for (final (index, cell) in row.indexed.skip(1))
              if (cell.isNotEmpty)
                index < rows.first.length
                    ? '${rows.first[index]}: $cell'
                    : cell,
          ]),
    ]);
  }

  Widget _entry(BuildContext context, String name, List<String> lines) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(name, style: context.type.label),
            for (final line in lines)
              if (line.isNotEmpty) Text(line, style: context.type.meta),
          ],
        ),
      );
}

/// Prices side by side, so that one look compares them.
class _Prices extends StatelessWidget {
  const _Prices(this.boards);

  final List<GuidePrices> boards;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, board) in boards.indexed) ...[
        if (index > 0)
          Divider(
            height: RidgeSpace.xl,
            color: context.rc.line.withValues(alpha: .7),
          ),
        _board(context, board),
      ],
    ],
  );

  Widget _board(BuildContext context, GuidePrices board) {
    final GuidePrices(:name, :columns, :rows) = board;
    // Side by side only where the figures have the room.
    final wide = MediaQuery.textScalerOf(context).scale(10) <= 13;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (name.isNotEmpty || columns.isNotEmpty)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(flex: 4, child: Text(name, style: context.type.lead)),
              if (wide)
                for (final column in columns)
                  Expanded(
                    flex: 3,
                    child: Text(
                      column,
                      textAlign: TextAlign.end,
                      style: context.type.meta,
                    ),
                  ),
            ],
          ),
        for (final (name: size, :prices) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Semantics(
              label: [
                board.name,
                size,
                for (final (index, price) in prices.indexed)
                  if (price.isNotEmpty)
                    [if (columns.isNotEmpty) columns[index], price].join(' '),
              ].where((part) => part.isNotEmpty).join(', '),
              excludeSemantics: true,
              child: wide || columns.isEmpty
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Expanded(
                          flex: 4,
                          child: Text(size, style: context.type.body),
                        ),
                        for (final price in prices)
                          Expanded(
                            flex: 3,
                            child: Text(
                              _amount(price),
                              textAlign: TextAlign.end,
                              style: context.type.figure(19, tabular: true),
                            ),
                          ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(size, style: context.type.body),
                        for (final (index, price) in prices.indexed)
                          if (price.isNotEmpty)
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    columns[index],
                                    style: context.type.meta,
                                  ),
                                ),
                                Text(
                                  _amount(price),
                                  style: context.type.figure(19),
                                ),
                              ],
                            ),
                      ],
                    ),
            ),
          ),
      ],
    );
  }

  /// "R1.50 each" stands under a column that says what each is.
  static String _amount(String price) =>
      price.replaceFirst(RegExp(r'\s+each$'), '');
}
