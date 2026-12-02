import 'package:flutter/material.dart';

import '../../business_logic/account_setup.dart';
import '../state/expense_store.dart';
import '../state/auth_scope.dart';
import '../widgets/app_card.dart';
import '../widgets/month_selector.dart';
import '../widgets/category_summary.dart';
import '../widgets/async_button.dart';
import '../widgets/saving_goal_dialog.dart';
import '../widgets/saving_goal_card.dart';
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
    final recordedIncome = metadata['expected_monthly_income'];
    final expectedIncome = recordedIncome is num
        ? recordedIncome.toDouble()
        : 0.0;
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
    final savings = store.savingsProgress;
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
              BudgetStatusNotice(
                spent: store.expense,
                budget: store.budget,
                savingsExhausted: savings.savingsExhausted,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SavingGoalCard(onEdit: () => editSavingGoal(store)),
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
