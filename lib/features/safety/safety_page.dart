import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/live/official_pages.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';

// Every number and link here was read on the page named beside it on
// 22 December 2026. Look there again before changing one.

/// "All hours": https://www.uct.ac.za/dsa/health-and-wellbeing/emergencies and
/// https://uct.ac.za/international/student-support/health-and-safety-uct
/// UCT also prints 080 650 2222 as its toll-free number, on the first of these.
const _protection = (number: '021 650 2222', link: 'tel:0216502222');

const _elsewhere = [
  // "For any emergency within the Western Cape dial 112 from a cellphone":
  // https://www.westerncape.gov.za/files/wcg-blob-files?file=2024-10/emergency-number-disaster-management-section.pdf&type=file
  (number: '112', name: 'Ambulance, police or fire'),
  // https://www.capetown.gov.za/city-connect/report/report-an-emergency/emergency-contact-numbers/
  (number: '021 480 7700', name: 'City of Cape Town emergencies'),
];

/// Not buttons: the province gives 10177 for landlines (the document above),
/// and UCT gives 10111 for landlines:
/// https://www.news.uct.ac.za/article/-2026-01-15-essential-and-emergency-contacts
const _landline = [
  (number: '10177', name: 'Ambulance'),
  (number: '10111', name: 'Police'),
];

typedef _Help = ({String title, String? number, String detail, String link});

final List<_Help> _support = [
  // Open 24 hours. Toll-free "from a Telkom line" only, so it is not called
  // free: https://www.uct.ac.za/dsa/health-and-wellbeing/emergencies
  (
    title: 'UCT Student Careline',
    number: '0800 24 25 26',
    detail: 'day and night',
    link: 'tel:0800242526',
  ),
  (
    title: 'Or let the Careline call you',
    number: 'SMS 31393',
    detail: '',
    link: 'sms:31393',
  ),
  // "24/7 Sexual Assault Emergency Standby Number":
  // https://uct.ac.za/oic/contact-us
  (
    title: 'Sexual assault support',
    number: '072 393 7824',
    detail: 'UCT, day and night',
    link: 'tel:0723937824',
  ),
  // The Student Wellness Service's own section. The older address,
  // /dsa/student-wellness-services, answers "Access denied".
  (
    title: 'Student Wellness Service',
    number: null,
    detail: 'Counselling and clinics, on UCT’s site',
    link: OfficialPage.wellness.address,
  ),
];

/// Campus Protection, for someone frightened, in the dark, with one hand.
///
/// Always dark, whatever the appearance, so it does not light up a face. The
/// call is the biggest thing here; everything else is one quiet tap below it.
class SafetyPage extends StatefulWidget {
  const SafetyPage({super.key});

  @override
  State<SafetyPage> createState() => _SafetyPageState();
}

