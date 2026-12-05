import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Builds may omit third-party campus snapshots and load upstream data instead.
Future<String?> loadCampusSnapshot(AssetBundle assets, String path) async {
  try {
    return await assets.loadString(path, cache: false);
  } on FlutterError {
    return null;
  }
}
