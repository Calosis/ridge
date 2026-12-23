import 'dart:math' as math;

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/mail/mail_models.dart';
import '../../../data/mail/mail_people.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../mail_widgets.dart';

/// Who a message goes to: people as chips, then whatever is being typed.
///
/// Suggestions open underneath instead of over the page, so that they stay
/// reachable above a keyboard and in reading order.
class RecipientField extends StatefulWidget {
  const RecipientField({
    super.key,
    required this.label,
    required this.people,
    required this.onChanged,
    required this.suggest,
    this.enabled = true,
    this.autofocus = false,
    this.trailing,
    this.onDone,
  });

  final String label;
  final List<MailPerson> people;
  final ValueChanged<List<MailPerson>> onChanged;
  final List<MailPerson> Function(String typed) suggest;
  final bool enabled;
  final bool autofocus;
  final Widget? trailing;

  /// The keyboard's own button, with nothing left to add.
  final VoidCallback? onDone;

  @override
  State<RecipientField> createState() => RecipientFieldState();
}

class RecipientFieldState extends State<RecipientField> {
  final controller = TextEditingController();
  late final focus = FocusNode(onKeyEvent: _key);
  List<MailPerson> matches = const [];
  String? chosen;
  String? error;

  @override
  void initState() {
    super.initState();
    focus.addListener(_focused);
  }

  @override
  void dispose() {
    focus.dispose();
    controller.dispose();
    super.dispose();
  }

  void _focused() {
    if (!focus.hasFocus) commit();
    setState(() => chosen = null);
  }