class _SafetyPageState extends State<SafetyPage>
    with SingleTickerProviderStateMixin {
  static final _byDay = ridgeTheme(Brightness.dark, colors: RidgeColors.safety);

  late final AnimationController hold = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  final List<Timer> haptics = [];

  /// Turning the phone moves the control, even under a finger.
  final control = GlobalKey();
  bool complete = false;

  @override
  void initState() {
    super.initState();
    hold.addStatusListener((s) {
      if (s == AnimationStatus.completed && !complete) {
        setState(() => complete = true);
        cancelTimers();
        HapticFeedback.heavyImpact();
        openLink(context, _protection.link);
      }
    });
  }

  void cancelTimers() {
    for (final timer in haptics) {
      timer.cancel();
    }
    haptics.clear();
  }

  void start() {
    setState(() => complete = false);
    HapticFeedback.lightImpact();
    hold.forward(from: 0);
    for (final ms in [400, 800]) {
      haptics.add(
        Timer(Duration(milliseconds: ms), HapticFeedback.mediumImpact),
      );
    }
  }

  void stop() {
    cancelTimers();
    // A finished hold has opened the dialler. The ring empties for next time.
    if (complete) setState(() => complete = false);
    if (hold.value == 0) return;
    hold.animateBack(
      0,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> confirm(BuildContext context) async {
    final call = await showRidgeConfirm(
      context,
      title: 'Call Campus Protection?',
      message:
          'Your phone app opens with ${_protection.number}. Tap call there.',
      confirm: 'Open phone app',
      danger: true,
    );
    if (call && context.mounted) await openLink(context, _protection.link);
  }

  @override
  void dispose() {
    cancelTimers();
    hold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: context.isNight ? Theme.of(context) : _byDay,
    child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: RidgeColors.safetyBackground,
        body: SafeArea(
          left: false,
          right: false,
          child: LayoutBuilder(
            builder: (context, box) {
              // The call and its alternatives beside each other when there is
              // width for it, so none of them needs a scroll.
              final beside = box.maxWidth >= 600;
              final diameter = beside
                  ? math
                        .min(box.maxWidth * .38, box.maxHeight - 128)
                        .clamp(160.0, 380.0)
                  : math
                        .min(box.maxWidth - 72, box.maxHeight * .37)
                        .clamp(180.0, 300.0);
              final call = Column(
                children: [
                  _control(context, diameter),
                  const SizedBox(height: RidgeSpace.m),
                  Text(
                    'Keep your finger down until the ring closes. Let go to cancel.',
                    textAlign: TextAlign.center,
                    style: context.type.meta,
                  ),
                ],
              );
              final others = [
                _TapToCall(onTap: () => confirm(context)),
                const SizedBox(height: RidgeSpace.m),
                const _OtherNumbers(),
              ];
              return ListView(
                padding: ridgeGutters(
                  context,
                  max: beside ? 960 : 480,
                ).copyWith(top: RidgeSpace.s, bottom: RidgeSpace.xl),
                children: [
                  _header(context),
                  SizedBox(height: beside ? RidgeSpace.s : box.maxHeight * .03),
                  if (beside)
                    Row(
                      children: [
                        Expanded(child: call),
                        const SizedBox(width: RidgeSpace.xxl),
                        Expanded(child: Column(children: others)),
                      ],
                    )
                  else ...[
                    call,
                    SizedBox(height: box.maxHeight * .025),
                    ...others,
                  ],
                  SizedBox(height: beside ? RidgeSpace.xl : RidgeSpace.m),
                  RidgeColumns(
                    flow: true,
                    maxColumns: 2,
                    gap: beside ? RidgeSpace.xxl : RidgeSpace.m,
                    runGap: RidgeSpace.m,
                    children: const [_WhatToSay(), _Support()],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );

  Widget _header(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(top: RidgeSpace.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                // Large already. The room belongs to the call.
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.1,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Campus Protection', style: context.type.title),
                  ),
                ),
              ),
              const SizedBox(height: RidgeSpace.xs),
              Text(
                'Here day and night, every day.',
                style: context.type.body.copyWith(color: context.rc.ink2),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(width: RidgeSpace.m),
      RidgeRoundButton(
        icon: PhosphorIconsRegular.x,
        label: 'Close safety',
        onTap: () => Navigator.pop(context),
        background: Colors.white.withValues(alpha: .1),
      ),
    ],
  );

  Widget _control(BuildContext context, double diameter) {
    final assisted = MediaQuery.accessibleNavigationOf(context);
    return Semantics(
      key: control,
      container: true,
      label: 'Call Campus Protection. Double tap, then confirm the call.',
      button: true,
      onTap: () => confirm(context),
      child: ExcludeSemantics(
        child: GestureDetector(
          onTap: assisted ? () => confirm(context) : null,
          child: Listener(
            onPointerDown: assisted ? null : (_) => start(),
            onPointerUp: (_) => stop(),
            onPointerCancel: (_) => stop(),
            onPointerMove: (event) {
              if (!(Offset.zero & Size.square(diameter)).contains(
                event.localPosition,
              )) {
                stop();
              }
            },
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: hold,
                builder: (context, _) => CustomPaint(
                  painter: _HoldRing(hold.value),
                  child: SizedBox.square(
                    dimension: diameter,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            PhosphorIconsFill.phone,
                            color: Colors.white,
                            size: diameter * .24,
                          ),
                          SizedBox(height: diameter * .035),
                          SizedBox(
                            width: diameter * .64,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                complete
                                    ? 'Opening your phone app'
                                    : hold.value > 0
                                    ? 'Keep holding'
                                    : 'Hold to call',
                                style: context.type.heading.copyWith(
                                  color: Colors.white,
                                ),
                              ),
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
        ),
      ),
    );
  }
}

/// The same call without the hold: for a screen reader, a shaking hand, or
/// anyone who would rather tap.
class _TapToCall extends StatelessWidget {
  const _TapToCall({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => RidgePress(
    onTap: onTap,
    depth: .985,
    child: Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: ShapeDecoration(
        color: Colors.white,
        shape: ridgeShape(RidgeRadius.control),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              'Or tap to call',
              style: context.type.lead.copyWith(
                color: RidgeColors.safetyBackground,
              ),
            ),
          ),
          const SizedBox(width: RidgeSpace.m),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                _protection.number,
                style: RidgeType.figure(
                  21,
                  color: RidgeColors.safetyBackground,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Help that is not from UCT, one tap from the dialler.
class _OtherNumbers extends StatelessWidget {
  const _OtherNumbers();

  @override
  Widget build(BuildContext context) {
    final tiles = [
      for (final (:number, :name) in _elsewhere)
        RidgePress(
          onTap: () => openLink(context, 'tel:${number.replaceAll(' ', '')}'),
          label: 'Call $name, $number',
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
            decoration: ShapeDecoration(
              color: Colors.white.withValues(alpha: .1),
              shape: ridgeShape(RidgeRadius.control),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(number, style: context.type.figure(24)),
                ),
                const SizedBox(height: 3),
                Text(name, style: context.type.meta),
              ],
            ),
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Large text gives each number a line of its own.
        if (MediaQuery.textScalerOf(context).scale(16) > 21)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: RidgeSpace.s,
            children: tiles,
          )
        else
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: RidgeSpace.m,
              children: [
                Expanded(flex: 5, child: tiles.first),
                Expanded(flex: 6, child: tiles.last),
              ],
            ),
          ),
        const SizedBox(height: RidgeSpace.m),
        const _Landline(),
      ],
    );
  }
}

/// A quiet surface on the dark page. Not a button by itself.
class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.padding = const EdgeInsets.all(16)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    padding: padding,
    decoration: ShapeDecoration(
      color: Colors.white.withValues(alpha: .06),
      shape: ridgeShape(RidgeRadius.card),
    ),
    child: child,
  );
}

/// The numbers for a phone on a wall, which this phone cannot dial.
class _Landline extends StatelessWidget {
  const _Landline();

  @override
  Widget build(BuildContext context) => _Panel(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('From a landline', style: context.type.label),
        const SizedBox(height: RidgeSpace.xs),
        Wrap(
          spacing: RidgeSpace.xl,
          runSpacing: RidgeSpace.xs,
          children: [
            for (final (:number, :name) in _landline)
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: number, style: context.type.figure(18)),
                    TextSpan(text: '  $name', style: context.type.meta),
                  ],
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

/// What the person who answers needs first.
class _WhatToSay extends StatelessWidget {
  const _WhatToSay();

  static const _places = [
    ('Building', PhosphorIconsFill.buildings),
    ('Floor', PhosphorIconsFill.stairs),
    ('Nearest road', PhosphorIconsFill.signpost),
  ];

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(10) > 14;
    final places = [
      for (final (name, icon) in _places)
        Flex(
          direction: large ? Axis.horizontal : Axis.vertical,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 24, color: context.rc.ink2),
            const SizedBox.square(dimension: 6),
            Flexible(
              child: Text(
                name,
                textAlign: TextAlign.center,
                style: context.type.label,
              ),
            ),
          ],
        ),
    ];
    return _Panel(
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Say where you are first',
                style: context.type.heading,
              ),
            ),
            const SizedBox(height: 14),
            if (large)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: RidgeSpace.s,
                children: places,
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [for (final place in places) Expanded(child: place)],
              ),
          ],
        ),
      ),
    );
  }
}

