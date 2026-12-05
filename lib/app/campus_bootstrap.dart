import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/ridge_theme.dart';
import '../ui/campus_landscape.dart';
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
    final store = CampusStore(await SharedPreferences.getInstance());
    await store.load();

    // The shell restores the portal session while showing local content.
    // Welcome and biometric unlock still depend on the initial session check.
    if (store.welcomed && !store.security.enabled) return store;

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
        debugShowCheckedModeBanner: true,
        theme: ridgeTheme(Brightness.dark),
        home: Scaffold(
          body: Center(
            child: snapshot.hasError
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Could not load campus data.'),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => setState(() => loading = load()),
                        child: const Text('Try again'),
                      ),
                    ],
                  )
                : const RidgeLoader(),
          ),
        ),
      );
    },
  );
}
