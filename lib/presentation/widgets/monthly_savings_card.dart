import 'package:flutter/material.dart';

import '../../business_logic/monthly_budget_savings.dart';
import '../state/expense_store.dart';
import 'app_card.dart';

class MonthlySavingsCard extends StatelessWidget {
  const MonthlySavingsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final store = ExpenseScope.of(context);
    final history = MonthlyBudgetSavings.forYear(
      store.repository,
      store.month.year,
    );
    final total = history
        .where((row) => row.closed)
        .fold<double>(0, (total, row) => total + row.saved);
    return AppCard(
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Budget savings · ${store.month.year}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              money(total),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const Text('Total saved in completed months'),
            const SizedBox(height: 8),
            const Text(
              'Savings = monthly budget minus expenses, minimum RM 0. '
              'This is unused budget, separate from your saving goal reservations.',
            ),
            if (history.isEmpty) ...[
              const SizedBox(height: 12),
              const Text('Set a monthly budget to start your savings history.'),
            ],
            if (history.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                title: const Text('Monthly savings history'),
                children: [
                  for (final row in history)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: SizedBox(
                        width: double.infinity,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              MaterialLocalizations.of(context)
                                  .formatMonthYear(row.month),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '${row.closed ? 'Saved' : 'Provisional savings'}: ${money(row.saved)}',
                            ),
                            Text(
                              'Budget: ${money(row.budget)} · Spent: ${money(row.spent)}',
                            ),
                            if (row.overspent > 0)
                              Text(
                                'Over budget: ${money(row.overspent)}',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            if (!row.closed)
                              const Text(
                                'Final amount available after month end.',
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
