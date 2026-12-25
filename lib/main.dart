import 'package:material_ui/material_ui.dart';

import 'api/transport/request_log.dart';
import 'app/campus_bootstrap.dart';

export 'app/campus_bootstrap.dart';
export 'app/ridge_shell.dart' show CampusShell;
export 'app/ridge_app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  logStart();
  runApp(const CampusBootstrap());
}
