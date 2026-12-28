import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/amathuba/course_tools_models.dart';
import 'package:ridge/features/amathuba/amathuba_account.dart';
import 'package:ridge/features/amathuba/assignments/learning_file_row.dart';
import 'package:ridge/features/amathuba/files_saved.dart';
import 'package:ridge/features/amathuba/forget_amathuba.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/amathuba_fixtures.dart';

/// Campus time.
final _now = DateTime.utc(2026, 10, 20, 16, 10);
const _shelf = FileShelf.assignments;

/// A connection of the student with this number.
Future<AmathubaClient> _signedIn(int student) => learningClient(
  (request) async => request.url.path.endsWith('/users/whoami')
      ? learningResponse({'Identifier': '$student'})
      : http.Response('', 404),
);

Future<List<String>> _kept() async => [
  for (final key in (await SharedPreferences.getInstance()).getKeys())
    if (key.startsWith('amathuba.filesSaved')) key,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('What is remembered', () {
    late AmathubaAccount account;
    late FilesSaved files;

    setUp(() async {
      account = AmathubaAccount();
      files = FilesSaved(account: account);
      await account.identify(await _signedIn(1));
      await files.load();
    });

    Future<void> save(String id, {String? student = '1'}) =>
        files.add(_shelf, id, _now, student: student);

    test('is the number of a file and the day, and nothing else', () async {
      await save('731');
      expect(files.day(_shelf, '731'), DateTime(2026, 10, 20));
      // A file of an announcement can have the same number.
      expect(files.day(FileShelf.announcements, '731'), isNull);

      final kept = await SharedPreferences.getInstance();
      expect(
        kept.getString('amathuba.filesSaved.v2.1'),
        '{"assignments/731":"2026-10-20"}',
      );
    });

    test('is not there for another student on the same phone', () async {
      await save('731');
      final ended = account.ended();
      expect(files.day(_shelf, '731'), isNull);
      await ended;
      await account.identify(await _signedIn(2), again: true);
      await files.load();
      expect(files.day(_shelf, '731'), isNull);
      await save('12', student: '2');

      await account.ended();
      await account.identify(await _signedIn(1), again: true);
      await files.load();
      expect(files.day(_shelf, '731'), isNotNull);
      expect(files.day(_shelf, '12'), isNull);
    });

    test(
      'is nothing when somebody else signed in while it was saved',
      () async {
        final student = files.student;
        await account.ended();
        await account.identify(await _signedIn(2), again: true);
        await save('731', student: student);
        expect(files.day(_shelf, '731'), isNull);
        expect(await _kept(), isEmpty);

        // Nor while nobody is connected.
        await account.ended();
        await save('731', student: files.student);
        expect(await _kept(), isEmpty);
      },
    );

    test('is only the newest few hundred', () async {
      for (var id = 1; id <= 305; id++) {
        await save('$id');
      }
      await save('6');
      await save('306');
      expect(files.day(_shelf, '5'), isNull);
      expect(files.day(_shelf, '6'), isNotNull);
      expect(files.day(_shelf, '7'), isNull);
      expect(files.day(_shelf, '306'), isNotNull);
    });
  });

  test('Nothing is left after signing out', () async {
    SharedPreferences.setMockInitialValues({
      'amathuba.account.v1': '1',
      'amathuba.filesSaved.v2.1': '{"assignments/731":"2026-10-12"}',
      'amathuba.filesSaved.v2.2': '{"assignments/5":"2026-10-12"}',
    });
    final files = FilesSaved.instance;
    await files.load();
    expect(files.day(_shelf, '731'), isNotNull);

    await forgetAmathuba();
    expect(files.day(_shelf, '731'), isNull);
    expect(await _kept(), isEmpty);
  });

  testWidgets('A row says on which day, and still fetches the file again', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'amathuba.account.v1': '1',
      'amathuba.filesSaved.v2.1': '{"assignments/731":"2026-10-12"}',
    });
    const channel = MethodChannel('ridge/session');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'saveMailAttachment' ? true : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    var fetched = 0;
    final client = (await tester.runAsync(
      () => learningClient((request) async {
        if (!request.url.path.endsWith('/file')) return http.Response('', 404);
        fetched++;
        return http.Response.bytes(
          [1, 2, 3],
          200,
          headers: {'content-type': 'application/octet-stream'},
        );
      }),
    ))!;
    final clock = CampusClock()..value = _now;
    addTearDown(clock.dispose);
    await tester.pumpWidget(
      ClockScope(
        clock: clock,
        child: MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: Scaffold(
            body: LearningFileRow(
              file: LearningFile.fromJson(const {
                'FileId': 731,
                'FileName': 'brief.docx',
                'Size': 2048,
              }),
              client: client,
              path: () async => '/d2l/api/le/1.82/1/dropbox/folders/2/file',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('DOCX · 2 KB · Saved 12 Oct'), findsOneWidget);

    await tester.tap(find.text('brief.docx'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 4)),
      );
    }
    await tester.pumpAndSettle();
    expect(fetched, 1);
    expect(find.text('DOCX · 2 KB · Saved today'), findsOneWidget);
  });
}
