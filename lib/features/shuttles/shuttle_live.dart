import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ridge_components.dart';

/// Only an open, foreground shuttle screen polls. The minute tick also keeps
/// countdowns current when this screen is opened outside the main shell.
mixin ShuttleLive<T extends StatefulWidget> on State<T> {
  Timer? _ticker;
  Timer? _poller;
  AppLifecycleListener? _lifecycle;
  bool refreshing = false;

  /// The student asked for this refresh, so it shows itself. Routine checks
  /// stay out of the way.
  bool refreshAsked = false;

  Future<void> updateTimetables({bool force = false});

  /// What the last update could not get, for a page whose update goes on past
  /// a failure instead of throwing it.
  Object? get updateTrouble => null;

  /// A page that an open item covers is still the current route, but its
  /// tickers are off.
  bool get _visible =>
      mounted &&
      TickerMode.valuesOf(context).enabled &&
      (WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState ==
              AppLifecycleState.resumed) &&
      ModalRoute.of(context)?.isCurrent != false;

  void _poll() {
    _poller = Timer(const Duration(minutes: 5), () {
      if (_visible) {
        refresh();
      } else if (mounted) {
        _poll();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (mounted) {
          setState(() {});
          if (_visible) refresh();
        }
      },
    );
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_visible) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) refresh();
    });
  }

  Future<void> refresh({bool force = false}) async {
    if (refreshing) {
      if (force && !refreshAsked) setState(() => refreshAsked = true);
      return;
    }

    _poller?.cancel();
    setState(() {
      refreshing = true;
      refreshAsked = force;
    });
    try {
      await updateTimetables(force: force);
      if (mounted) _answer(updateTrouble);
    } catch (error) {
      if (mounted) _answer(error);
    } finally {
      if (mounted) {
        setState(() => refreshing = refreshAsked = false);
        _poll();
      }
    }
  }

  /// The times on the page stay, and say themselves how old they are. Only
  /// somebody who asked for newer ones is waiting for an answer.
  void _answer(Object? trouble) {
    if (trouble == null || !refreshAsked) return;
    showRidgeTrouble(context, trouble, onRetry: () => refresh(force: true));
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _poller?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }
}
