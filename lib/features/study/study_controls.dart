import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

/// What is being typed into a sheet, shared by its fields and its button.
class StudyDraft extends ChangeNotifier {
  final _fields = <String, TextEditingController>{};

  TextEditingController field(String key, [String initial = '']) =>
      _fields.putIfAbsent(key, () => TextEditingController(text: initial));

  String text(String key) => _fields[key]?.text.trim() ?? '';

  void change([VoidCallback? change]) {
    change?.call();
    notifyListeners();
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }
}

/// A sheet with a form. [draft] is disposed with it.
Future<T?> showStudyForm<T, D extends StudyDraft>(
  BuildContext context, {
  required D draft,
  required String title,
  String? subtitle,
  required Widget Function(BuildContext context, D draft) builder,
  required Widget Function(BuildContext context, D draft) footer,
}) => showRidgeSheet<T>(
  context,
  title: title,
  subtitle: subtitle,
  builder: (_) => _Form(
    draft: draft,
    child: ListenableBuilder(
      listenable: draft,
      builder: (context, _) => builder(context, draft),
    ),
  ),
  footer: (_) => ListenableBuilder(
    listenable: draft,
    builder: (context, _) => footer(context, draft),
  ),
);

class _Form extends StatefulWidget {
  const _Form({required this.draft, required this.child});

  final StudyDraft draft;
  final Widget child;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  @override
  void dispose() {
    widget.draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Fields in a sheet by day need a ground of their own: the sheet is as light
/// as a field on a page.
Color? sheetField(BuildContext context) =>
    context.isNight ? null : context.rc.sunk;

const _number = TextInputType.numberWithOptions(decimal: true);

/// Digits, one separator, and a slash where points are welcome.
List<TextInputFormatter> numberInput({bool points = false}) => [
  FilteringTextInputFormatter.allow(
    points ? RegExp('[0-9.,/% ]') : RegExp('[0-9.,% ]'),
  ),
  LengthLimitingTextInputFormatter(points ? 13 : 6),
];

/// A labelled field for a percentage or a mark.
class NumberField extends StatelessWidget {
  const NumberField({
    super.key,
    required this.label,
    required this.controller,
    required this.onChanged,
    this.hint,
    this.error,
    this.points = false,
  });

  final String label;
  final TextEditingController controller;
  final VoidCallback onChanged;
  final String? hint;
  final String? error;

  /// Marks may also be typed as "27/45".
  final bool points;

  @override
  Widget build(BuildContext context) => RidgeTextField(
    label: label,
    controller: controller,
    hint: hint,
    color: sheetField(context),
    error: error,
    // A slash is not on the number pad of every phone.
    keyboardType: points ? TextInputType.datetime : _number,
    inputFormatters: numberInput(points: points),
    onChanged: (_) => onChanged(),
  );
}

/// The small number at the end of a row. The row says what it is.
class PercentBox extends StatelessWidget {
  const PercentBox({
    super.key,
    required this.label,
    required this.controller,
    required this.onChanged,
    this.wrong = false,
    this.last = false,
  });

  final String label;
  final TextEditingController controller;
  final VoidCallback onChanged;
  final bool wrong;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return SizedBox(
      width: MediaQuery.textScalerOf(context).scale(76).clamp(76, 124),
      child: Semantics(
        label: label,
        // design: the row next to it is the label
        child: TextField(
          controller: controller,
          onChanged: (_) => onChanged(),
          textAlign: TextAlign.end,
          keyboardType: _number,
          textInputAction: last ? TextInputAction.done : TextInputAction.next,
          inputFormatters: numberInput(),
          style: context.type.lead.copyWith(color: wrong ? c.signal : null),
          decoration: InputDecoration(
            isDense: true,
            fillColor: sheetField(context),
            contentPadding: const EdgeInsets.fromLTRB(10, 12, 4, 12),
            suffixIcon: Padding(
              padding: const EdgeInsets.only(right: RidgeSpace.m),
              child: Text('%', style: context.type.meta),
            ),
            suffixIconConstraints: const BoxConstraints(),
          ),
        ),
      ),
    );
  }
}

/// A small number with a button on each side.
class StudyStepper extends StatelessWidget {
  const StudyStepper({
    super.key,
    required this.label,
    required this.value,
    required this.text,
    required this.onChanged,
    this.least = 0,
    required this.most,
    this.note,
  });

  final String label;
  final int value;

  /// What the value is called, such as "8 sessions".
  final String text;
  final String? note;
  final ValueChanged<int> onChanged;
  final int least;
  final int most;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    Widget button(IconData icon, String name, int next) => RidgeRoundButton(
      icon: icon,
      label: name,
      size: 40,
      color: next < least || next > most ? c.ink3 : c.ink,
      background: c.neutralFill,
      onTap: next < least || next > most ? null : () => onChanged(next),
    );
    return Semantics(
      container: true,
      label: label,
      value: text,
      child: Row(
        spacing: RidgeSpace.s,
        children: [
          Expanded(
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text, style: context.type.lead),
                  if (note != null) Text(note!, style: context.type.meta),
                ],
              ),
            ),
          ),
          button(PhosphorIconsBold.minus, 'Fewer', value - 1),
          button(PhosphorIconsBold.plus, 'More', value + 1),
        ],
      ),
    );
  }
}

/// Two halves of a page, beside each other where there is room.
class StudySplit extends StatelessWidget {
  const StudySplit({
    super.key,
    required this.start,
    required this.end,
    this.flex = (1, 1),
  });

  final List<Widget> start;

  /// Its first [RidgeSection] is `first` when [wide].
  final List<Widget> end;
  final (int, int) flex;

  static bool wide(BuildContext context) => context.window.expanded;

  @override
  Widget build(BuildContext context) {
    Widget column(List<Widget> children) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
    if (end.isEmpty) return column(start);
    if (!wide(context)) return column([...start, ...end]);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: RidgeSpace.xxl,
      children: [
        Expanded(flex: flex.$1, child: column(start)),
        Expanded(flex: flex.$2, child: column(end)),
      ],
    );
  }
}
