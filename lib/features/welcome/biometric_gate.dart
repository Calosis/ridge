import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../core/device_security.dart';
import '../../core/screen_privacy.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../profile/sign_out.dart';
import '../student/student_login_page.dart';
import 'arrival_page.dart';
import 'lock_offer.dart';

/// Sits above the Navigator: pushed mail/results routes are gated as well.
///
/// Also asks once whether the student wants the lock, in a sheet over Home.
class BiometricGate extends StatefulWidget {
  const BiometricGate({
    super.key,
    required this.store,
    this.navigator,
    required this.child,
  });

  final CampusStore store;

  /// Of the pages under the gate, which cannot be found from above them.
  final GlobalKey<NavigatorState>? navigator;
  final Widget child;

  @override
  State<BiometricGate> createState() => _BiometricGateState();
}

class _BiometricGateState extends State<BiometricGate>
    with WidgetsBindingObserver {
  bool autoPrompted = false;
  Timer? autoTimer;

  /// How long Home is there by itself before the offer comes. A page that
  /// closes, or the welcome page that fades, is gone by then.
  static const _settling = Duration(milliseconds: 900);

  Timer? _offerTimer;
  bool _offering = false;

  /// The page the offer waits for.
  Route<Object?>? _inTheWay;

  /// Somebody was signed in when Ridge started, so it began without the welcome
  /// page and this is not their first minute.
  late final bool _known;

  late final Listenable _offerChanges = Listenable.merge([
    widget.store.security,
    widget.store.studentPortal,
    widget.store.personal,
    widget.store,
  ]);

  /// Signing out on the way back through UCT. The door stays shut meanwhile.
  bool _leaving = false;

  static bool get _inFront => switch (WidgetsBinding.instance.lifecycleState) {
    null || AppLifecycleState.resumed => true,
    _ => false,
  };

  /// Whether there is something of a student to hide. What is saved shows
  /// without a connection and after the session ended too, so the lock does not
  /// wait for UCT. On a new phone a student's own entries can have moved along
  /// without the sign-in.
  bool get _own =>
      widget.store.studentPortal.session != StudentSession.visitor ||
      !widget.store.personal.isVisitor;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ScreenPrivacy.instance.listen(widget.store.security.openedOutside);
    widget.store.security.check();
    _known = widget.store.studentPortal.session != StudentSession.visitor;
    _offerChanges.addListener(_considerOffer);
    _considerOffer();
  }

  @override
  void dispose() {
    autoTimer?.cancel();
    _offerTimer?.cancel();
    _offerChanges.removeListener(_considerOffer);
    ScreenPrivacy.instance.listen(null);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back after a long absence asks at once, also when the last
    // question was turned down.
    if (widget.store.security.follow(state)) {
      setState(() => autoPrompted = false);
    }
    // A face, a finger or a screen lock may have come or gone meanwhile. And a
    // question that was interrupted is asked again now.
    if (state == AppLifecycleState.resumed) {
      widget.store.security.check();
      setState(() {});
      _considerOffer();
    }
  }

  /// Whether the question about the lock is still open.
  bool get _offers {
    final CampusStore(:security, studentPortal: portal) = widget.store;
    return portal.authenticated &&
        security.available == true &&
        !security.enabled &&
        !security.asked &&
        !_leaving;
  }

  /// One first question at a time. The welcome page and entries from before the
  /// sign-in go first; whoever leaves those lying is asked at the next start.
  bool get _turn =>
      _known ||
      widget.store.welcomed && !widget.store.personal.offersVisitorItems;

  void _considerOffer() {
    if (!mounted || _offering || !_offers || !_turn) return;
    if (_offerTimer?.isActive ?? false) return;
    _offerTimer = Timer(_settling, _offerLock);
  }

  static Route<Object?>? _topOf(NavigatorState pages) {
    Route<Object?>? top;
    pages.popUntil((route) {
      top = route;
      return true;
    });
    return top;
  }

  /// Opens the offer when nothing lies over the first page: not UCT's sign-in,
  /// not another sheet. Otherwise once that has closed.
  Future<void> _offerLock() async {
    if (!mounted || _offering || !_offers || !_turn || !_inFront) return;
    final pages = widget.navigator?.currentState ?? Navigator.maybeOf(context);
    final top = pages == null ? null : _topOf(pages);
    if (pages == null || top == null) return;
    if (!top.isFirst) {
      if (_inTheWay == top) return;
      _inTheWay = top;
      top.popped.whenComplete(() {
        if (_inTheWay == top) _inTheWay = null;
        _considerOffer();
      });
      return;
    }

    _offering = true;
    final security = widget.store.security;
    final answer = await askToLock(
      pages.context,
      security: security,
      changes: _offerChanges,
      asks: () => _offers,
    );
    _offering = false;
    if (!mounted) return;
    switch (answer) {
      case LockAnswer.lock:
        showRidgeToast(context, 'Ridge now asks for ${security.way.words}.');
      case LockAnswer.noThanks:
        await security.decline();
      case null when !_offers:
        break;
      // A tapped notification closes every sheet to open its page. Nobody has
      // answered then.
      case null when !(_topOf(pages)?.isFirst ?? true):
        _considerOffer();
      // Back, a swipe or a tap beside it: no as well, and Ridge does not ask
      // twice.
      case null:
        await security.decline();
        if (!mounted) return;
        showRidgeToast(context, 'You can lock Ridge in You, under Security.');
    }
  }

  Future<void> unlock() async {
    final security = widget.store.security;
    await security.authenticate();
    if (mounted && security.interrupted) setState(() => autoPrompted = false);
  }

  /// The way back for everybody the phone does not recognise: out of UCT, which
  /// takes what is hidden here with it, and in again with the password.
  ///
  /// The lock comes off when all of that is gone, or once the password was
  /// right. Nothing opens because something went wrong on the way.
  Future<void> _throughUct() async {
    if (_leaving) return;
    setState(() => _leaving = true);
    final CampusStore(:security, studentPortal: portal) = widget.store;
    var gone = false;
    try {
      await leaveUct(context, () async {
        await widget.store.signOut();
        gone = true;
      });
      if (gone && !_own) await security.disable();
    } finally {
      if (mounted) setState(() => _leaving = false);
    }
    final pages = widget.navigator?.currentContext;
    if (_own || portal.cookiesLeft || pages == null || !pages.mounted) return;
    final result = await StudentLoginPage.open(pages, portal);
    if (result == SignInResult.signedIn && !gone) await security.disable();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.store.security,
      widget.store.studentPortal,
      widget.store.personal,
    ]),
    builder: (context, _) {
      final security = widget.store.security;
      final portal = widget.store.studentPortal;
      final locked = _own && security.enabled && security.locked;
      final shut = locked || _leaving;
      if (locked && !security.lost && !autoPrompted && _inFront) {
        autoPrompted = true;
        autoTimer = Timer(const Duration(milliseconds: 500), () {
          if (!mounted || !security.enabled || !security.locked) return;
          if (!_inFront) {
            autoPrompted = false;
          } else if (!security.busy && !_leaving) {
            unlock();
          }
        });
      }
      return Stack(
        children: [
          Offstage(offstage: shut, child: widget.child),
          // Appears at once, because it hides something. Leaves gently.
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: Duration.zero,
              reverseDuration: context.reduceMotion
                  ? Duration.zero
                  : RidgeMotion.standard,
              child: shut
                  ? _Door(
                      security: security,
                      leaving: _leaving,
                      name: portal.firstName,
                      campusLight: widget.store.campusLight,
                      onUnlock: unlock,
                      onUct: _throughUct,
                    )
                  : const IgnorePointer(child: SizedBox.shrink()),
            ),
          ),
        ],
      );
    },
  );
}

