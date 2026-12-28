import 'package:material_ui/material_ui.dart';

import '../features/exams/exam_completion.dart';
import '../features/status/status_page.dart';
import '../features/welcome/biometric_gate.dart';
import '../theme/ridge_package_theme.dart';
import '../theme/ridge_theme.dart';
import '../ui/ridge_components.dart';
import '../ui/ridge_navigation.dart';
import 'campus_store.dart';
import 'ridge_shell.dart';

class RidgeApp extends StatelessWidget {
  const RidgeApp({super.key, required this.store});

  final CampusStore store;

  static final _navigator = GlobalKey<NavigatorState>();
  static final lightTheme = ridgeTheme(Brightness.light);
  static final darkTheme = ridgeTheme(Brightness.dark);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: store.theme,
    child: CampusShell(store: store),
    builder: (context, mode, home) => MaterialApp(
      title: 'Ridge',
      navigatorKey: _navigator,
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: mode,
      builder: (context, child) => RidgePackageTheme(
        child: ExamCelebrationScope(
          celebrations: store.examCelebrations,
          child: StatusScope(
            status: store.status,
            onOpen: (context) =>
                ridgePush<void>(context, StatusPage(store: store)),
            child: BiometricGate(
              store: store,
              navigator: _navigator,
              child: child!,
            ),
          ),
        ),
      ),
      home: home,
      themeAnimationDuration: RidgeMotion.sky,
    ),
  );
}
