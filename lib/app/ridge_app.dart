import 'package:material_ui/material_ui.dart';

import '../features/exams/exam_completion.dart';
import '../features/welcome/biometric_gate.dart';
import '../theme/ridge_package_theme.dart';
import '../theme/ridge_theme.dart';
import 'campus_store.dart';
import 'ridge_shell.dart';

class RidgeApp extends StatelessWidget {
  const RidgeApp({super.key, required this.store});

  final CampusStore store;

  static final _navigator = GlobalKey<NavigatorState>();
  static final _lightTheme = ridgeTheme(Brightness.light);
  static final _darkTheme = ridgeTheme(Brightness.dark);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: store.theme,
    child: CampusShell(store: store),
    builder: (context, mode, home) => MaterialApp(
      title: 'Ridge',
      navigatorKey: _navigator,
      debugShowCheckedModeBanner: false,
      theme: _lightTheme,
      darkTheme: _darkTheme,
      themeMode: mode,
      builder: (context, child) => RidgePackageTheme(
        child: ExamCelebrationScope(
          celebrations: store.examCelebrations,
          child: BiometricGate(
            store: store,
            navigator: _navigator,
            child: child!,
          ),
        ),
      ),
      home: home,
      themeAnimationDuration: RidgeMotion.sky,
    ),
  );
}
