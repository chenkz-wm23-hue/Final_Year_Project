import 'package:flutter/material.dart';

import '../../business_logic/monthly_budget_savings.dart';
import '../state/expense_store.dart';
import '../theme/app_colors.dart';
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
    final savings = store.savingsProgress;
    final theme = Theme.of(context);
    final labels = theme.textTheme.bodySmall?.copyWith(color: appMuted);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  color: appTint,
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
                child: Padding(
                  padding: EdgeInsets.all(10),
                  child: Icon(
                    Icons.account_balance_wallet_outlined,
                    color: appPrimary,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Budget savings',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            money(savings.budgetSaved),
            style: theme.textTheme.headlineSmall?.copyWith(
              color: appPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text('Available through ${store.monthLabel}', style: labels),
          if (store.hasSampleExpenses)
            Text('Includes sample budgets and expenses.', style: labels),
          if (savings.budgetDraw > 0) ...[
            const SizedBox(height: 8),
            Text(
              'Used for overspending this month: ${money(savings.budgetDraw)}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (history.isEmpty)
            Text(
              'Set a monthly budget to start your savings history.',
              style: labels,
            )
          else ...[
            Text(
              'Unused budget carries over at month end. Overspending uses those savings.',
              style: labels,
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: appLine),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text(
                'Monthly savings history',
                style: theme.textTheme.titleSmall,
              ),
              children: [
                for (final row in history)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _monthRow(context, row, labels),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _monthRow(
    BuildContext context,
    MonthlyBudgetSavings row,
    TextStyle? labels,
  ) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: appCanvas,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              MaterialLocalizations.of(context).formatMonthYear(row.month),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              row.overspent > 0
                  ? 'Over budget: ${money(row.overspent)}'
                  : '${row.closed ? 'Saved' : 'Provisional savings'}: ${money(row.saved)}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: row.overspent > 0 ? theme.colorScheme.error : appPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 12,
              runSpacing: 2,
              children: [
                Text('Budget: ${money(row.budget)}', style: labels),
                Text('Spent: ${money(row.spent)}', style: labels),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
