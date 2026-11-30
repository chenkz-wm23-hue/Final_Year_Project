import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:final_year_project/presentation/widgets/finance_charts.dart';
import 'package:final_year_project/presentation/widgets/spending_trend_card.dart';
import 'package:final_year_project/main.dart' as app;
import 'package:final_year_project/presentation/app_shell.dart';
import 'package:final_year_project/presentation/screens/dashboard_screen.dart';
import 'package:final_year_project/presentation/screens/transaction_form_screen.dart';
import 'package:final_year_project/presentation/state/expense_store.dart';
import 'package:final_year_project/presentation/widgets/monthly_savings_card.dart';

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
    final initialIncome = store.income;
    final oldBudget = store.budget;
    final newBudget = oldBudget == 1000 ? 1050.0 : 1000.0;
    debugPrint(
      'BASELINE month=${store.monthLabel} budget=$oldBudget spent=$baseExpense',
    );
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

    Future<void> verifyGraphs(String page, double budget, double spent) async {
      Future<void> reveal(Finder f) async {
        await tester.scrollUntilVisible(
          f,
          240,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
      }

      final ring = find.byType(BudgetChart);
      await reveal(ring);
      final percentage = '${(spent / budget * 100).round()}%';
      final label = find.descendant(of: ring, matching: find.text(percentage));
      expect(tester.widget<Text>(label).style!.color, const Color(0xff4841b9));
      expect(
        find.descendant(
          of: ring,
          matching: find.text('Spent · ${money(spent)}'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: ring,
          matching: find.text('Remaining · ${money(budget - spent)}'),
        ),
        findsOneWidget,
      );
      final ringWidget = tester.widget<BudgetChart>(ring);
      expect(ringWidget.budget, closeTo(budget, .001));
      expect(ringWidget.spent, closeTo(spent, .001));
      if (page == 'Home') {
        final cash = find.byType(CashFlowChart);
        await reveal(cash);
        expect(
          find.descendant(
            of: cash,
            matching: find.text('Recorded expenses · ${money(spent)}'),
          ),
          findsOneWidget,
        );
        expect(tester.widget<CashFlowChart>(cash).income, initialIncome);
        final trend = find.byType(SpendingTrendCard);
        await reveal(trend);
        expect(
          find.descendant(of: trend, matching: find.text(money(spent))),
          findsWidgets,
        );
        final bars = tester
            .widgetList<LinearProgressIndicator>(
              find.descendant(
                of: trend,
                matching: find.byType(LinearProgressIndicator),
              ),
            )
            .toList();
        expect(bars.last.color, const Color(0xff4841b9));
        final totals = List<int>.filled(6, 0);
        for (final entry in store.entries.where((e) => !e.income)) {
          final age =
              (store.month.year - entry.date.year) * 12 +
              store.month.month -
              entry.date.month;
          if (age >= 0 && age < 6)
            totals[5 - age] += (entry.amount * 100).round();
        }
        final peak = totals.reduce((a, b) => a > b ? a : b);
        expect(bars.last.value, closeTo((spent * 100).round() / peak, .00001));
      }
      debugPrint(
        'GRAPH PASS $page budget=${money(budget)} spent=${money(spent)} used=$percentage',
      );
    }

    Future<void> check(double budget, double saved, double spent) async {
      for (final page in ['Home', 'Budget']) {
        await nav(page);
        await top();
        await verifyGraphs(page, budget, spent);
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
              'Budget: ${money(budget)} · Spent: ${money(spent)}',
            ),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }
      debugPrint(
        'SAVINGS CHECK PASS: saved=$saved spent=$spent budget=$budget on both screens',
      );
    }

    await check(oldBudget, oldBudget - baseExpense, baseExpense);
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
    await check(newBudget, newBudget - baseExpense, baseExpense);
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
    await check(newBudget, newBudget - baseExpense - 25, baseExpense + 25);
    expect(added.amount, 25);
    expect(tester.takeException(), isNull);
    debugPrint('FINAL PASS ${store.monthLabel} marker=$marker');
  });
}
