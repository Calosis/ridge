import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../schedule/schedule_agenda.dart' show spanLabel;
import 'entry_draft.dart';
import 'personal_look.dart';
import 'personal_words.dart';

/// The entry as it will stand in the calendar, and at the same time the form:
/// write on it, or tap a time, the day or the place to change it.
class EntryCard extends StatelessWidget {
  const EntryCard({
    super.key,
    required this.draft,
    required this.title,
    required this.focus,
    required this.now,
    required this.onFrom,
    required this.onTo,
    required this.onDay,
    required this.onPlace,
    this.asksTitle = false,
    this.autofocus = false,
  });

  final EntryDraft draft;
  final TextEditingController title;
  final FocusNode focus;
  final bool autofocus;

  /// Campus time.
  final DateTime now;
  final VoidCallback onFrom;
  final VoidCallback onTo;
  final VoidCallback onDay;
  final VoidCallback onPlace;

  /// The student tried to save without a title.
  final bool asksTitle;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final paint = personalPaintOf(context, draft.preview);
    final duration = context.reduceMotion
        ? Duration.zero
        : RidgeMotion.standard;
    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        final across = box.maxWidth / scale < 300;
        final rail = _Rail(
          draft: draft,
          across: across,
          onFrom: onFrom,
          onTo: onTo,
        );
        final words = Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CardTitleField(
                controller: title,
                focus: focus,
                autofocus: autofocus,
                hint: draft.kind.name == 'event'
                    ? 'What is it?'
                    : kindWords(draft.kind),
                error: asksTitle ? 'Give it a name first' : null,
                onChanged: (value) => draft.title = value,
              ),
              const SizedBox(height: RidgeSpace.s),
              CardLine(
                icon: PhosphorIconsRegular.calendarBlank,
                text: dayWords(draft.day, now),
                label: 'Day, ${dayWords(draft.day, now)}',
                color: paint.tone,
                onTap: onDay,
              ),
              CardLine(
                icon: draft.place.isEmpty
                    ? PhosphorIconsRegular.mapPin
                    : PhosphorIconsFill.mapPin,
                text: draft.place.isEmpty ? 'Add a place' : draft.place,
                label: draft.place.isEmpty
                    ? 'Add a place'
                    : 'Place, ${draft.place}',
                color: paint.tone,
                quiet: draft.place.isEmpty,
                onTap: onPlace,
              ),
            ],
          ),
        );
        // One face for the whole card. The strokes stop where the words begin.
        return AnimatedContainer(
          duration: duration,
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(
            color: c.surface,
            shape: ridgeShape(
              RidgeRadius.card,
              side: BorderSide(
                color: paint.tone.withValues(alpha: .75),
                width: 1.4,
              ),
            ),
          ),
          child: across
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PencilShade(paint: paint, child: rail),
                    words,
                  ],
                )
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PencilShade(paint: paint, child: rail),
                      Expanded(child: words),
                    ],
                  ),
                ),
        );
      },
    );
  }
}

/// A stretch of paper filled in with pencil.
class PencilShade extends StatelessWidget {
  const PencilShade({super.key, required this.paint, required this.child});

  final RidgePaint paint;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<Color?>(
    tween: ColorTween(end: paint.tone),
    duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
    builder: (context, tone, child) => CustomPaint(
      painter: _ShadePainter(
        tone ?? paint.tone,
        strength: context.isNight ? .5 : .62,
      ),
      child: child,
    ),
    child: child,
  );
}

class _ShadePainter extends CustomPainter {
  const _ShadePainter(this.tone, {required this.strength});

  final Color tone;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) => paintPencil(
    canvas,
    Path()..addRect(Offset.zero & size),
    Paint()
      ..color = tone.withValues(alpha: strength)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round,
    spacing: 8,
  );

  @override
  bool shouldRepaint(_ShadePainter old) =>
      old.tone != tone || old.strength != strength;
}

class _Rail extends StatelessWidget {
  const _Rail({
    required this.draft,
    required this.across,
    required this.onFrom,
    required this.onTo,
  });

