import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Only an open, foreground shuttle screen polls. The minute tick also keeps
/// countdowns current when this screen is opened outside the main shell.
mixin ShuttleLive<T extends StatefulWidget> on State<T> {
  Timer? _ticker;
  Timer? _poller;
  AppLifecycleListener? _lifecycle;
  bool refreshing = false;
  String? refreshError;

  Future<void> updateTimetables({bool force = false});

  bool get _visible =>
      mounted &&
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
          if (ModalRoute.of(context)?.isCurrent != false) refresh();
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
    if (refreshing) return;

    _poller?.cancel();
    setState(() {
      refreshing = true;
      refreshError = null;
    });
    try {
      await updateTimetables(force: force);
    } catch (_) {
      if (mounted) {
        refreshError = 'Couldn’t connect. Showing the saved timetable.';
      }
    } finally {
      if (mounted) {
        setState(() => refreshing = false);
        _poll();
      }
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _poller?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }
}
