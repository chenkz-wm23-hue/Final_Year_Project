import '../widgets/app_card.dart';

import 'package:flutter/material.dart';

import '../../business_logic/account_setup.dart';
import '../widgets/async_button.dart';

class AccountSetupScreen extends StatefulWidget {
  const AccountSetupScreen({
    super.key,
    required this.monthLabel,
    required this.onComplete,
    required this.onSignOut,
    this.onSkip,
  });
  final String monthLabel;
  final Future<void> Function(
    String income,
    String budget,
    String? savingGoalName,
    String? savingGoalAmount,
  )
  onComplete;
  final Future<void> Function() onSignOut;
  final Future<void> Function()? onSkip;
  @override
  State<AccountSetupScreen> createState() => _AccountSetupScreenState();
}

class _AccountSetupScreenState extends State<AccountSetupScreen> {
  final form = GlobalKey<FormState>();
  final income = TextEditingController();
  final budget = TextEditingController();
  final savingGoalName = TextEditingController();
  final savingGoalAmount = TextEditingController();
  bool usingAutoAllocation = false;
  bool submitting = false;
  Future<void> submit(Future<void> Function() action) async {
    if (submitting) return;
    submitting = true;
    try {
      await action();
    } finally {
      submitting = false;
    }
  }

  @override
  void dispose() {
    income.dispose();
    budget.dispose();
    savingGoalName.dispose();
    savingGoalAmount.dispose();
    super.dispose();
  }

  Future<void> askToAutoAllocate() async {
    final incomeAmount = double.tryParse(income.text.trim());
    if (incomeAmount == null ||
        AccountSetup.validateMoney(income.text) != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your monthly income first.')),
      );
      return;
    }
    final spendingBudget = AccountSetup.suggestedBudget(incomeAmount);
    final monthlySavings = AccountSetup.plannedSavings(
      incomeAmount,
      spendingBudget,
    );
    final shouldAllocate = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Auto-allocate your budget?'),
        content: Text(
          'Your monthly spending limit will be RM ${spendingBudget.toStringAsFixed(2)}. Add a savings goal to reserve RM ${monthlySavings.toStringAsFixed(2)} each month.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('No, I’ll set it myself'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Use 80/20 plan'),
          ),
        ],
      ),
    );
    if (shouldAllocate == true && mounted) {
      setState(() {
        usingAutoAllocation = true;
        budget.text = spendingBudget.toStringAsFixed(2);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Set up your account')),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: AppCard(
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.savings_outlined, size: 64),
                    const SizedBox(height: 20),
                    const Text(
                      'Welcome! Let’s make a plan.',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Enter your monthly salary and choose a spending limit. You can enter 0 if you have no income yet.',
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: income,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Monthly salary received',
                        prefixText: 'RM ',
                        border: OutlineInputBorder(),
                        errorMaxLines: 3,
                      ),
                      validator: (v) =>
                          AccountSetup.validateMoney(v, allowZero: true),
                      onChanged: (_) {
                        if (usingAutoAllocation) {
                          setState(() => usingAutoAllocation = false);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'This will be saved as Salary income for this month and shown on your dashboard. Salary repeats each new month. Enter 0 to add income later.',
                    ),
                    const SizedBox(height: 24),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('Monthly budget · ${widget.monthLabel}'),
                        TextButton.icon(
                          onPressed: askToAutoAllocate,
                          icon: const Icon(Icons.auto_awesome_outlined),
                          label: const Text('Auto-allocate'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: budget,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Spending limit',
                        prefixText: 'RM ',
                        border: OutlineInputBorder(),
                        errorMaxLines: 3,
                      ),
                      validator: (v) => AccountSetup.validateMoney(v),
                      onChanged: (_) {
                        if (usingAutoAllocation) {
                          setState(() => usingAutoAllocation = false);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'This limit applies to the month shown. You can update it on the Budget screen.',
                    ),
                    if (usingAutoAllocation) ...[
                      const SizedBox(height: 24),
                      const Text(
                        'What are you saving for?',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Optional. Add a goal to reserve monthly savings and see how long it may take to reach.',
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: savingGoalName,
                        maxLength: 150,
                        decoration: const InputDecoration(
                          labelText: 'Saving goal',
                          hintText: 'e.g. New laptop',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) =>
                            savingGoalAmount.text.trim().isNotEmpty &&
                                (value ?? '').trim().isEmpty
                            ? 'Enter a saving goal name'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: savingGoalAmount,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Goal amount',
                          prefixText: 'RM ',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if ((value ?? '').trim().isEmpty &&
                              savingGoalName.text.trim().isEmpty) {
                            return null;
                          }
                          return AccountSetup.validateMoney(value);
                        },
                        onChanged: (_) => setState(() {}),
                      ),
                      if (double.tryParse(savingGoalAmount.text) != null) ...[
                        const SizedBox(height: 12),
                        Builder(
                          builder: (context) {
                            final incomeAmount =
                                AccountSetup.validateMoney(income.text) == null
                                ? double.parse(income.text)
                                : 0.0;
                            final budgetAmount =
                                AccountSetup.validateMoney(budget.text) == null
                                ? double.parse(budget.text)
                                : 0.0;
                            final goalAmount =
                                double.tryParse(savingGoalAmount.text) ?? 0;
                            final monthly = AccountSetup.plannedSavings(
                              incomeAmount,
                              budgetAmount,
                            );
                            final months = AccountSetup.monthsToReachGoal(
                              goalAmount: goalAmount,
                              monthlySaving: monthly,
                            );
                            return Text(
                              months == null
                                  ? 'Choose a positive goal and leave room for savings.'
                                  : 'At RM ${monthly.toStringAsFixed(2)} saved each month, you can reach this goal in about $months ${months == 1 ? 'month' : 'months'}.',
                            );
                          },
                        ),
                      ],
                    ],
                    const SizedBox(height: 24),
                    AsyncButton(
                      label: 'Finish setup',
                      onPressed: () async {
                        if (form.currentState!.validate()) {
                          await submit(
                            () => widget.onComplete(
                              income.text,
                              budget.text,
                              usingAutoAllocation ? savingGoalName.text : null,
                              usingAutoAllocation
                                  ? savingGoalAmount.text
                                  : null,
                            ),
                          );
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    if (widget.onSkip != null) ...[
                      AsyncButton(
                        label: 'Skip for now',
                        onPressed: () => submit(widget.onSkip!),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'You can add income and set a budget later. No amounts will be saved when you skip.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                    ],
                    AsyncButton(
                      label: 'Sign out',
                      onPressed: () => submit(widget.onSignOut),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
