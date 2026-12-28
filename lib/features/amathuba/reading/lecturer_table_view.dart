import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart';
import 'lecturer_html.dart';

/// Which pigment a lecturer's colour becomes. All are readable as text in
/// either appearance.
Color inkTone(RidgeColors c, LecturerInk ink) => switch (ink) {
  LecturerInk.red => c.signal,
  LecturerInk.orange => c.disa,
  LecturerInk.yellow => c.amber,
  LecturerInk.green => c.fynbos,
  LecturerInk.blue => c.atlantic,
  LecturerInk.purple => c.erica,
  LecturerInk.pink => c.protea,
};

/// A lecturer's table, at any width without scrolling sideways.
///
/// Columns stay columns while each cell fits in a few lines. When they do not,
/// every row is written out on its own, with the column's name before each
/// value.
class LecturerTableView extends StatelessWidget {
  const LecturerTableView(this.table, {super.key, required this.rich});

  final LecturerTable table;

  /// Sets a cell that holds more than words.
  final Widget Function(String html, TextStyle style) rich;

  static const _gap = 14.0, _wideGap = 36.0;

  @override
  Widget build(BuildContext context) {
    if (table.rows.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = _fit(context, width);
        return columns == null
            ? _records(context, width)
            : _columns(
                context,
                columns,
                // Short columns with room to spare stand further apart.
                gap: columns.length < 2
                    ? 0
                    : ((width - columns.fold(0, (sum, x) => sum + x)) /
                              (columns.length - 1))
                          .clamp(_gap, _wideGap),
                // A name and its value stand at either end of the line.
                apart: table.pairs && columns.last < width * .4,
              );
      },
    );
  }

  TextStyle _headStyle(BuildContext context) => context.type.meta;

  TextStyle _cellStyle(BuildContext context) =>
      context.type.body.copyWith(height: 1.38);

  /// The widest word and the whole line, as they would be drawn.
  static (double, double) _widths(
    BuildContext context,
    String text,
    TextStyle style,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final widths = (painter.minIntrinsicWidth, painter.maxIntrinsicWidth);
    painter.dispose();
    return widths;
  }

  /// The width of each column, or null when they do not fit side by side.
  List<double>? _fit(BuildContext context, double available) {
    final body = _cellStyle(context), head = _headStyle(context);
    final needs = <double>[], wants = <double>[];
    for (var x = 0; x < table.columns; x++) {
      var need = 24.0, want = 24.0;
      void hold(String text, TextStyle style, int lines) {
        final (word, line) = _widths(context, text, style);
        need = [need, word + 1, line / lines * 1.12].reduce(_most);
        want = _most(want, line + 1);
      }

      if (table.header.isNotEmpty) hold(table.header[x], head, 2);
      for (final row in table.rows) {
        if (LecturerTable.isDivider(row)) continue;
        if (row[x].text.isNotEmpty) {
          hold(row[x].text, body, 3);
        } else if (!row[x].isEmpty) {
          need = _most(need, 96);
          want = _most(want, 160);
        }
      }
      needs.add(need);
      wants.add(want);
    }
    final free = available - _gap * (table.columns - 1);
    final spare = free - needs.fold(0, (sum, need) => sum + need);
    if (spare < 0) return null;
    var missing = 0.0;
    for (var x = 0; x < needs.length; x++) {
      missing += wants[x] - needs[x];
    }
    final share = missing == 0 ? 0.0 : (spare / missing).clamp(0.0, 1.0);
    return [
      for (var x = 0; x < needs.length; x++)
        needs[x] + (wants[x] - needs[x]) * share,
    ];
  }

  static double _most(double a, double b) => a > b ? a : b;

  Widget _cell(BuildContext context, LecturerCell cell, TextStyle style) =>
      cell.html.contains('<')
      ? rich(cell.html, style)
      : Text(cell.text, style: style);

  BoxDecoration? _wash(BuildContext context, LecturerCell cell) =>
      cell.ink == null
      ? null
      : BoxDecoration(color: context.rc.washOf(inkTone(context.rc, cell.ink!)));

  Widget _columns(
    BuildContext context,
    List<double> widths, {
    required double gap,
    required bool apart,
  }) {
    final c = context.rc;
    final body = _cellStyle(context);
    final last = widths.length - 1;
    final line = BorderSide(color: c.line);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (table.header.isNotEmpty)
          _Line(
            border: BorderSide(color: c.line, width: 1.5),
            children: [
              for (final (x, name) in table.header.indexed)
                SizedBox(
                  width: widths[x] + (x == last ? 0 : gap),
                  child: Text(name, style: _headStyle(context)),
                ),
            ],
          ),
        for (final (y, row) in table.rows.indexed)
          if (LecturerTable.isDivider(row))
            Padding(
              padding: EdgeInsets.only(top: y == 0 ? 0 : 18, bottom: 4),
              child: _cell(context, row.first, context.type.label),
            )
          else
            _Line(
              border: y == table.rows.length - 1 ? BorderSide.none : line,
              children: [
                for (final (x, cell) in row.indexed)
                  if (apart)
                    x == 0
                        ? Expanded(child: _cell(context, cell, body))
                        : Padding(
                            padding: const EdgeInsets.only(left: _gap),
                            child: SizedBox(
                              width: widths[x],
                              child: Align(
                                alignment: AlignmentDirectional.topEnd,
                                child: _cell(
                                  context,
                                  cell,
                                  body.copyWith(
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          )
                  else
                    Container(
                      width: widths[x] + (x == last ? 0 : gap),
                      decoration: _wash(context, cell),
                      // What a merged cell says is written once.
                      child: cell.repeats ? null : _cell(context, cell, body),
                    ),
              ],
            ),
      ],
    );
  }

  Widget _records(BuildContext context, double available) {
    final c = context.rc;
    final names = table.header.isEmpty ? table.pairs : true;
    var widest = 0.0, word = 0.0;
    void name(String text) {
      final (longest, line) = _widths(context, text, _headStyle(context));
      word = _most(word, longest);
      widest = _most(widest, line);
    }

    if (table.pairs) {
      for (final row in table.rows) {
        name(row.first.text);
      }
    } else {
      table.header.forEach(name);
    }
    final most = available * .36;
    // Beside the value while a name keeps its words whole, above it otherwise.
    final beside = names && word + 1 <= most
        ? (widest + 1).clamp(0.0, most)
        : null;

    Widget fact(Widget? name, Widget value) => Padding(
      padding: const EdgeInsets.only(top: 3),
      child: name == null || beside == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [?name, value],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: beside,
                  child: Padding(
                    // The smaller name stands on the line of its value.
                    padding: const EdgeInsets.only(top: 1.5),
                    child: name,
                  ),
                ),
                const SizedBox(width: _gap),
                Expanded(child: value),
              ],
            ),
    );

    Widget? label(String text) =>
        text.isEmpty ? null : Text(text, style: _headStyle(context));

    final rows = <Widget>[];
    for (final (y, row) in table.rows.indexed) {
      if (LecturerTable.isDivider(row)) {
        rows.add(
          Padding(
            padding: EdgeInsets.only(top: y == 0 ? 0 : 18, bottom: 2),
            child: _cell(context, row.first, context.type.label),
          ),
        );
        continue;
      }
      final after = y + 1 < table.rows.length ? table.rows[y + 1] : null;
      rows.add(
        MergeSemantics(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: after == null || LecturerTable.isDivider(after)
                  ? null
                  : Border(bottom: BorderSide(color: c.line)),
            ),
            child: Padding(
              padding: EdgeInsets.only(
                top: y == 0 ? 0 : 9,
                bottom: after == null ? 0 : 12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: table.pairs
                    ? [
                        fact(
                          row.first.isEmpty
                              ? null
                              : _cell(context, row.first, _headStyle(context)),
                          _cell(context, row.last, _cellStyle(context)),
                        ),
                      ]
                    : [
                        for (final (x, cell) in row.indexed)
                          if (!cell.isEmpty)
                            DecoratedBox(
                              decoration:
                                  _wash(context, cell) ?? const BoxDecoration(),
                              child: fact(
                                table.header.isEmpty
                                    ? null
                                    : label(table.header[x]),
                                _cell(
                                  context,
                                  cell,
                                  x == 0
                                      ? context.type.lead
                                      : _cellStyle(context),
                                ),
                              ),
                            ),
                      ],
              ),
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

/// One row of cells over a hairline.
class _Line extends StatelessWidget {
  const _Line({required this.border, required this.children});

  final BorderSide border;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: border)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    ),
  );
}
