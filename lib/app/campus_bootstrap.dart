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
  late Future<CampusStore> loading = load();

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
          body: Center(
            child: snapshot.hasError
                ? RidgeEmpty(
                    title: 'Ridge couldn’t open',
                    message: 'Your campus information didn’t load. Try again.',
                    action: RidgeButton(
                      label: 'Try again',
                      onPressed: () => setState(() => loading = load()),
                    ),
                  )
                : const RidgeLoader(),
          ),
        ),
      );
    },
  );
}