/// The locked door.
class _Door extends StatelessWidget {
  const _Door({
    required this.security,
    required this.leaving,
    required this.name,
    required this.campusLight,
    required this.onUnlock,
    required this.onUct,
  });

  final DeviceSecurity security;
  final bool leaving;
  final String? name;
  final bool campusLight;
  final VoidCallback onUnlock;
  final VoidCallback onUct;

  String get _message {
    if (leaving) return 'Signing you out of UCT first.';
    if (security.lost) {
      return 'Your phone has no screen lock any more. Sign in with UCT to '
          'open Ridge.';
    }
    if (security.trouble case final trouble?) return trouble.words;
    // Until the phone has said what it has, nothing here would be sure.
    if (security.available == null) return '';
    return '${sentenceCase(security.way.words)} opens it.';
  }

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final greeting = campusGreeting(now);
    // The phone can say nothing about its owner any more.
    final onlyUct = security.lost;
    return ArrivalPage(
      // The sky Today opens with, so unlocking only clears the way.
      date: now,
      campusLight: campusLight,
      title: switch (name) {
        null || '' => '$greeting.',
        final first => '$greeting,\n$first.',
      },
      state: 'Ridge is locked',
      message: _message,
      // The lock is where a thumb goes, so it works too.
      onMark: onlyUct || leaving || security.busy ? null : onUnlock,
      action: onlyUct ? 'Sign in with UCT' : 'Unlock Ridge',
      onAction: leaving
          ? null
          : onlyUct
          ? onUct
          : onUnlock,
      other: onlyUct ? null : 'Sign in with UCT instead',
      // The way back stays open, also when the phone's question got lost.
      onOther: leaving ? null : onUct,
    );
  }
}
