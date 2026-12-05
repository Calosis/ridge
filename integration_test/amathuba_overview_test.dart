// Read-only Waydroid verification using this app's own Amathuba connection.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/features/amathuba/amathuba_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_skeleton.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('live learning overview in wide and phone layouts', (
    tester,
  ) async {
    final client = AmathubaClient.instance;
    await client.restore();
    expect(
      client.connected,
      isTrue,
      reason: 'Connect Amathuba in this app first.',
    );
    final captureKey = GlobalKey();
    Future<void> capture(String name) async {
      final boundary =
          captureKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/data/user/0/za.uct.fa_uct_mobile/cache/amathuba-$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    }

    for (final phone in [false, true]) {
      // Dispose the previous root before changing the viewport and theme.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(phone ? Brightness.dark : Brightness.light),
          home: Center(
            child: SizedBox(
              width: phone ? 390 : double.infinity,
              height: phone ? 820 : double.infinity,
              child: RepaintBoundary(
                key: captureKey,
                child: AmathubaPage(client: client),
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 90; i++) {
        await tester.pump(const Duration(milliseconds: 500));
        if (find.text('Course focus').evaluate().isNotEmpty &&
            find.byType(RidgeLoadingCards).evaluate().isEmpty &&
            find.byType(CircularProgressIndicator).evaluate().isEmpty) {
          break;
        }
      }
      expect(find.text('Your learning.'), findsOneWidget);
      expect(find.text('Recent activity'), findsOneWidget);
      expect(find.text('Course focus'), findsOneWidget);
      expect(find.text('Marks & feedback'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 1));
      await capture(phone ? 'overview-phone' : 'overview-wide');
      await tester.ensureVisible(find.text('Course focus'));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      await capture(phone ? 'overview-focus-phone' : 'overview-focus-wide');
    }
  });
}
