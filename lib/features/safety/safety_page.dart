import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';

class SafetyPage extends StatefulWidget {
  const SafetyPage({super.key});

  @override
  State<SafetyPage> createState() => _SafetyPageState();
}

class _SafetyPageState extends State<SafetyPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController hold = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  final List<Timer> haptics = [];
  bool complete = false;

  @override
  void initState() {
    super.initState();
    hold.addStatusListener((s) {
      if (s == AnimationStatus.completed && !complete) {
        complete = true;
        cancelTimers();
        HapticFeedback.heavyImpact();
        openLink(context, 'tel:0216502222');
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
    complete = false;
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
    if (!complete) {
      hold.animateBack(
        0,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> confirm() async {
    final call = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Call Campus Protection?'),
        content: const Text('Open your dialler for 021 650 2222.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Open dialler'),
          ),
        ],
      ),
    );
    if (call == true && mounted) openLink(context, 'tel:0216502222');
  }

  @override
  void dispose() {
    cancelTimers();
    hold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: RidgeColors.safetyBackground,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 12, 28, 28),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: RidgeRoundButton(
                      icon: PhosphorIconsRegular.x,
                      label: 'Close safety',
                      onTap: () => Navigator.pop(context),
                      color: RidgeColors.cream,
                      background: Colors.white.withValues(alpha: .08),
                    ),
                  ),
                  const SizedBox(height: 36),
                  const Icon(
                    PhosphorIconsRegular.shieldCheck,
                    color: RidgeColors.cream,
                    size: 30,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'We’re here for you.',
                    style: RidgeType.display(34, color: RidgeColors.cream),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Campus Protection Services\n24 hours a day, every day.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.6,
                      color: RidgeColors.cream.withValues(alpha: .7),
                    ),
                  ),
                  const SizedBox(height: 42),
                  Semantics(
                    label: 'Call Campus Protection Services. Hold for 1.2 seconds or double tap to confirm.',
                    button: true,
                    onTap: confirm,
                    child: ExcludeSemantics(
                      child: GestureDetector(
                        onTap: MediaQuery.accessibleNavigationOf(context)
                            ? confirm
                            : null,
                        child: Listener(
                          onPointerDown:
                              MediaQuery.accessibleNavigationOf(context)
                              ? null
                              : (_) => start(),
                          onPointerUp: (_) => stop(),
                          onPointerCancel: (_) => stop(),
                          onPointerMove: (event) {
                            if (!(const Rect.fromLTWH(
                              0,
                              0,
                              220,
                              220,
                            )).contains(event.localPosition)) {
                              stop();
                            }
                          },
                          child: AnimatedBuilder(
                            animation: hold,
                            builder: (context, _) => CustomPaint(
                              painter: _HoldRing(hold.value),
                              child: Container(
                                width: 220,
                                height: 220,
                                padding: const EdgeInsets.all(28),
                                child: Container(
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: RidgeColors.safetyRed,
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        PhosphorIconsRegular.phone,
                                        color: Colors.white,
                                        size: 34,
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        hold.value > 0
                                            ? 'Keep holding'
                                            : 'Hold to call',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 17,
                                          fontWeight: FontWeight.w600,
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
                  const SizedBox(height: 22),
                  Text(
                    'Hold for 1.2 seconds. Release to cancel.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: RidgeColors.cream.withValues(alpha: .6),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: confirm,
                    child: const Text(
                      '021 650 2222',
                      style: TextStyle(
                        color: RidgeColors.cream,
                        fontFamily: 'GeistMono',
                        fontSize: 17,
                      ),
                    ),
                  ),
                  const SizedBox(height: 35),
                  Text(
                    'Your dialler opens when the ring is full. Tell the operator your location.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: RidgeColors.cream.withValues(alpha: .65),
                    ),
                  ),
                  const SizedBox(height: 22),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: RidgeColors.cream,
                      side: BorderSide(
                        color: RidgeColors.cream.withValues(alpha: .2),
                      ),
                    ),
                    onPressed: () => openLink(
                      context,
                      'https://uct.ac.za/students/support-health-wellness/student-wellness-service',
                    ),
                    icon: const Icon(PhosphorIconsRegular.heart, size: 18),
                    label: const Text('Student wellness & support ↗'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _HoldRing extends CustomPainter {
  const _HoldRing(this.value);

  final double value;

  @override
  void paint(Canvas c, Size s) {
    final r = (Offset.zero & s).deflate(7);
    c.drawOval(
      r,
      Paint()
        ..color = Colors.white.withValues(alpha: .1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
    c.drawArc(
      r,
      -math.pi / 2,
      2 * math.pi * value,
      false,
      Paint()
        ..color = RidgeColors.safetyRed
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _HoldRing old) => old.value != value;
}
