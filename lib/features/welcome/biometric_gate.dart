import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/biometric_glyph.dart';
import '../../ui/ridge_components.dart';

/// Sits above the Navigator: pushed mail/results routes are gated as well.
class BiometricGate extends StatefulWidget {
  const BiometricGate({super.key, required this.store, required this.child});

  final CampusStore store;
  final Widget child;

  @override
  State<BiometricGate> createState() => _BiometricGateState();
}

class _BiometricGateState extends State<BiometricGate>
    with WidgetsBindingObserver {
  DateTime? backgrounded;
  bool autoPrompted = false;
  bool obscured = false;
  Timer? autoTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.store.security.check();
  }

  @override
  void dispose() {
    autoTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.store.security.enabled) {
      setState(() => obscured = state != AppLifecycleState.resumed);
    }
    // Native biometric prompts can also change the app lifecycle. They must
    // not start a new background timeout while an unlock is in progress.
    if (state == AppLifecycleState.paused && !widget.store.security.busy) {
      backgrounded = DateTime.now();
    }
    if (state == AppLifecycleState.resumed) {
      final lastBackgrounded = backgrounded;
      backgrounded = null;
      if (!widget.store.security.busy &&
          lastBackgrounded != null &&
          DateTime.now().difference(lastBackgrounded) >
              const Duration(minutes: 5)) {
        autoPrompted = false;
        widget.store.security.lock();
      }
    }
  }

  Future<void> unlock({bool enable = false}) async {
    if (enable) {
      await widget.store.security.enable();
    } else {
      await widget.store.security.authenticate();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.store.security,
      widget.store.studentPortal,
    ]),
    builder: (context, _) {
      final security = widget.store.security;
      final connected = widget.store.studentPortal.authenticated;
      final offer =
          connected &&
          security.available &&
          !security.enabled &&
          !security.asked;
      final locked = connected && security.enabled && security.locked;
      if (locked && !autoPrompted) {
        autoPrompted = true;
        autoTimer = Timer(const Duration(milliseconds: 500), () {
          if (mounted &&
              security.enabled &&
              security.locked &&
              !security.busy) {
            unlock();
          }
        });
      }
      return Stack(
        children: [
          Offstage(offstage: locked, child: widget.child),
          if (offer || locked)
            Positioned.fill(
              child: Material(
                color: context.rc.canvas,
                child: SafeArea(
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(28, 60, 28, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (locked) ...[
                            Text(
                              '${campusGreeting(ClockScope.now(context))},',
                              style: RidgeType.display(34),
                            ),
                            Text(
                              '${widget.store.studentPortal.displayName?.split(' ').first ?? 'welcome back'}.',
                              style: RidgeType.display(34),
                            ),
                            const SizedBox(height: 36),
                          ],
                          Center(
                            child: BiometricGlyph(
                              face: security.face,
                              busy: security.busy,
                              success: false,
                            ),
                          ),
                          const SizedBox(height: 35),
                          Text(
                            locked
                                ? 'Welcome back.'
                                : 'Unlock with ${security.face ? 'Face ID' : 'your fingerprint'}?',
                            textAlign: TextAlign.center,
                            style: RidgeType.display(32),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            locked
                                ? 'Unlock to get back to your day.'
                                : 'Open Ridge with ${security.face ? 'a glance' : 'a touch'} instead of signing in every time.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: context.rc.ink2,
                              height: 1.6,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 32),
                          if (!locked)
                            RidgeGroup(
                              children: [
                                RidgeRow(
                                  title: 'Your personal campus',
                                  subtitle: 'Results, mail and timetable stay behind it',
                                  icon: PhosphorIconsDuotone.shieldCheck,
                                  color: context.rc.fynbos,
                                  trailing: const SizedBox(),
                                ),
                                RidgeRow(
                                  title: 'Only on this phone',
                                  subtitle:
                                      'UCT never sees your biometric data',
                                  icon: PhosphorIconsDuotone.lockKey,
                                  color: context.rc.fynbos,
                                  trailing: const SizedBox(),
                                ),
                              ],
                            ),
                          const SizedBox(height: 32),
                          RidgeButton(
                            label: locked
                                ? 'Unlock'
                                : 'Turn on ${security.face ? 'Face ID' : 'fingerprint unlock'}',
                            loading: security.busy,
                            onPressed: () => unlock(enable: !locked),
                          ),
                          const SizedBox(height: 10),
                          TextButton(
                            onPressed: security.busy
                                ? null
                                : () async {
                                    if (locked) {
                                      await widget.store.signOut();
                                      await security.disable();
                                    } else {
                                      await security.decline();
                                    }
                                  },
                            child: Text(
                              locked ? 'Use UCT sign-in instead' : 'Not now',
                            ),
                          ),
                          if (!locked)
                            Text(
                              'You can change this any time in You → Security.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: context.rc.ink2,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (obscured && connected)
            Positioned.fill(
              child: ColoredBox(
                color: context.rc.canvas,
                child: Center(
                  child: Icon(
                    PhosphorIconsRegular.lockKey,
                    color: context.rc.ink3,
                    size: 40,
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
