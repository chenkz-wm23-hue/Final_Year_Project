import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:final_year_project/app.dart';
import 'package:final_year_project/config/supabase_config.dart';
import 'package:final_year_project/presentation/screens/dashboard_screen.dart';
import 'package:final_year_project/presentation/screens/risk_alerts_screen.dart';
import 'package:final_year_project/presentation/screens/transaction_form_screen.dart';
import 'package:final_year_project/presentation/state/expense_store.dart';
import 'package:final_year_project/presentation/widgets/finance_charts.dart';
import 'package:final_year_project/presentation/widgets/live_transaction_tile.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('setup, income month and budget warning after expense changes', (
    tester,
  ) async {
    final client = SupabaseClient(
      SupabaseConfig.url,
      SupabaseConfig.publishableKey,
      authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
    );
    addTearDown(client.dispose);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final random = Random.secure();
    final password =
        'Qb!6${List.generate(24, (_) => random.nextInt(36).toRadixString(36)).join()}';
    final email = 'month-budget-qa-$stamp@example.org';
    final signup = await client.auth.signUp(
      email: email,
      password: password,
      data: {'full_name': 'Month Budget Emulator QA'},
    );
    final userId = signup.user!.id;
    debugPrint('MONTH BUDGET QA ACCOUNT $userId $email');
    expect(signup.session, isNotNull);
    await tester.pumpWidget(SmartExpenseApp(client: client));

    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 120 && finder.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(finder, findsWidgets);
      await tester.pumpAndSettle();
    }

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> reveal(Finder finder, double direction) async {
      await tester.scrollUntilVisible(
        finder,
        direction,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }

    Future<void> type(int index, String value) async {
      final field = find.byType(TextFormField).at(index);
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
      await tester.pumpAndSettle();
    }

    Future<void> addExpense(String description, String amount) async {
      final add = find.text('Add Expense');
      await reveal(add, -200);
      await tap(add);
      await type(0, description);
      await type(1, amount);
      await tap(find.text('Save Expense'));
      await waitFor(find.byType(DashboardScreen));
      expect(find.byType(TransactionFormScreen), findsNothing);
    }

    Future<void> nav(String label) => tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );

    Future<void> expenseAction(String description, String action) async {
      await nav('Expense');
      final tile = find.widgetWithText(LiveTransactionTile, description);
      await reveal(tile, 200);
      await tap(
        find.descendant(
          of: tile,
          matching: find.byTooltip('Transaction actions'),
        ),
      );
      await tap(find.text(action));
    }

    final autoAllocate = find.text('Auto-allocate');
    await waitFor(autoAllocate);
    await type(0, '125.25');
    await tap(autoAllocate);
    expect(
      find.textContaining('Add a savings goal to reserve RM 25.05'),
      findsOneWidget,
    );
    await tap(find.text('Use 80/20 plan'));
    await tap(find.text('Finish setup'));
    final dashboard = find.byType(DashboardScreen);
    await waitFor(dashboard);
    final store = ExpenseScope.of(tester.element(dashboard));
    expect(store.income, 125.25);
    expect(store.budget, 100.20);
    expect(store.savingPlan, isNull);
    for (final table in ['saving_goals', 'saving_allocations']) {
      expect(
        await client.from(table).select('user_id').eq('user_id', userId),
        isEmpty,
      );
    }
    debugPrint('SETUP COPY PASS RM100.20 budget and no optional goal');

    final currentMonth = store.month;
    await tap(find.byTooltip('Previous month'));
    final previousMonth = DateTime(currentMonth.year, currentMonth.month - 1);
    expect(store.month, previousMonth);
    await tap(find.text('Add Income'));
    final lastDay = DateTime(
      previousMonth.year,
      previousMonth.month + 1,
      0,
    ).day;
    final expectedDate = DateTime(
      previousMonth.year,
      previousMonth.month,
      DateTime.now().day.clamp(1, lastDay),
    );
    expect(find.text(dateLabel(expectedDate)), findsOneWidget);
    const description = 'Previous month allowance';
    await type(0, description);
    await type(1, '42.50');
    await tap(find.text('Salary'));
    await tap(find.text('Allowance').last);
    await tap(find.text('Save Income'));
    await waitFor(dashboard);
    expect(store.income, 42.50);
    final saved = await client
        .from('transactions')
        .select('transaction_date,amount')
        .eq('user_id', userId)
        .eq('description', description)
        .single();
    expect(saved, {
      'transaction_date': expectedDate.toIso8601String().split('T').first,
      'amount': 42.50,
    });
    final nextMonth = find.byTooltip('Next month');
    await reveal(nextMonth, -200);
    await tap(nextMonth);
    expect(store.month, currentMonth);
    expect(store.income, 125.25);
    debugPrint(
      'INCOME MONTH PASS ${saved['transaction_date']} saved to Supabase',
    );

    final monthKey = currentMonth.toIso8601String().split('T').first;
    Future<List<Map<String, dynamic>>> budgetAlerts() => client
        .from('risk_alerts')
        .select('title,label')
        .eq('user_id', userId)
        .eq('month', monthKey)
        .eq('rule_code', 'budget');

    Future<List<Map<String, dynamic>>> expenseRows() => client
        .from('transactions')
        .select('id,description,amount')
        .eq('user_id', userId)
        .eq('transaction_type', 'expense');

    const mainExpense = 'First test expense';
    const smallExpense = 'One more sen';
    await addExpense(mainExpense, '80.15');
    expect(store.expense, 80.15);
    final withinBudget = find.text('Your spending is within budget.');
    await reveal(withinBudget, 200);
    expect(withinBudget, findsOneWidget);
    expect(await budgetAlerts(), isEmpty);

    await addExpense(smallExpense, '0.01');
    final original = await expenseRows();
    expect(original, hasLength(2));
    final mainRow = original.singleWhere(
      (row) => row['description'] == mainExpense,
    );
    final smallRow = original.singleWhere(
      (row) => row['description'] == smallExpense,
    );
    expect(mainRow['amount'], 80.15);
    expect(smallRow['amount'], 0.01);
    final warning = find.textContaining('You have used 80% of your budget');
    final alert = find.text('Approaching budget limit');

    Future<void> checkScreensAndAlert({required bool warned}) async {
      final total = warned ? 80.16 : 80.15;
      final status = warned ? warning : withinBudget;
      expect(store.expense, total);
      expect(store.budget, 100.20);
      for (final screen in ['Home', 'Budget']) {
        await nav(screen);
        await reveal(status, 200);
        expect(status, findsOneWidget);
        expect(warned ? withinBudget : warning, findsNothing);
        final chart = tester.widget<BudgetChart>(find.byType(BudgetChart));
        expect(chart.spent, total);
        expect(chart.budget, 100.20);
        expect(find.text('Spent · ${money(total)}'), findsOneWidget);
      }
      await tap(find.byTooltip('Risk alerts'));
      expect(find.byType(RiskAlertsScreen), findsOneWidget);
      expect(status, findsOneWidget);
      expect(warned ? withinBudget : warning, findsNothing);
      expect(alert, warned ? findsOneWidget : findsNothing);
      expect(
        find.text('You have spent RM 80.16 of RM 100.20.'),
        warned ? findsOneWidget : findsNothing,
      );
      expect(store.insightsUnavailable, isFalse);
      expect(await budgetAlerts(), [
        if (warned) {'title': 'Approaching budget limit', 'label': '80% used'},
      ]);
      final summary = await client
          .rpc('expense_tracker_month_summary', params: {'p_month': monthKey})
          .single();
      expect(summary['total_expense'], total);
      expect(summary['budget_amount'], 100.20);
      expect(tester.takeException(), isNull);
    }

    await checkScreensAndAlert(warned: true);
    debugPrint('80 PERCENT PASS Dashboard, Budget, Risk Alerts and Supabase');

    Future<void> editExpense(String amount) async {
      await expenseAction(mainExpense, 'Edit');
      expect(find.text('Edit Expense'), findsOneWidget);
      await type(1, amount);
      await tap(find.text('Save Expense'));
      await waitFor(find.text(mainExpense));
      expect(find.byType(TransactionFormScreen), findsNothing);
    }

    await editExpense('80.14');
    expect(
      await expenseRows(),
      unorderedEquals([
        {...mainRow, 'amount': 80.14},
        smallRow,
      ]),
    );
    await checkScreensAndAlert(warned: false);
    debugPrint(
      'EDIT PASS RM80.16 to RM80.15; warning cleared on all screens and Supabase',
    );

    await editExpense('80.15');
    expect(await expenseRows(), unorderedEquals(original));
    await checkScreensAndAlert(warned: true);

    await expenseAction(smallExpense, 'Delete');
    final confirmation = find.byType(AlertDialog);
    expect(find.text('Delete transaction?'), findsOneWidget);
    await tap(find.descendant(of: confirmation, matching: find.text('Delete')));
    for (
      var i = 0;
      i < 120 && find.text(smallExpense).evaluate().isNotEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(find.text(smallExpense), findsNothing);
    expect(await expenseRows(), [mainRow]);
    await checkScreensAndAlert(warned: false);
    debugPrint(
      'DELETE PASS RM80.16 to RM80.15; warning cleared on all screens and Supabase',
    );

    await tester.pumpWidget(const SizedBox());
    await client.auth.signOut(scope: SignOutScope.local);
  });
}
