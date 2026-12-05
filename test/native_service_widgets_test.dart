import 'package:ridge/api/library/library_client.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/services/uct_products.dart';
import 'package:ridge/features/services/faq_page.dart';
import 'package:ridge/features/services/library_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'support/campus_snapshots.dart';

void main() {
  useCampusSnapshots();
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<CampusStore> store() async {
    SharedPreferences.setMockInitialValues({});
    final value = CampusStore(
      await SharedPreferences.getInstance(),
      portal: StudentPortal(
        client: MockClient((_) async => http.Response('', 503)),
        cookieReader: () async => '',
      ),
    );
    await value.load();
    return value;
  }

  testWidgets(
    'Financial aid uses native search, answer expansion and persistent bookmarks',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final data = (await tester.runAsync(store))!;
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: FinancialAidPage(store: data),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(WebViewWidget), findsNothing);
      expect(
        find.text('1. Where can I find application details?'),
        findsOneWidget,
      );
      await tester.tap(find.text('1. Where can I find application details?'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Apply online', findRichText: true),
        findsWidgets,
      );
      await tester.tap(find.byTooltip('Save').first);
      await tester.pumpAndSettle();
      final entry = FaqEntry.parse(
        object(object(data.content.config['productContent'])['28023']),
      ).first;
      expect(data.isFavorite('faq:28023:${entry.id}'), isTrue);
      await tester.enterText(
        find.byType(TextField).first,
        'no matching question anywhere',
      );
      await tester.pumpAndSettle();
      expect(find.text('No matching answers.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      data.dispose();
    },
  );
  testWidgets(
    'Native library details preserve catalogue metadata and reading links at large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final data = (await tester.runAsync(store))!;
      final record = LibraryRecord.fromJson({
        'pnx': {
          'control': {
            'recordid': ['book-1'],
          },
          'display': {
            'title': ['Table Mountain: a natural history'],
            'creator': ['Example Author'],
            'publisher': ['UCT Press'],
            'creationdate': ['2026'],
            'type': ['book'],
          },
        },
        'delivery': {
          'bestlocation': {
            'mainLocation': 'UCT Library',
            'callNumber': 'BA 916.821',
            'availabilityStatus': 'available',
          },
          'link': [
            {
              'linkType': 'linktorsrc',
              'displayLabel': 'Read online',
              'linkURL': 'https://uct.ac.za/library/example',
            },
          ],
        },
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.dark),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: LibraryRecordPage(
              record: record,
              store: data,
              onSave: () {},
              saved: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(record.title), findsOneWidget);
      expect(find.byType(WebViewWidget), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Read online'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('BA 916.821'), findsWidgets);
      expect(find.text('Read online'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      data.dispose();
    },
  );
}
