import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:final_year_project/business_logic/monthly_budget_savings.dart';
import 'package:final_year_project/business_logic/savings_progress.dart';
import 'package:final_year_project/data/models/budget.dart';
import 'package:final_year_project/data/models/saving_plan.dart';
import 'package:final_year_project/data/repositories/in_memory_expense_repository.dart';
import 'package:final_year_project/data/repositories/saving_repository.dart';
import 'package:final_year_project/presentation/state/expense_store.dart';
import 'package:final_year_project/presentation/widgets/monthly_savings_card.dart';
import 'package:final_year_project/presentation/widgets/saving_goal_card.dart';

class _GoalRepository extends InMemoryExpenseRepository
    implements SavingRepository {
  _GoalRepository(this.savingPlan);

  @override
  final SavingPlan savingPlan;

  @override
  Future<void> refreshSavings() async {}

  @override
  Future<void> saveSavingGoal(
    String name,
    double target,
    double monthly,
  ) async {}
}

void main() {
  late InMemoryExpenseRepository repository;
  setUp(() {
    repository = InMemoryExpenseRepository();
    for (final entry in repository.transactions.toList()) {
      repository.deleteTransaction(entry.id);
    }
  });
  void budget(int month, double amount, {bool sample = false}) =>
      repository.saveBudget(
        MonthlyBudget(
          year: 2026,
          month: month,
          amount: amount,
          isSample: sample,
        ),
      );
  void expense(
    int id,
    int month,
    double amount, {
    bool income = false,
    bool sample = false,
  }) => repository.upsertTransaction(
    TransactionEntry(
      id: id,
      description: 'Test',
      category: income ? 'Salary' : 'Food',
      amount: amount,
      date: DateTime(2026, month),
      income: income,
      isSample: sample,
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

  test(
    'full budgets stop deposits and overspending uses saved balances only once',
    () {
      final january = DateTime(2026);
      final february = DateTime(2026, 2);
      final plan = SavingPlan(
        name: 'Laptop',
        target: 600,
        monthlyAmount: 300,
        startMonth: january,
        allocations: {january: 300, february: 300},
      );
      budget(1, 1000);
      budget(2, 1000);
      expense(1, 1, 1300, income: true);
      expense(2, 2, 1300, income: true);
      expense(3, 1, 600);
      SavingsProgress calculate() => SavingsProgress.calculate(
        repository,
        plan,
        february,
        now: DateTime(2026, 2, 15),
      );

      expense(4, 2, 1000);
      expect(calculate().reservedThisMonth, 0);
      expect(calculate().goalSaved, 300);
      expect(calculate().budgetSaved, 400);
      expense(4, 2, 1150);
      expect(calculate().budgetDraw, 150);
      expect(calculate().goalDraw, 150);
      expect(calculate().goalSaved, 150);
      expect(calculate().budgetSaved, 250);
      expect(calculate().savingsExhausted, isFalse);

      expense(4, 2, 1500);
      expect(calculate().budgetSaved, 0);
      expect(calculate().goalSaved, 0);
      expect(calculate().savingsExhausted, isTrue);
      repository.deleteTransaction(4);
      expect(calculate().budgetSaved, 400);
      expect(calculate().goalSaved, 600);
      expect(calculate().savingsExhausted, isFalse);

      expense(4, 2, 1400);
      expense(5, 3, 1300, income: true);
      final march = SavingsProgress.calculate(
        repository,
        plan,
        DateTime(2026, 3),
        now: DateTime(2026, 3, 15),
      );
      expect(march.reservedThisMonth, 300);
    },
  );

  test(
    'sample months change budget savings while the goal uses real records',
    () {
      budget(1, 1000);
      budget(2, 1400, sample: true);
      budget(3, 1000);
      budget(4, 1000);
      expense(1, 1, 600);
      expense(2, 2, 1700, sample: true);
      expense(3, 3, 100);
      expense(4, 3, 600, sample: true);
      expense(5, 1, 1300, income: true);
      expense(6, 2, 3000, income: true, sample: true);
      expense(7, 3, 1300, income: true);
      expense(8, 4, 1200);
      final plan = SavingPlan(
        name: 'Laptop',
        target: 1000,
        monthlyAmount: 200,
        startMonth: DateTime(2026),
        allocations: {for (var m = 1; m <= 4; m++) DateTime(2026, m): 200},
      );
      final now = DateTime(2026, 4, 15);
      SavingsProgress progress(int month) => SavingsProgress.calculate(
        repository,
        plan,
        DateTime(2026, month),
        now: now,
      );
      final history = MonthlyBudgetSavings.forYear(repository, 2026, now: now);
      expect(history.map((row) => row.spent), [1200, 700, 1700, 600]);
      expect(history.map((row) => row.saved), [0, 300, 0, 400]);
      expect(history[2].overspent, 300);
      expect(progress(2).budgetSaved, 100);
      expect(progress(2).goalSaved, 200);
      expect(progress(3).budgetSaved, 400);
      expect(progress(3).goalSaved, 400);
      expect(progress(4).budgetDraw, 200);
      expect(progress(4).budgetSaved, 200);
      expect(progress(4).goalSaved, 200);
    },
  );

  testWidgets(
    'history fits narrow screens with large text and updates after budget save',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final year = DateTime.now().year - 1;
      repository.saveBudget(MonthlyBudget(year: year, month: 1, amount: 1000));
      repository.saveBudget(
        MonthlyBudget(year: year, month: 2, amount: 700, isSample: true),
      );
      repository.upsertTransaction(
        TransactionEntry(
          id: 1,
          description: 'Sample meals',
          category: 'Food',
          amount: 400,
          date: DateTime(year, 2),
          income: false,
          isSample: true,
        ),
      );
      final store = ExpenseStore(repository: repository)
        ..month = DateTime(year, 2);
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
      expect(find.text('RM 1300.00'), findsOneWidget);
      expect(
        find.text('Includes sample budgets and expenses.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Monthly savings history'));
      await tester.tap(find.text('Monthly savings history'));
      await tester.pumpAndSettle();
      expect(find.text('Saved: RM 300.00'), findsOneWidget);
      expect(find.text('Spent: RM 400.00'), findsOneWidget);
      await store.setBudget(1200);
      await tester.pumpAndSettle();
      expect(find.text('Saved: RM 800.00'), findsOneWidget);
      await store.delete(1);
      await tester.pumpAndSettle();
      expect(find.text('Saved: RM 1200.00'), findsOneWidget);
      expect(find.text('RM 2200.00'), findsOneWidget);
      expect(find.text('Includes sample budgets and expenses.'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      store.dispose();
    },
  );

  testWidgets('a long savings goal and large amounts fit a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    const name = 'Replacement laptop and equipment for the next semester';
    final repository = _GoalRepository(
      SavingPlan(
        name: name,
        target: 9999999999.99,
        monthlyAmount: 123456789.99,
        startMonth: month,
        allocations: {month: 123456789.99},
      ),
    );
    final store = ExpenseStore(repository: repository)..month = month;
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: ExpenseScope(store: store, child: child!),
        ),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [SavingGoalCard(onEdit: () {})],
          ),
        ),
      ),
    );
    expect(find.text(name), findsOneWidget);
    expect(find.text('of RM 9999999999.99 saved'), findsOneWidget);
    final indicator = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(indicator.semanticsLabel, 'Saving goal progress');
    await tester.drag(find.byType(ListView), const Offset(0, -440));
    await tester.pumpAndSettle();
    expect(find.textContaining('Available after savings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
