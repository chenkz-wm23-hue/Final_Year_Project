import 'dart:math' as math;

import '../data/models/saving_plan.dart';
import '../data/repositories/expense_repository.dart';
import 'expense_validation.dart';

/// Recalculates balances from the saved records so edits and deletions also
/// reverse any deductions they caused.
class SavingsProgress {
  const SavingsProgress._({
    required this.budgetSaved,
    required this.budgetDraw,
    required this.goalSaved,
    required this.goalDraw,
    required this.reservedThisMonth,
    required this.plannedThisMonth,
    required this.savingsExhausted,
  });

  final double budgetSaved, budgetDraw, goalSaved, goalDraw;
  final double reservedThisMonth, plannedThisMonth;
  final bool savingsExhausted;

  static SavingsProgress calculate(
    ExpenseRepository repository,
    SavingPlan? goal,
    DateTime selectedMonth, {
    DateTime? now,
  }) {
    int sen(double amount) => (amount * 100).round();
    DateTime startOfMonth(DateTime date) => DateTime(date.year, date.month);

    final current = startOfMonth(expenseToday(now));
    final selected = startOfMonth(selectedMonth);
    final through = selected.isAfter(current) ? current : selected;
    final budgets = {
      for (final budget in repository.monthlyBudgets)
        if (budget.amount > 0) DateTime(budget.year, budget.month): budget,
    };
    final income = <DateTime, int>{};
    final expenses = <DateTime, int>{};
    final sampleExpenses = <DateTime, int>{};
    for (final entry in repository.transactions) {
      final month = startOfMonth(entry.date);
      if (entry.income && entry.isSample) continue;
      final totals = entry.income
          ? income
          : entry.isSample
          ? sampleExpenses
          : expenses;
      totals[month] = (totals[month] ?? 0) + sen(entry.amount);
    }
    final planMonths = goal?.allocations.keys.toList()?..sort();
    final goalStart = goal?.startMonth ?? planMonths?.firstOrNull;
    final lastPlanned = planMonths?.lastOrNull;
    final completedMonth = goal?.completedAt == null
        ? null
        : startOfMonth(expenseToday(goal!.completedAt));
    final first = [
      through,
      ...budgets.keys,
      ?goalStart,
    ].reduce((a, b) => a.isBefore(b) ? a : b);
    var budgetSaved = 0, goalSaved = 0;
    var budgetDraw = 0, goalDraw = 0, reserved = 0, planned = 0;
    var savingsExhausted = false;
    for (
      var month = first;
      !month.isAfter(through);
      month = DateTime(month.year, month.month + 1)
    ) {
      final spent = expenses[month] ?? 0;
      final budget = budgets[month];
      final limit = sen(budget?.amount ?? 0);
      final unused = limit - spent - (sampleExpenses[month] ?? 0);
      final drawnFromBudget = limit > 0
          ? math.min(budgetSaved, math.max(0, -unused))
          : 0;
      budgetSaved -= drawnFromBudget;
      if (unused > 0 && month.isBefore(current)) {
        budgetSaved += unused;
      }

      var drawnFromGoal = 0, deposit = 0, schedule = 0;
      final goalCompleted =
          completedMonth != null && !month.isBefore(completedMonth);
      if (!goalCompleted &&
          goal != null &&
          goalStart != null &&
          !month.isBefore(goalStart)) {
        schedule = sen(goal.forMonth(month));
        // The stored schedule stops at the nominal target. Resume contributing
        // at the current rate if actual savings have since fallen below it.
        if (schedule == 0 &&
            (lastPlanned == null || month.isAfter(lastPlanned))) {
          schedule = sen(goal.monthlyAmount);
        }
        // The stored saving goal uses real budgets, income and spending.
        if (budget?.isSample == false && spent >= limit) {
          drawnFromGoal = math.min(goalSaved, spent - limit);
          goalSaved -= drawnFromGoal;
        } else {
          final cash = math.max(0, (income[month] ?? 0) - spent);
          final remaining = math.max(0, sen(goal.target) - goalSaved);
          deposit = math.min(schedule, math.min(cash, remaining));
          goalSaved += deposit;
        }
      }
      if (month == selected) {
        budgetDraw = drawnFromBudget;
        goalDraw = drawnFromGoal;
        reserved = deposit;
        planned = schedule;
        savingsExhausted =
            limit > 0 &&
            unused <= 0 &&
            budgetSaved == 0 &&
            (goalCompleted || goalSaved == 0);
      }
    }
    return SavingsProgress._(
      budgetSaved: budgetSaved / 100,
      budgetDraw: budgetDraw / 100,
      goalSaved: completedMonth != null && !through.isBefore(completedMonth)
          ? goal!.target
          : goalSaved / 100,
      goalDraw: goalDraw / 100,
      reservedThisMonth: reserved / 100,
      plannedThisMonth: planned / 100,
      savingsExhausted: savingsExhausted,
    );
  }
}
