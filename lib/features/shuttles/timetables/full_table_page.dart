import 'package:material_ui/material_ui.dart';

import '../../../data/shuttles/shuttle_timetable.dart';
import '../../../theme/ridge_theme.dart';

class FullTablePage extends StatelessWidget {
  const FullTablePage({super.key, required this.table});

  final Timetable table;

  @override
  Widget build(BuildContext context) {
    final rows = table.rows
        .where((row) => row.any((cell) => cell.isNotEmpty))
        .toList();
    final columns = rows.fold<int>(
      0,
      (max, row) => row.length > max ? row.length : max,
    );
    return Scaffold(
      appBar: AppBar(title: Text(table.label)),
      body: SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Table(
              defaultColumnWidth: const FixedColumnWidth(145),
              border: TableBorder.all(color: context.rc.line),
              children: rows.map((row) {
                final header = table.sections.any(
                  (s) => identical(s.headers, row),
                );
                return TableRow(
                  decoration: BoxDecoration(
                    color: header ? context.rc.sunk : context.rc.surface,
                  ),
                  children: List.generate(
                    columns,
                    (index) => Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        index < row.length ? row[index] : '',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: header
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }
}