  final EntryDraft draft;
  final bool across;
  final VoidCallback onFrom;
  final VoidCallback onTo;

  @override
  Widget build(BuildContext context) {
    final from = TimePill(
      clockOf(draft.from),
      label: 'Starts at ${clockOf(draft.from)}',
      onTap: onFrom,
    );
    final to = TimePill(
      clockOf(draft.to),
      label:
          'Ends at ${clockOf(draft.to)}${draft.endsNextDay ? ' the next day' : ''}',
      detail: draft.endsNextDay ? 'next day' : null,
      onTap: onTo,
    );
    final length = _Paper(
      child: Text(
        spanLabel(draft.length),
        style: context.type.micro.copyWith(color: context.rc.ink2),
      ),
    );
    final allDay = _Paper(child: Text('All day', style: context.type.label));
    return RidgeResize(
      alignment: Alignment.center,
      child: Padding(
        padding: const EdgeInsets.all(RidgeSpace.m),
        child: draft.allDay
            ? Center(widthFactor: 1, heightFactor: 1, child: allDay)
            : across
            ? Wrap(
                spacing: RidgeSpace.s,
                runSpacing: RidgeSpace.s,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [from, length, to],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: RidgeSpace.s,
                children: [from, length, to],
              ),
      ),
    );
  }
}

class _Paper extends StatelessWidget {
  const _Paper({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: context.rc.surface,
      shape: ridgeShape(RidgeRadius.tag),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      child: child,
    ),
  );
}

/// A time on a slip of paper. Tap to change it.
class TimePill extends StatelessWidget {
  const TimePill(
    this.time, {
    super.key,
    required this.label,
    required this.onTap,
    this.detail,
  });

  final String time;
  final String label;
  final String? detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return RidgePress(
      label: label,
      onTap: onTap,
      focusRadius: RidgeRadius.tile,
      child: Container(
        constraints: const BoxConstraints(minWidth: 74, minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: ShapeDecoration(
          color: c.surface,
          shape: ridgeShape(
            RidgeRadius.tile,
            side: BorderSide(color: c.line, width: 1.2),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedSwitcher(
              duration: context.reduceMotion
                  ? Duration.zero
                  : RidgeMotion.quick,
              child: Text(
                time,
                key: ValueKey(time),
                style: context.type.figure(21, tabular: true),
              ),
            ),
            if (detail case final detail?)
              Text(detail, style: context.type.micro.copyWith(color: c.ink2)),
          ],
        ),
      ),
    );
  }
}

/// The title, written straight onto the card.
class CardTitleField extends StatelessWidget {
  const CardTitleField({
    super.key,
    required this.controller,
    required this.focus,
    required this.hint,
    required this.onChanged,
    this.error,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final String hint;
  final String? error;
  final bool autofocus;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Semantics(
      label: 'Title',
      // design: written on the card itself, in the type of the finished entry.
      child: TextField(
        controller: controller,
        focusNode: focus,
        autofocus: autofocus,
        minLines: 1,
        maxLines: 3,
        maxLength: 120,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        style: context.type.heading,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: context.type.heading.copyWith(color: c.ink3),
          errorText: error,
          errorStyle: context.type.meta.copyWith(color: c.signal),
          counterText: '',
          filled: false,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 6),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
        ),
      ),
    );
  }
}

/// A fact on the card that opens its own picker.
class CardLine extends StatelessWidget {
  const CardLine({
    super.key,
    required this.icon,
    required this.text,
    required this.label,
    required this.color,
    required this.onTap,
    this.quiet = false,
  });

  final IconData icon;
  final String text;
  final String label;
  final Color color;

  /// Nothing chosen yet.
  final bool quiet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => RidgePress(
    label: label,
    depth: .985,
    onTap: onTap,
    focusRadius: RidgeRadius.tile,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Icon(icon, size: 18, color: quiet ? context.rc.ink2 : color),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: context.type.label.copyWith(
                color: quiet ? context.rc.ink2 : null,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
