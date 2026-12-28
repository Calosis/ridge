import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/portal/student_portal.dart';
import '../api/transport/request_log.dart';
import '../ui/campus_landscape.dart';
import '../ui/ridge_components.dart';
import 'campus_store.dart';
import 'ridge_app.dart';

class CampusBootstrap extends StatefulWidget {
  const CampusBootstrap({super.key});

  @override
  State<CampusBootstrap> createState() => _CampusBootstrapState();
}

class _CampusBootstrapState extends State<CampusBootstrap> {
  static const mark = AssetImage('assets/branding/ridge-mark.webp');

  late Future<CampusStore> loading = load();
  Timer? _patience;
  bool _held = false;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    // The phone's own start screen stays until there is a page to show. A start
    // that is done before the time is up never loads the mark.
    WidgetsBinding.instance.deferFirstFrame();
    _held = true;
    _patience = Timer(const Duration(milliseconds: 900), _showMark);
    loading.then<void>((_) => _release(), onError: (Object _) => _release());
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  /// Ridge's first page takes over from the start screen.
  void _release() {
    _patience?.cancel();
    if (!_held) return;
    _held = false;
    WidgetsBinding.instance.allowFirstFrame();
  }

  /// Goes on where the start screen stops. The picture is read before that, so
  /// that the mark doesn't blink.
  Future<void> _showMark() async {
    await precacheImage(mark, context, onError: (_, _) {});
    if (!mounted) return;
    setState(() => _slow = true);
    _release();
  }

  Future<CampusStore> load() async {
    // Who was signed in here stands somewhere else on the phone than the rest,
    // and takes about as long to read. Neither waits for the other.
    final portal = StudentPortal()..recall();
    final SharedPreferences preferences;
    try {
      preferences = await SharedPreferences.getInstance();
    } catch (_) {
      portal.dispose();
      rethrow;
    }
    if (requestLogging) {
      final saved = preferences.getKeys().map(preferences.get);
      logStep('preferences', size: saved.join().length);
    }
    final store = CampusStore(preferences, portal: portal);
    await store.load();
    logStep('everything saved');

    // The shell asks UCT about the session while it shows what is saved, and
    // the lock already knows from the saved account that there is something to
    // hide. Only Welcome, and a lock without a saved account, wait for UCT.
    if (store.welcomed &&
        (!store.security.enabled ||
            store.studentPortal.session != StudentSession.visitor)) {
      return store;
    }

    try {
      await store.studentPortal.restore().timeout(const Duration(seconds: 6));
    } catch (_) {
      /* Continue in visitor mode when offline. */
    }
    return store;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<CampusStore>(
    future: loading,
    builder: (context, snapshot) {
      if (snapshot.hasData) return RidgeApp(store: snapshot.data!);
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: RidgeApp.lightTheme,
        darkTheme: RidgeApp.darkTheme,
        home: Scaffold(
          body: snapshot.hasError
              ? Center(
                  child: RidgeEmpty(
                    title: 'Ridge couldn’t open',
                    message: 'Your campus information didn’t load. Try again.',
                    action: RidgeButton(
                      label: 'Try again',
                      onPressed: () => setState(() => loading = load()),
                    ),
                  ),
                )
              : _slow
              ? const _StartMark(_CampusBootstrapState.mark)
              : null,
        ),
      );
    },
  );
}

/// The round mark where the phone's start screen had it, and the line below it
/// as a sign that Ridge is still at work.
class _StartMark extends StatelessWidget {
  const _StartMark(this.mark);

  final ImageProvider mark;

  /// As in tools/generate_ridge_branding.py.
  static const _size = 160.0;

  @override
  Widget build(BuildContext context) {
    // Before Android 15, Ridge's page ends above the navigation bar, but the
    // start screen has its middle in the middle of the whole display.
    final view = View.of(context);
    final display = view.display.size;
    final bar =
        (display.height - view.physicalSize.height) / view.devicePixelRatio;
    final below = display.width == view.physicalSize.width && bar <= 64;
    return Padding(
      padding: EdgeInsets.only(top: below && bar > 0 ? bar : 0),
      child: Center(
        child: SizedBox.square(
          dimension: _size,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              Image(
                image: mark,
                width: _size,
                height: _size,
                filterQuality: FilterQuality.medium,
                excludeFromSemantics: true,
              ),
              const Positioned(top: _size + 24, child: RidgeLoader()),
            ],
          ),
        ),
      ),
    );
  }
}
