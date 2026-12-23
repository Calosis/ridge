import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/student_card/student_card.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'card_words.dart';

const _notSaved = 'Your phone didn’t save this. Try again.';

/// Asks the student for one of the numbers.
Future<void> enterNumber(
  BuildContext context,
  StudentCard card,
  StudentNumber number,
) => showRidgeSheet<void>(
  context,
  title: 'Type it in',
  builder: (_) => _EntrySheet(
    card: card,
    label: number.label,
    initial: card.facts(number).value ?? '',
    helper: number.help,
    keyboardType: number == StudentNumber.peopleSoft
        ? TextInputType.number
        : TextInputType.visiblePassword,
    formatters: [
      number == StudentNumber.peopleSoft
          ? FilteringTextInputFormatter.digitsOnly
          : FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9 ]')),
      LengthLimitingTextInputFormatter(12),
      if (number == StudentNumber.student) const _Capitals(),
    ],
    problem: (text) => number.accepts(text) ? null : number.help,
    doubt: (text) => number.unusual(text)
        ? 'Most have seven digits. Save it if that’s what PeopleSoft says.'
        : null,
    save: (text) => card.setNumber(number, text),
    clear: switch (card.facts(number)) {
      NumberFacts(own: null) => null,
      NumberFacts(:final reported) when reported.isNotEmpty =>
        'Use the number from UCT',
      _ when number == StudentNumber.peopleSoft => 'Take it off the card',
      _ => null,
    },
    onClear: () => card.setNumber(number, null),
  ),
);

Future<void> enterName(BuildContext context, StudentCard card) =>
    showRidgeSheet<void>(
      context,
      title: 'Name on this card',
      builder: (_) => _EntrySheet(
        card: card,
        label: 'Name',
        initial: card.name ?? '',
        helper: 'Only on this card. UCT keeps the name it has.',
        keyboardType: TextInputType.name,
        formatters: [LengthLimitingTextInputFormatter(60)],
        problem: (text) => text.trim().isEmpty ? 'Enter a name.' : null,
        save: card.setName,
        clear: card.ownName == null ? null : 'Use the name from UCT',
        onClear: () => card.setName(null),
      ),
    );

/// Shows every number that was found with who says so, and asks which one is
/// the student's.
Future<void> settleNumber(
  BuildContext context,
  StudentCard card,
  StudentNumber number,
) async {
  final turn = card.turn;
  final choice = await showRidgeSheet<String>(
    context,
    title: 'Which one is yours?',
    subtitle: 'Compare them with your UCT card.',
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeGroup(
          inset: RidgeSpace.l,
          children: [
            for (final MapEntry(key: value, value: sources)
                in card.facts(number).candidates.entries)
              Semantics(
                label: '${spelled(value)}, ${_from(sources)}',
                button: true,
                excludeSemantics: true,
                onTap: () => Navigator.pop(sheet, value),
                child: RidgeRow(
                  title: value,
                  subtitle: _from(sources),
                  onTap: () => Navigator.pop(sheet, value),
                ),
              ),
          ],
        ),
        const SizedBox(height: RidgeSpace.l),
        RidgeButton(
          label: 'Neither, type it in',
          variant: RidgeButtonStyle.outline,
          expand: true,
          onPressed: () => Navigator.pop(sheet, ''),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted || turn != card.turn) return;
  if (choice.isEmpty) return enterNumber(context, card, number);
  try {
    await card.setNumber(number, choice);
  } on CardSaveException {
    if (context.mounted) {
      showRidgeToast(
        context,
        _notSaved,
        icon: PhosphorIconsRegular.warningCircle,
      );
    }
  }
}

String _from(Set<NumberSource> sources) => [
  for (final (index, source) in sources.indexed)
    source == NumberSource.student
        ? index == 0
              ? 'You typed this'
              : 'typed by you'
        : '${index == 0 ? 'From' : 'from'} ${source.label}',
].join(', ');

class _Capitals extends TextInputFormatter {
  const _Capitals();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}

/// One field and a button. Stays open until the phone has saved it.
class _EntrySheet extends StatefulWidget {
  const _EntrySheet({
    required this.card,
    required this.label,
    required this.initial,
    required this.helper,
    required this.keyboardType,
    required this.formatters,
    required this.problem,
    required this.save,
    required this.clear,
    required this.onClear,
    this.doubt,
  });

  final StudentCard card;
  final String label;
  final String initial;
  final String helper;
  final TextInputType keyboardType;
  final List<TextInputFormatter> formatters;

  /// Why this text cannot be saved. Null when it can.
  final String? Function(String text) problem;

  /// What to look at again. It can still be saved.
  final String? Function(String text)? doubt;
  final Future<void> Function(String text) save;

  /// The label of the button that takes the student's own answer back.
  final String? clear;
  final Future<void> Function() onClear;

  @override
  State<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<_EntrySheet> {
  late final text = TextEditingController(text: widget.initial);
  late final turn = widget.card.turn;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    // Read now: later it could be another account's.
    turn;
    text.selection = TextSelection(
      baseOffset: 0,
      extentOffset: text.text.length,
    );
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final problem = widget.problem(text.text);
    if (problem != null) return setState(() => error = problem);
    await _run(() => widget.save(text.text));
  }

  Future<void> _run(Future<void> Function() work) async {
    if (busy) return;
    if (turn != widget.card.turn) return Navigator.pop(context);
    setState(() => busy = true);
    try {
      await work();
      if (mounted) Navigator.pop(context);
    } on CardSaveException {
      if (mounted) {
        setState(() {
          busy = false;
          error = _notSaved;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: text,
    builder: (context, value, _) {
      final doubt = widget.doubt?.call(value.text);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RidgeTextField(
            label: widget.label,
            controller: text,
            autofocus: true,
            keyboardType: widget.keyboardType,
            textInputAction: TextInputAction.done,
            inputFormatters: widget.formatters,
            color: context.rc.sunk,
            onChanged: (_) {
              if (error != null) setState(() => error = null);
            },
            onSubmitted: (_) => submit(),
          ),
          const SizedBox(height: RidgeSpace.s),
          // The field cuts a long helper off, and large text makes it long.
          Semantics(
            liveRegion: error != null || doubt != null,
            child: Text(
              error ?? doubt ?? widget.helper,
              style: context.type.meta.copyWith(
                color: error != null
                    ? context.rc.signal
                    : doubt != null
                    ? context.rc.amber
                    : null,
              ),
            ),
          ),
          const SizedBox(height: RidgeSpace.xl),
          RidgeButton(
            label: 'Save',
            expand: true,
            loading: busy,
            onPressed: value.text.trim().isEmpty ? null : submit,
          ),
          if (widget.clear case final clear?) ...[
            const SizedBox(height: RidgeSpace.s),
            RidgeButton(
              label: clear,
              variant: RidgeButtonStyle.outline,
              expand: true,
              onPressed: () => _run(widget.onClear),
            ),
          ],
        ],
      );
    },
  );
}
