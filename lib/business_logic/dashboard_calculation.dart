import '../data/models/transaction.dart';

bool isBudgetWarningReached({required double spent, required double budget}) {
  final spentSen = (spent * 100).round();
  final budgetSen = (budget * 100).round();
  return budgetSen > 0 && spentSen * 5 >= budgetSen * 4;
}

class DashboardSummary {
  final double income, expense, budget;
  final Map<String, double> categoryTotals;
  const DashboardSummary({
    required this.income,
    required this.expense,
    required this.budget,
    required this.categoryTotals,
  });
  double get balance =>
      ((income * 100).round() - (expense * 100).round()) / 100;
  double get remaining =>
      ((budget * 100).round() - (expense * 100).round()) / 100;
  double get ratio => budget > 0 ? expense / budget : 0;
  bool get budgetWarningReached =>
      isBudgetWarningReached(spent: expense, budget: budget);
}

class DashboardCalculation {
  const DashboardCalculation();
  DashboardSummary calculate(List<TransactionEntry> entries, double budget) {
    int income = 0, expense = 0;
    final categories = <String, int>{};
    for (final entry in entries) {
      final sen = (entry.amount * 100).round();
      if (entry.income) {
        income += sen;
      } else {
        expense += sen;
        categories[entry.category] = (categories[entry.category] ?? 0) + sen;
      }
    }
    return DashboardSummary(
      income: income / 100,
      expense: expense / 100,
      budget: budget,
      categoryTotals: Map.unmodifiable(
        categories.map((category, sen) => MapEntry(category, sen / 100)),
      ),
    );
  }
}
