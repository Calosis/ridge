import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/campus/subjects.dart';
import '../../data/start/start_task.dart';
import '../../data/start/start_who.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/landscape/start/start_scene.dart';
import '../../ui/landscape/subjects/subject_painter.dart';
import '../../ui/ridge_components.dart';

/// Who somebody is this year: new or coming back, and which faculty. Asked
/// once, and again when they want to change it.
class StartSetup extends StatefulWidget {
  const StartSetup({
    super.key,
    this.who,
    required this.action,
    required this.onDone,
  });

  final StartWho? who;

  /// "Make my list".
  final String action;
  final ValueChanged<StartWho> onDone;

  @override
  State<StartSetup> createState() => _StartSetupState();
}

class _StartSetupState extends State<StartSetup> {
  late bool? _isNew = widget.who?.isNew;
  late StartFaculty? _faculty = widget.who?.faculty;
  late bool _postgraduate = widget.who?.postgraduate ?? false;
  late bool _international = widget.who?.international ?? false;

  void _set(VoidCallback change) {
    HapticFeedback.selectionClick();
    setState(change);
  }

  void _done() => widget.onDone(
    StartWho(
      isNew: _isNew!,
      faculty: _faculty!,
      postgraduate: _postgraduate,
      international: _international,
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RidgeColumns(
        minWidth: 140,
        maxColumns: 2,
        children: [
          _Choice(
            label: 'I’m new',
            detail: 'My first year here',
            picture: StartTask.orientation,
            chosen: _isNew ?? false,
            onTap: () => _set(() => _isNew = true),
          ),
          _Choice(
            label: 'I’m back',
            detail: 'I’ve studied here before',
            picture: StartTask.lectures,
            chosen: _isNew == false,
            onTap: () => _set(() => _isNew = false),
          ),
        ],
      ),
      const SizedBox(height: RidgeSpace.xl),
      Semantics(
        header: true,
        child: Text('Your faculty', style: context.type.heading),
      ),
      const SizedBox(height: RidgeSpace.m),
      RidgeColumns(
        minWidth: 150,
        maxColumns: 3,
        gap: RidgeSpace.s,
        children: [
          for (final faculty in StartFaculty.values)
            _FacultyChoice(
              faculty,
              chosen: _faculty == faculty,
              onTap: () => _set(() => _faculty = faculty),
            ),
        ],
      ),
      const SizedBox(height: RidgeSpace.l),
      RidgeGroup(
        children: [
          RidgeSwitchRow(
            title: 'I’m a postgraduate',
            value: _postgraduate,
            onChanged: (value) => _set(() => _postgraduate = value),
          ),
          RidgeSwitchRow(
            title: 'I’m an international student',
            value: _international,
            onChanged: (value) => _set(() => _international = value),
          ),
        ],
      ),
      const SizedBox(height: RidgeSpace.l),
      RidgeButton(
        label: widget.action,
        expand: true,
        onPressed: _isNew == null || _faculty == null ? null : _done,
      ),
    ],
  );
}

/// Paper with a line around it once it is chosen.
class _Paper extends StatelessWidget {
  const _Paper({
    required this.label,
    required this.chosen,
    required this.onTap,
    required this.child,
  });

  final String label;
  final bool chosen;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final still = context.reduceMotion;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: chosen,
      child: RidgePress(
        label: label,
        onTap: onTap,
        focusRadius: RidgeRadius.card,
        child: AnimatedContainer(
          duration: still ? Duration.zero : RidgeMotion.quick,
          foregroundDecoration: ShapeDecoration(
            shape: ridgeShape(
              RidgeRadius.card,
              side: BorderSide(
                color: chosen ? c.link : c.line,
                width: chosen ? 2.4 : 1,
              ),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(
            color: c.surface,
            shape: ridgeShape(RidgeRadius.card),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.detail,
    required this.picture,
    required this.chosen,
    required this.onTap,
  });

  final String label;
  final String detail;
  final StartTask picture;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Paper(
    label: '$label. $detail',
    chosen: chosen,
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StartScene(picture, height: 104, bag: false),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(label, style: context.type.lead)),
                  _Mark(chosen),
                ],
              ),
              const SizedBox(height: 2),
              Text(detail, style: context.type.meta),
            ],
          ),
        ),
      ],
    ),
  );
}

class _FacultyChoice extends StatelessWidget {
  const _FacultyChoice(
    this.faculty, {
    required this.chosen,
    required this.onTap,
  });

  final StartFaculty faculty;
  final bool chosen;
  final VoidCallback onTap;

  /// A picture that courses of the faculty have, on a pigment of its own.
  (Subject, RidgeHue) get _look => switch (faculty) {
    StartFaculty.commerce => (Subject.accounting, RidgeHue.kelp),
    StartFaculty.engineering => (Subject.civilEngineering, RidgeHue.atlantic),
    StartFaculty.health => (Subject.health, RidgeHue.disa),
    StartFaculty.humanities => (Subject.languages, RidgeHue.erica),
    StartFaculty.law => (Subject.law, RidgeHue.protea),
    StartFaculty.science => (Subject.chemistry, RidgeHue.fynbos),
  };

  @override
  Widget build(BuildContext context) {
    final (subject, hue) = _look;
    return _Paper(
      label: faculty.name,
      chosen: chosen,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            ClipPath(
              clipper: ShapeBorderClipper(shape: ridgeShape(RidgeRadius.tile)),
              child: SizedBox.square(
                dimension: 44,
                child: CustomPaint(
                  painter: SubjectPainter(
                    subject,
                    variant: 0,
                    ground: context.rc.paint(hue).solid,
                    dark: context.isNight,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(faculty.name, style: context.type.label)),
          ],
        ),
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark(this.on);

  final bool on;

  @override
  Widget build(BuildContext context) => Icon(
    on ? PhosphorIconsFill.checkCircle : PhosphorIconsRegular.circle,
    size: 22,
    color: on ? context.rc.link : context.rc.ink3,
  );
}
