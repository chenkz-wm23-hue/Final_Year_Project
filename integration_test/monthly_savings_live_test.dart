import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:final_year_project/main.dart' as app;
import 'package:final_year_project/presentation/app_shell.dart';
import 'package:final_year_project/presentation/screens/dashboard_screen.dart';
import 'package:final_year_project/presentation/screens/transaction_form_screen.dart';
import 'package:final_year_project/presentation/state/expense_store.dart';
import 'package:final_year_project/presentation/widgets/monthly_savings_card.dart';
import 'package:final_year_project/data/repositories/supabase_expense_repository.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Live monthly savings update on both screens', (tester) async {
    await app.main();
    for (var i = 0; i < 120 && find.byType(AppShell).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(
      find.byType(AppShell),
      findsOneWidget,
      reason: 'Sign in and complete setup first.',
    );
    final store = ExpenseScope.of(tester.element(find.byType(DashboardScreen)));
    expect(
      store.income,
      greaterThan(0),
      reason: 'An income is required for the expense test.',
    );
    final baseExpense = store.expense;
    final newBudget = ((baseExpense + 500) * 100).round() / 100;
    final marker =
        'Monthly savings emulator test ${DateTime.now().millisecondsSinceEpoch}';
    Future<void> nav(String label) async {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(label),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> top() async {
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
    }

    Future<void> check(double saved, double spent) async {
      for (final page in ['Home', 'Budget']) {
        await nav(page);
        await top();
        await tester.scrollUntilVisible(
          find.byType(MonthlySavingsCard),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final card = find.byType(MonthlySavingsCard);
        final heading = find.descendant(
          of: card,
          matching: find.text('Monthly savings history'),
        );
        await tester.ensureVisible(heading);
        await tester.tap(heading);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: card,
            matching: find.text('Provisional savings: ${money(saved)}'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: card,
            matching: find.text(
              'Budget: ${money(newBudget)} · Spent: ${money(spent)}',
            ),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }
      debugPrint(
        'SAVINGS CHECK PASS: saved=$saved spent=$spent budget=$newBudget on both screens',
      );
    }

    await nav('Budget');
    await top();
    final edit = find.text(store.budget > 0 ? 'Update Budget' : 'Set Budget');
    await tester.scrollUntilVisible(
      edit,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(edit);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      newBudget.toStringAsFixed(2),
    );
    await tester.tap(find.text('Save'));
    for (
      var i = 0;
      i < 120 && find.byType(AlertDialog).evaluate().isNotEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
    expect(store.budget, newBudget);
    await check(500, baseExpense);
    await nav('Home');
    await top();
    await tester.scrollUntilVisible(
      find.text('Add Expense'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Add Expense'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, marker);
    await tester.enterText(find.byType(TextFormField).at(1), '25');
    await tester.ensureVisible(find.text('Save Expense'));
    await tester.tap(find.text('Save Expense'));
    for (
      var i = 0;
      i < 120 && find.byType(TransactionFormScreen).evaluate().isNotEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
    expect(find.byType(TransactionFormScreen), findsNothing);
    final added = store.entries.singleWhere(
      (entry) => entry.description == marker,
    );
    await check(475, baseExpense + 25);
    await nav('Expense');
    await tester.enterText(find.byType(TextField).first, marker);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Transaction actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Delete'),
      ),
    );
    for (
      var i = 0;
      i < 120 && store.entries.any((entry) => entry.id == added.id);
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
    expect(store.entries.any((entry) => entry.id == added.id), isFalse);
    await check(500, baseExpense);
    final client = Supabase.instance.client;
    final fresh = SupabaseExpenseRepository(
      client,
      client.auth.currentUser!.id,
    );
    await fresh.load();
    expect(fresh.budgetFor(store.month)!.amount, newBudget);
    expect(fresh.transactions.any((entry) => entry.id == added.id), isFalse);
    debugPrint(
      'FINAL VERIFIED: account=${store.name}, month=${store.monthLabel}, budget=$newBudget, expenses=$baseExpense, provisional savings=500.00. Test expense deleted. Budget retained.',
    );
    expect(tester.takeException(), isNull);
  });
}
