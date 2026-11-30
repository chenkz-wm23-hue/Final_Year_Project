import 'package:flutter/material.dart';

import '../../business_logic/account_setup.dart';
import '../state/expense_store.dart';
import '../state/auth_scope.dart';
import '../widgets/app_card.dart';
import '../widgets/month_selector.dart';
import '../widgets/category_summary.dart';
import '../widgets/async_button.dart';
import '../widgets/saving_goal_dialog.dart';
import '../widgets/finance_charts.dart';
import '../widgets/finance_banner.dart';
import '../widgets/budget_status_notice.dart';
import '../widgets/monthly_savings_card.dart';

class BudgetScreen extends StatefulWidget {
  const BudgetScreen({super.key});
  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  Future<void> editSavingGoal(ExpenseStore store) async {
    final client = AuthScope.maybeOf(context)?.client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    final metadata = {...?user.userMetadata, ...?store.savingPlan?.metadata};
    final expectedIncome =
        (metadata['expected_monthly_income'] as num?)?.toDouble() ?? 0;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => SavingGoalDialog(
        metadata: metadata,
        expectedIncome: expectedIncome > 0 ? expectedIncome : store.income,
        budget: store.budget,
        onSave: (data) async {
          await store.saveSavingGoal(
            data['saving_goal_name'] as String,
            data['saving_goal_amount'] as double,
            data['monthly_saving_amount'] as double,
          );
        },
      ),
    );
    if (mounted && saved == true) setState(() {});
  }

  Future<void> editBudget(ExpenseStore store) async {
    var amount = store.budget > 0 ? store.budget.toStringAsFixed(2) : '';
    final form = GlobalKey<FormState>();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text('Budget · ${store.monthLabel}'),
        content: Form(
          key: form,
          child: TextFormField(
            autofocus: true,
            initialValue: amount,
            onChanged: (value) => amount = value,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Monthly limit',
              prefixText: 'RM ',
              errorMaxLines: 3,
            ),
            validator: (v) => AccountSetup.validateMoney(v),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          AsyncButton(
            label: 'Save',
            onPressed: () async {
              if (form.currentState!.validate()) {
                await store.setBudget(double.parse(amount));
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = ExpenseScope.of(context);
    final legacyMetadata = AuthScope.maybeOf(context)
        ?.client
        .auth
        .currentUser
        ?.userMetadata;
    final metadata = {...?legacyMetadata, ...?store.savingPlan?.metadata};
    final goalName = metadata['saving_goal_name'] as String?;
    final goalAmount = (metadata['saving_goal_amount'] as num?)?.toDouble();
    final monthlySaving = (metadata['monthly_saving_amount'] as num?)
        ?.toDouble();
    final months = goalAmount == null || monthlySaving == null
        ? null
        : AccountSetup.monthsToReachGoal(
            goalAmount: goalAmount,
            monthlySaving: monthlySaving,
          );
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
      children: [
        const MonthSelector(),
        const SizedBox(height: 16),
        FinanceBanner(
          title: 'Monthly budget',
          icon: Icons.account_balance_wallet_outlined,
          value: store.budget > 0 ? money(store.budget) : 'Budget not set',
          footer: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Theme.of(context).colorScheme.primary,
              ),
              icon: const Icon(Icons.tune, size: 18),
              label: Text(store.budget > 0 ? 'Update Budget' : 'Set Budget'),
              onPressed: () => editBudget(store),
            ),
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BudgetChart(spent: store.expense, budget: store.budget),
              const SizedBox(height: 12),
              BudgetStatusNotice(spent: store.expense, budget: store.budget),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (goalName != null && goalAmount != null && monthlySaving != null)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.savings_outlined),
                    SizedBox(width: 8),
                    Expanded(child: Text('Saving goal')),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  goalName,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text('Goal: ${money(goalAmount)}'),
                Text('Planned savings: ${money(monthlySaving)} per month'),
                if (store.savingPlan case final plan?) ...[
                  Text(
                    'Scheduled toward goal: ${money(plan.allocated)} / ${money(plan.target)}',
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: (plan.allocated / plan.target).clamp(0, 1),
                  ),
                  const SizedBox(height: 8),
                  Text('Reserved this month: ${money(store.monthlySavings)}'),
                  if (store.monthlySavings < store.plannedMonthlySavings)
                    Text(
                      'Planned this month: ${money(store.plannedMonthlySavings)}. The recorded balance limits the amount reserved.',
                    ),
                  Text(
                    'Available after savings: ${money(store.availableAfterSavings)}',
                  ),
                  Text(
                    plan.remaining == 0
                        ? 'Your schedule covers the goal target.'
                        : '${plan.monthsRemaining} more monthly allocations are planned.',
                  ),
                  const Text(
                    'Savings are reserved in this app; no money is transferred from your bank.',
                  ),
                ] else
                  const Text(
                    'Update this goal to start monthly savings allocations.',
                  ),
                const SizedBox(height: 8),
                if (store.savingPlan == null)
                  Text(
                    months == null
                        ? 'Set aside money each month to estimate your timeline.'
                        : 'At this rate, you can reach your goal in about $months ${months == 1 ? 'month' : 'months'}.',
                  ),
              ],
            ),
          ),
        if (goalName != null && goalAmount != null && monthlySaving != null)
          const SizedBox(height: 16),
        if (AuthScope.maybeOf(context)?.client.auth.currentUser != null)
          OutlinedButton.icon(
            onPressed: () => editSavingGoal(store),
            icon: const Icon(Icons.savings_outlined),
            label: Text(
              goalName == null ? 'Set saving goal' : 'Update saving goal',
            ),
          ),
        if (AuthScope.maybeOf(context)?.client.auth.currentUser != null)
          const SizedBox(height: 12),
        const SizedBox(height: 16),
        const MonthlySavingsCard(),
        const SizedBox(height: 24),
        const Text(
          'Category breakdown',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
        ),
        if (store.categoryTotals.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text('No expenses recorded this month.'),
          ),
        ...store.categoriesBySpending.map(
          (e) => CategorySummary(
            category: e.key,
            amount: e.value,
            total: store.expense,
          ),
        ),
      ],
    );
  }
}