/// Someone to talk to, when nobody needs to come running.
class _Support extends StatelessWidget {
  const _Support();

  @override
  Widget build(BuildContext context) => _Panel(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Semantics(
            header: true,
            child: Text('If you want to talk', style: context.type.heading),
          ),
        ),
        for (final (index, help) in _support.indexed) ...[
          if (index > 0)
            Divider(
              indent: RidgeSpace.l,
              color: Colors.white.withValues(alpha: .1),
            ),
          _SupportRow(help),
        ],
      ],
    ),
  );
}

class _SupportRow extends StatelessWidget {
  const _SupportRow(this.help);

  final _Help help;

  @override
  Widget build(BuildContext context) => RidgePress(
    depth: .985,
    onTap: () => openLink(context, help.link),
    child: Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(help.title, style: context.type.lead),
                Text.rich(
                  TextSpan(
                    children: [
                      if (help.number case final number?)
                        TextSpan(
                          text: '$number  ',
                          style: context.type.figure(18),
                        ),
                      TextSpan(text: help.detail),
                    ],
                  ),
                  style: context.type.meta,
                ),
              ],
            ),
          ),
          const SizedBox(width: RidgeSpace.m),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: .1),
            ),
            child: Icon(
              switch (Uri.parse(help.link).scheme) {
                'tel' => PhosphorIconsFill.phone,
                'sms' => PhosphorIconsFill.chatCircleText,
                _ when linkLeaves(Uri.parse(help.link)) =>
                  PhosphorIconsRegular.arrowUpRight,
                _ => PhosphorIconsRegular.caretRight,
              },
              size: 19,
              color: Colors.white,
            ),
          ),
        ],
      ),
    ),
  );
}

/// A red disc inside a white ring that closes while the finger stays down.
class _HoldRing extends CustomPainter {
  const _HoldRing(this.value);

  final double value;

  static const _stroke = 11.0;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = (Offset.zero & size).deflate(_stroke / 2);
    final center = size.center(Offset.zero);
    // Sinks a little under the finger, like a real button.
    final radius = size.width / 2 - _stroke - 9 - 4 * math.min(1, value * 6);
    canvas
      ..drawCircle(center, radius, Paint()..color = RidgeColors.safetyRed)
      ..drawOval(
        ring,
        Paint()
          ..color = Colors.white.withValues(alpha: .16)
          ..style = PaintingStyle.stroke
          ..strokeWidth = _stroke,
      );
    if (value == 0) return;
    canvas.drawArc(
      ring,
      -math.pi / 2,
      2 * math.pi * value,
      false,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _HoldRing old) => old.value != value;
}
