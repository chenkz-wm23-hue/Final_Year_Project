import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:final_year_project/presentation/screens/dashboard_screen.dart';
import 'package:final_year_project/presentation/screens/transaction_form_screen.dart';
import 'package:final_year_project/presentation/screens/receipt_scan_screen.dart';
import 'package:final_year_project/presentation/widgets/budget_status_notice.dart';
import 'package:final_year_project/presentation/widgets/finance_charts.dart';
import 'package:final_year_project/presentation/state/expense_store.dart';
import 'package:final_year_project/presentation/theme/app_colors.dart';
import 'package:final_year_project/business_logic/dashboard_calculation.dart';
import 'package:final_year_project/business_logic/rule_based_recommendation.dart';
import 'package:final_year_project/business_logic/rule_based_risk_evaluator.dart';

void main() {
  testWidgets('quick actions open expense and receipt screens safely', (
    tester,
  ) async {
    final store = ExpenseStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => ExpenseScope(store: store, child: child!),
        home: const Scaffold(body: DashboardScreen()),
      ),
    );
    await tester.ensureVisible(find.text('Add Expense'));
    await tester.tap(find.text('Add Expense'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TransactionFormScreen>(find.byType(TransactionFormScreen))
          .income,
      isFalse,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Scan Receipt'));
    await tester.tap(find.text('Scan Receipt'));
    await tester.pumpAndSettle();
    expect(find.byType(ReceiptScanScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant({TargetPlatform.linux}));
  testWidgets(
    'budget warnings distinguish approaching, full and exceeded limits',
    (tester) async {
      for (final sample in [
        (1200.0, '80%'),
        (1500.0, 'full budget'),
        (1600.0, 'RM 100.00 over budget'),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BudgetStatusNotice(spent: sample.$1, budget: 1500),
            ),
          ),
        );
        expect(find.textContaining(sample.$2), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
  testWidgets('a decimal budget warns starting at exactly 80 percent', (
    tester,
  ) async {
    const budget = 100.20;
    for (final (spent, warning) in [
      (80.15, false),
      (80.16, true),
      (80.17, true),
    ]) {
      final summary = DashboardSummary(
        income: 125.25,
        expense: spent,
        budget: budget,
        categoryTotals: const {},
      );
      expect(
        const RuleBasedRiskEvaluator().evaluate(summary),
        hasLength(warning ? 1 : 0),
      );
      expect(
        const RuleBasedRecommendation()
            .generate(summary)
            .any((recommendation) => recommendation.label == 'Budget'),
        warning,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                BudgetStatusNotice(spent: spent, budget: budget),
                BudgetChart(spent: spent, budget: budget),
              ],
            ),
          ),
        ),
      );
      expect(
        find.textContaining(warning ? 'used 80%' : 'within budget'),
        findsOneWidget,
      );
      expect(
        tester.widget<Text>(find.text('80%')).style?.color,
        warning ? Colors.amber.shade800 : appPrimary,
      );
    }
  });
}
