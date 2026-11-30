import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:final_year_project/business_logic/monthly_budget_savings.dart';
import 'package:final_year_project/data/models/budget.dart';
import 'package:final_year_project/data/repositories/in_memory_expense_repository.dart';
import 'package:final_year_project/presentation/state/expense_store.dart';
import 'package:final_year_project/presentation/widgets/monthly_savings_card.dart';

void main() {
  late InMemoryExpenseRepository repository;
  setUp(() {
    repository = InMemoryExpenseRepository();
    for (final entry in repository.transactions.toList()) {
      repository.deleteTransaction(entry.id);
    }
  });
  void budget(int month, double amount) => repository.saveBudget(
    MonthlyBudget(year: 2026, month: month, amount: amount),
  );
  void expense(int id, int month, double amount, {bool income = false}) =>
      repository.upsertTransaction(
        TransactionEntry(
          id: id,
          description: 'Test',
          category: 'Food',
          amount: amount,
          date: DateTime(2026, month),
          income: income,
        ),
      );

  test('current month closes at midnight Malaysian time', () {
    budget(11, 400);
    bool closed(DateTime now) =>
        MonthlyBudgetSavings.forYear(repository, 2026, now: now).single.closed;
    expect(closed(DateTime.utc(2026, 11, 30, 15, 59)), isFalse);
    expect(closed(DateTime.utc(2026, 11, 30, 16)), isTrue);
  });

  test(
    'savings separate months, ignore income, missing budgets and future months',
    () {
      budget(1, 1000);
      budget(2, 500);
      budget(3, 800);
      budget(5, 900);
      expense(1, 1, 250);
      expense(2, 1, 5000, income: true);
      expense(3, 2, 600);
      expense(4, 4, 200);
      final rows = MonthlyBudgetSavings.forYear(
        repository,
        2026,
        now: DateTime(2026, 3, 15),
      );
      expect(rows.map((row) => row.month.month), [3, 2, 1]);
      expect(rows.map((row) => row.saved), [800, 0, 750]);
      expect(rows.map((row) => row.closed), [false, true, true]);
      expect(rows[1].overspent, 100);
      final nextYear = MonthlyBudgetSavings.forYear(
        repository,
        2026,
        now: DateTime(2027),
      );
      expect(nextYear.every((row) => row.closed), isTrue);
    },
  );

  test('budget edits, transaction edits and deletion recalculate without duplicates', () {
    budget(1, 100);
    expense(1, 1, 40);
    double saved() => MonthlyBudgetSavings.forYear(
      repository,
      2026,
      now: DateTime(2027),
    ).single.saved;
    expect(saved(), 60);
    budget(1, 200);
    expect(saved(), 160);
    expense(1, 1, 50);
    expect(saved(), 150);
    repository.deleteTransaction(1);
    expect(saved(), 200);
    budget(1, 0.3);
    expense(2, 1, 0.1);
    expense(3, 1, 0.2);
    expect(saved(), 0);
  });

  testWidgets(
    'history fits narrow screens with large text and updates after budget save',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final year = DateTime.now().year - 1;
      repository.saveBudget(MonthlyBudget(year: year, month: 1, amount: 1000));
      final store = ExpenseStore(repository: repository)
        ..month = DateTime(year, 1);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.6)),
            child: ExpenseScope(store: store, child: child!),
          ),
          home: const Scaffold(
            body: SingleChildScrollView(child: MonthlySavingsCard()),
          ),
        ),
      );
      expect(find.text('RM 1000.00'), findsOneWidget);
      await tester.ensureVisible(find.text('Monthly savings history'));
      await tester.tap(find.text('Monthly savings history'));
      await tester.pumpAndSettle();
      expect(find.text('Saved: RM 1000.00'), findsOneWidget);
      await store.setBudget(1200);
      await tester.pumpAndSettle();
      expect(find.text('Saved: RM 1200.00'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      store.dispose();
    },
  );
}
