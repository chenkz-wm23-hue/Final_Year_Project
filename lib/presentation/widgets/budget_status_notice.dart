import 'package:flutter/material.dart';

import '../../business_logic/dashboard_calculation.dart';
import '../state/expense_store.dart';
import '../theme/app_colors.dart';

class BudgetStatusNotice extends StatelessWidget {
  const BudgetStatusNotice({
    super.key,
    required this.spent,
    required this.budget,
    this.savingsExhausted = false,
  });
  final double spent, budget;
  final bool savingsExhausted;
  @override
  Widget build(BuildContext context) {
    if (budget <= 0) {
      return const Text(
        'Set a monthly budget to track your remaining spending limit.',
      );
    }
    final exceeded = spent > budget;
    final warning = isBudgetWarningReached(spent: spent, budget: budget);
    final color = exceeded
        ? Colors.red.shade800
        : warning
        ? Colors.amber.shade900
        : appPrimary;
    final text = exceeded
        ? '${money(spent - budget)} over budget. Review your expenses and reduce optional spending.'
        : spent == budget
        ? 'You have used your full budget. Review your spending before adding more expenses.'
        : warning
        ? 'You have used ${(spent / budget * 100).toStringAsFixed(0)}% of your budget. Plan your remaining ${money(budget - spent)} carefully.'
        : 'Your spending is within budget.';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            warning || exceeded
                ? Icons.warning_amber_rounded
                : Icons.check_circle_outline,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: TextStyle(color: color)),
                if (savingsExhausted) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Your savings are empty. Spend wisely and pause non-essential purchases until you can rebuild your savings.',
                    style: TextStyle(color: color, fontWeight: FontWeight.w600),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