  /// Deleting backwards from an empty field first points at the last person,
  /// then removes them.
  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent ||
        event.logicalKey != LogicalKeyboardKey.backspace ||
        controller.text.isNotEmpty ||
        widget.people.isEmpty) {
      return KeyEventResult.ignored;
    }
    final last = widget.people.last;
    if (chosen == last.key) {
      _remove(last);
    } else {
      setState(() => chosen = last.key);
    }
    return KeyEventResult.handled;
  }

  void _typed(String value) {
    final whole = RegExp(r'[,;\n]|>\s*$').hasMatch(value);
    final spaced =
        value.endsWith(' ') && isMailAddress(value.trim()) ||
        value.trim().contains(RegExp(r'@\S+\s+\S+@'));
    if (whole || spaced) {
      final read = parseRecipients(value);
      if (read.people.isNotEmpty) {
        _add(read.people, rest: read.rest);
        return;
      }
    }
    setState(() {
      error = null;
      chosen = null;
      matches = widget.suggest(value);
    });
  }

  void _add(List<MailPerson> people, {String rest = ''}) {
    controller.value = TextEditingValue(
      text: rest,
      selection: TextSelection.collapsed(offset: rest.length),
    );
    setState(() {
      error = null;
      matches = const [];
    });
    widget.onChanged(distinctPeople([...widget.people, ...people]));
  }

  void _remove(MailPerson person) {
    setState(() => chosen = null);
    widget.onChanged([
      for (final other in widget.people)
        if (other.key != person.key) other,
    ]);
  }

  /// Takes in what is still being typed. False when it is not an address, and
  /// then the field says so.
  bool commit() {
    if (!mounted) return true;
    final typed = controller.text.trim();
    if (typed.isEmpty) return true;

    final read = parseRecipients(typed);
    if (read.people.isNotEmpty) _add(read.people, rest: read.rest);
    if (read.rest.isEmpty) return true;
    setState(() {
      matches = const [];
      error = '“${read.rest}” isn’t a complete email address.';
    });
    return false;
  }

  void _submitted(String value) {
    // Only when there is no doubt who is meant.
    if (matches.length == 1 && !isMailAddress(value.trim())) {
      _add(matches);
      focus.requestFocus();
    } else if (value.trim().isEmpty) {
      widget.onDone?.call();
    } else {
      commit();
      focus.requestFocus();
    }
  }

  /// Nothing is being typed, so the people need no empty line after them.
  bool get _resting =>
      widget.people.isNotEmpty && !focus.hasFocus && controller.text.isEmpty;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final style = context.type.body;
    final words = MediaQuery.textScalerOf(context)
        .scale(style.fontSize! * (style.height ?? 1.2));
    final height = math.max(48.0, words + RidgeSpace.l);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: widget.enabled ? focus.requestFocus : null,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                // The field itself has shrunk to nothing by then.
                button: _resting && widget.enabled,
                label: _resting && widget.enabled
                    ? 'Add someone to ${widget.label}'
                    : widget.label,
                onTap: _resting && widget.enabled ? focus.requestFocus : null,
                excludeSemantics: true,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 44),
                  height: height,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.only(right: RidgeSpace.s),
                  child: Text(widget.label, style: context.type.meta),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final person in widget.people)
                        _PersonChip(
                          key: ValueKey(person.key),
                          person: person,
                          height: height,
                          // Leaves room for the cursor on the same line.
                          width: box.maxWidth - RidgeSpace.s,
                          chosen: chosen == person.key,
                          enabled: widget.enabled,
                          onTap: () => setState(
                            () => chosen = chosen == person.key
                                ? null
                                : person.key,
                          ),
                          onRemove: () => _remove(person),
                        ),
                      SizedBox(
                        key: const ValueKey('typing'),
                        width: _fieldWidth(context, style, box.maxWidth),
                        child: ExcludeSemantics(
                          excluding: _resting,
                          child: _field(context, style, (height - words) / 2),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (widget.trailing case final trailing?)
                SizedBox(height: height, child: trailing),
            ],
          ),
        ),
        if (error case final error?)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(left: 44, bottom: RidgeSpace.m),
              child: Text(
                error,
                style: context.type.meta.copyWith(color: c.signal),
              ),
            ),
          ),
        for (final person in matches)
          _Suggestion(
            person: person,
            onTap: () {
              _add([person]);
              focus.requestFocus();
            },
          ),
        if (matches.isNotEmpty) const SizedBox(height: RidgeSpace.s),
      ],
    );
  }

  /// As wide as the words need, so that they follow the last person while
  /// there is room.
  double _fieldWidth(BuildContext context, TextStyle style, double room) {
    if (widget.people.isEmpty) return room;
    if (_resting) return 1;
    final painter = TextPainter(
      text: TextSpan(text: controller.text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width + 16;
    painter.dispose();
    return math.min(room, math.max(72, width));
  }

  Widget _field(BuildContext context, TextStyle style, double inset) =>
      Semantics(
        label: widget.label == 'To'
            ? 'To, recipients'
            : '${widget.label}, copies',
        // design: sits between chips on one line, which RidgeTextField cannot
        child: TextField(
          controller: controller,
          focusNode: focus,
          enabled: widget.enabled,
          autofocus: widget.autofocus,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          onChanged: _typed,
          onEditingComplete: () {},
          onSubmitted: _submitted,
          style: style,
          decoration: InputDecoration(
            isDense: true,
            filled: false,
            hintText: widget.people.isEmpty ? 'Name or address' : null,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: EdgeInsets.symmetric(vertical: inset),
          ),
        ),
      );
}

/// One person. A tap shows the whole address and a way to take them off.
class _PersonChip extends StatelessWidget {
  const _PersonChip({
    super.key,
    required this.person,
    required this.height,
    required this.width,
    required this.chosen,
    required this.enabled,
    required this.onTap,
    required this.onRemove,
  });

  final MailPerson person;
  final double height;
  final double width;
  final bool chosen;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final paint = mailPersonPaint(context, person);
    final color = chosen ? paint.onSolid : context.rc.ink;
    final spoken = person.name.isEmpty
        ? person.address
        : '${person.name}, ${person.address}';
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Semantics(
              container: true,
              customSemanticsActions: {
                if (enabled)
                  CustomSemanticsAction(label: 'Remove ${person.label}'):
                      onRemove,
              },
              child: RidgePress(
                label: spoken,
                onTap: enabled ? onTap : null,
                child: ConstrainedBox(
                  // The gap between rows of chips belongs to their tap targets.
                  constraints: BoxConstraints(minHeight: height),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: AnimatedContainer(
                      duration: context.reduceMotion
                          ? Duration.zero
                          : RidgeMotion.quick,
                      constraints: const BoxConstraints(minHeight: 34),
                      padding: const EdgeInsets.fromLTRB(5, 4, 11, 4),
                      decoration: ShapeDecoration(
                        color: chosen ? paint.solid : paint.wash,
                        shape: ridgeShape(RidgeRadius.tile),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 7,
                        children: [
                          MailAvatar(person: person, size: 24, solid: !chosen),
                          Flexible(
                            child: Text(
                              chosen ? person.address : person.label,
                              maxLines: chosen ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.type.label.copyWith(color: color),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (chosen)
            RidgeRoundButton(
              icon: PhosphorIconsBold.x,
              label: 'Remove ${person.label}',
              color: context.rc.ink2,
              background: Colors.transparent,
              onTap: onRemove,
            ),
        ],
      ),
    );
  }
}

class _Suggestion extends StatelessWidget {
  const _Suggestion({required this.person, required this.onTap});

  final MailPerson person;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => RidgePress(
    label: person.name.isEmpty
        ? 'Add ${person.address}'
        : 'Add ${person.name}, ${person.address}',
    onTap: onTap,
    depth: .985,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Row(
        children: [
          MailAvatar(person: person, size: 32),
          const SizedBox(width: RidgeSpace.m),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  person.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.label,
                ),
                if (person.name.isNotEmpty)
                  Text(
                    person.address,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.meta,
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
