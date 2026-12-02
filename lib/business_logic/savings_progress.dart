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
        if (!budget.isSample && budget.amount > 0)
          DateTime(budget.year, budget.month): sen(budget.amount),
    };
    final income = <DateTime, int>{};
    final expenses = <DateTime, int>{};
    for (final entry in repository.transactions) {
      if (entry.isSample) continue;
      final month = startOfMonth(entry.date);
      final totals = entry.income ? income : expenses;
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
      final limit = budgets[month] ?? 0;
      final over = limit > 0 ? math.max(0, spent - limit) : 0;
      final budgetUsed = limit > 0 && spent >= limit;
      final drawnFromBudget = math.min(budgetSaved, over);
      budgetSaved -= drawnFromBudget;
      if (limit > spent && month.isBefore(current)) {
        budgetSaved += limit - spent;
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
        if (budgetUsed) {
          drawnFromGoal = math.min(goalSaved, over);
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
            budgetUsed && budgetSaved == 0 && (goalCompleted || goalSaved == 0);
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
