import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/features/profile/sign_out.dart';
import 'package:ridge/theme/ridge_theme.dart';

void main() {
  late List<String> log;
  setUp(() => log = []);

  AddedData data(
    String name, {
    bool exists = true,
    bool unread = false,
    bool fails = false,
  }) => AddedData(
    find: (account) async {
      if (unread) throw StateError('unreadable');
      return [if (exists) name];
    },
    delete: (account) async {
      if (fails) throw StateError('full');
      log.add('delete $name of $account');
    },
  );

  Future<void> ask(
    WidgetTester tester,
    List<AddedData> added, {
    String? account = 'student-1',
    Future<void> Function()? signOut,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => confirmSignOut(
                context,
                account: account,
                added: added,
                signOut: signOut ?? () async => log.add('sign out'),
              ),
              child: const Text('Leave'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
  }

  Future<void> deleteToo(WidgetTester tester) async {
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete and sign out'));
  }

  testWidgets('Keeps what was added unless the student says otherwise', (
    tester,
  ) async {
    await ask(tester, [data('tasks')]);
    expect(
      find.text(
        'Your tasks will be hidden, and return when you sign in again.',
      ),
      findsOne,
    );
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(log, ['sign out']);
  });

  testWidgets('Deletes for this account before it signs out', (tester) async {
    await ask(tester, [
      data('tasks'),
      data('typed-in marks', exists: false),
      data('study history'),
    ]);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(
      find.text('Your tasks and study history will be deleted for good.'),
      findsOne,
    );
    await tester.tap(find.text('Delete and sign out'));
    await tester.pumpAndSettle();
    expect(log, [
      'delete tasks of student-1',
      'delete study history of student-1',
      'sign out',
    ]);
  });

  testWidgets('An expired session has no name, and can still be cleared', (
    tester,
  ) async {
    await ask(tester, [data('tasks')], account: null);
    await deleteToo(tester);
    await tester.pumpAndSettle();
    expect(log, ['delete tasks of null', 'sign out']);
  });

  testWidgets('Offers to delete what cannot be read', (tester) async {
    await ask(tester, [data('tasks', unread: true)]);
    expect(find.textContaining('What you added will be hidden'), findsOne);
    await deleteToo(tester);
    await tester.pumpAndSettle();
    expect(log, ['delete tasks of student-1', 'sign out']);
  });

  testWidgets('Storage that never answers does not block signing out', (
    tester,
  ) async {
    await ask(tester, [
      AddedData(
        find: (_) => Completer<List<String>>().future,
        delete: (_) => Completer<void>().future,
      ),
    ]);
    expect(find.text('Sign out of UCT?'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.textContaining('What you added will be hidden'), findsOne);

    // What cannot be deleted is said, and a plain sign-out still works.
    await deleteToo(tester);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('You’re still signed in'), findsOne);
    expect(log, isEmpty);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.text('Leave'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(log, ['sign out']);
  });

  testWidgets('Stays signed in when deleting fails', (tester) async {
    await ask(tester, [data('tasks', fails: true)]);
    await deleteToo(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('You’re still signed in'), findsOne);
    expect(log, isEmpty);
    await tester.pumpAndSettle();
  });

  testWidgets('No switch without anything to delete, and Cancel stays', (
    tester,
  ) async {
    await ask(tester, [data('tasks', exists: false)]);
    expect(find.byType(Switch), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(log, isEmpty);
  });

  testWidgets('Says when Amathuba was left signed in, and tries again', (
    tester,
  ) async {
    var failing = true;
    await ask(
      tester,
      const [],
      signOut: () async {
        log.add('sign out');
        if (failing) throw StateError('no storage');
      },
    );
    await tester.tap(find.text('Sign out'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('still signed in to Amathuba'), findsOne);
    failing = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(log, ['sign out', 'sign out']);
    expect(find.textContaining('still signed in to Amathuba'), findsNothing);
  });
}
