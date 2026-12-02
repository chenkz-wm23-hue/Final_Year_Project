import '../data/repositories/expense_repository.dart';
import 'expense_validation.dart';

class MonthlyBudgetSavings {
  const MonthlyBudgetSavings(this.month, this.budget, this.spent, this.closed);

  final DateTime month;
  final double budget, spent;
  final bool closed;
  double get saved => budget > spent ? budget - spent : 0;
  double get overspent => spent > budget ? spent - budget : 0;

  /// Aggregate once, using cents so small rounding errors cannot create savings.
  static List<MonthlyBudgetSavings> forYear(
    ExpenseRepository repository,
    int year, {
    DateTime? now,
  }) {
    final today = expenseToday(now);
    final current = DateTime(today.year, today.month);
    final expenses = <int, int>{};
    for (final entry in repository.transactions) {
      if (!entry.income && !entry.isSample && entry.date.year == year) {
        expenses.update(
          entry.date.month,
          (value) => value + (entry.amount * 100).round(),
          ifAbsent: () => (entry.amount * 100).round(),
        );
      }
    }
    return [
      for (var month = 12; month >= 1; month--)
        if (!DateTime(year, month).isAfter(current))
          if (repository.budgetFor(DateTime(year, month)) case final budget?)
            if (!budget.isSample && budget.amount > 0)
              MonthlyBudgetSavings(
                DateTime(year, month),
                (budget.amount * 100).round() / 100,
                (expenses[month] ?? 0) / 100,
                DateTime(year, month).isBefore(current),
              ),
    ];
  }
}
