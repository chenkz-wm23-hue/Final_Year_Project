import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:final_year_project/app.dart';
import 'package:final_year_project/business_logic/expense_validation.dart';
import 'package:final_year_project/config/supabase_config.dart';
import 'package:final_year_project/data/repositories/supabase_expense_repository.dart';
import 'package:final_year_project/presentation/screens/dashboard_screen.dart';
import 'package:final_year_project/presentation/state/expense_store.dart';
import 'package:final_year_project/presentation/widgets/delete_account_dialog.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('account deletion requires a password and clears the session', (
    tester,
  ) async {
    final client = SupabaseClient(
      SupabaseConfig.url,
      SupabaseConfig.publishableKey,
      authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
    );
    addTearDown(client.dispose);
    await expectLater(
      client.functions.invoke('delete-account', body: {'password': 'unused'}),
      throwsA(
        isA<FunctionException>().having((error) => error.status, 'status', 401),
      ),
    );
    final random = Random.secure();
    final password =
        'Qd!4${List.generate(24, (_) => random.nextInt(36).toRadixString(36)).join()}';
    final email =
        'delete-account-qa-${DateTime.now().microsecondsSinceEpoch}@example.org';
    final result = await client.auth.signUp(
      email: email,
      password: password,
      data: {
        'full_name': 'Account Deletion Emulator QA',
        'onboarding_skipped': true,
      },
    );
    final owner = result.user!.id;
    debugPrint('DELETE ACCOUNT QA USER $owner');
    expect(result.session, isNotNull);
    addTearDown(() async {
      if (client.auth.currentUser?.id != owner) return;
      await client.from('transactions').delete().eq('user_id', owner);
      await client.storage.from(SupabaseExpenseRepository.receiptBucket).remove(
        [
          '$owner/delete-account-receipt.png',
          '$owner/delete-account-orphan.png',
        ],
      );
      await client.auth.signOut();
    });

    Future<void> waitFor(Finder target) async {
      for (var i = 0; i < 280 && target.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(target, findsOneWidget);
      await tester.pumpAndSettle();
    }

    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(SmartExpenseApp(client: client));
    final dashboard = find.byType(DashboardScreen);
    await waitFor(dashboard);
    final store = ExpenseScope.of(tester.element(dashboard));
    final repository = store.repository as SupabaseExpenseRepository;
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Wl/a8sAAAAASUVORK5CYII=',
    );
    final receiptPath = await repository.uploadReceipt(
      'delete-account-receipt',
      png,
    );
    await repository.uploadReceipt('delete-account-orphan', png);
    await store.setBudget(10);
    await store.saveSavingGoal('QA savings goal', 100, 10);
    await store.save(
      description: 'QA receipt expense',
      amount: 20,
      date: expenseToday(),
      category: 'Food',
      income: false,
      receiptPath: receiptPath,
    );
    expect(await repository.downloadReceipt(receiptPath), png);
    expect(store.riskAlerts, isNotEmpty);
    debugPrint(
      'DELETE ACCOUNT DATA READY: attached and unlinked receipts, expenses, budget, savings goal and alerts',
    );

    await tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Profile'),
      ),
    );
    final dialog = find.byType(DeleteAccountDialog);
    final deleteTile = find.widgetWithText(ListTile, 'Delete account');
    final deleteButton = find.widgetWithText(FilledButton, 'Delete account');
    await tester.scrollUntilVisible(deleteTile, 200);
    await tap(deleteTile);
    await tap(find.text('Cancel'));
    expect(dialog, findsNothing);
    expect(client.auth.currentUser!.id, owner);

    await tap(deleteTile);
    await tap(deleteButton);
    expect(find.text('Enter your current password'), findsOneWidget);
    final field = find.descendant(
      of: dialog,
      matching: find.byType(TextFormField),
    );
    Future<void> enterPassword(String value) async {
      await tap(field);
      await tester.enterText(field, value);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextFormField>(field).controller!.text == value,
        isTrue,
      );
    }

    await enterPassword('incorrect-password');
    await tap(deleteButton);
    await waitFor(find.text('Incorrect password. Please try again.'));
    expect(client.auth.currentUser!.id, owner);
    expect(await repository.downloadReceipt(receiptPath), png);
    expect(await client.from('transactions').select('id'), hasLength(1));
    debugPrint('DELETE ACCOUNT CANCEL AND WRONG PASSWORD PASS');

    await enterPassword(password);
    await tap(deleteButton);
    await waitFor(find.text('Get started'));
    expect(client.auth.currentSession, isNull);
    expect(dashboard, findsNothing);
    await expectLater(
      client.auth.signInWithPassword(email: email, password: password),
      throwsA(isA<AuthException>()),
    );
    expect(tester.takeException(), isNull);
    debugPrint(
      'DELETE ACCOUNT PASS: welcome screen, cleared session and rejected login',
    );
    await tester.pumpWidget(const SizedBox());
  });
}
