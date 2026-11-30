import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/repositories/expense_repository.dart';
import '../data/repositories/setup_income_repository.dart';

/// Preferences only: metadata is never used as an authorization decision.
class AccountSetup {
  const AccountSetup(this.client);
  final SupabaseClient client;
  bool get required {
    final user = client.auth.currentUser;
    if (user == null) return false;
    final metadata = user.userMetadata;
    // Missing flags are an unfinished setup, not permission to skip it.
    return metadata?['onboarding_required'] == true ||
        (metadata?['onboarding_completed'] != true &&
            metadata?['onboarding_skipped'] != true);
  }

  Future<void> skip() async {
    if (client.auth.currentUser == null) {
      throw StateError('Please log in again');
    }
    await client.auth.updateUser(
      UserAttributes(
        data: {'onboarding_required': false, 'onboarding_skipped': true},
      ),
    );
  }

  static String? validateMoney(String? input, {bool allowZero = false}) {
    final text = input?.trim() ?? '';
    final value = double.tryParse(text);
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(text) ||
        value == null ||
        !value.isFinite ||
        value > 9999999999.99 ||
        (allowZero ? value < 0 : value <= 0)) {
      return allowZero
          ? 'Enter 0 or more, with up to 2 decimal places (max 9,999,999,999.99)'
          : 'Enter a positive amount with up to 2 decimal places (max 9,999,999,999.99)';
    }
    return null;
  }

  /// The automatic plan sets the spending budget to 80% of expected income.
  static double suggestedBudget(double income) =>
      (income * .8 * 100).roundToDouble() / 100;

  static int? monthsToReachGoal({
    required double goalAmount,
    required double monthlySaving,
  }) {
    if (!goalAmount.isFinite ||
        !monthlySaving.isFinite ||
        goalAmount <= 0 ||
        monthlySaving <= 0 ||
        goalAmount > 9999999999.99 ||
        monthlySaving > 9999999999.99) {
      return null;
    }
    final target = (goalAmount * 100).round();
    final monthly = (monthlySaving * 100).round();
    return target == 0 || monthly == 0
        ? null
        : (target + monthly - 1) ~/ monthly;
  }

  static double plannedSavings(double income, double budget) =>
      ((income * 100).round() - (budget * 100).round()) / 100;

  Future<void> complete(
    ExpenseRepository repository,
    DateTime month,
    String income,
    String budget, {
    String? savingGoalName,
    String? savingGoalAmount,
  }) async {
    if (validateMoney(income, allowZero: true) != null ||
        validateMoney(budget) != null) {
      throw ArgumentError('Invalid setup amounts');
    }
    final user = client.auth.currentUser;
    if (user == null) throw StateError('Please log in again');
    if (repository is! SetupIncomeRepository) {
      throw StateError('Account setup is unavailable');
    }
    final incomeAmount = double.parse(income.trim());
    final limit = double.parse(budget.trim());
    final name = savingGoalName?.trim() ?? '';
    final targetText = savingGoalAmount?.trim() ?? '';
    final hasGoal = name.isNotEmpty || targetText.isNotEmpty;
    final monthly = plannedSavings(incomeAmount, limit);
    if (hasGoal &&
        (name.isEmpty ||
            name.length > 150 ||
            validateMoney(targetText) != null ||
            monthly <= 0)) {
      throw ArgumentError(
        'Enter a goal name, a positive amount, and leave room for monthly savings.',
      );
    }
    final target = hasGoal ? double.parse(targetText) : null;
    await (repository as SetupIncomeRepository).saveAccountSetup(
      month: month,
      income: incomeAmount,
      budget: limit,
      goalName: hasGoal ? name : null,
      goalAmount: target,
    );
    if (client.auth.currentUser?.id != user.id) {
      throw StateError('Account changed');
    }
    // Auth metadata can be retried after the atomic financial save.
    await client.auth.updateUser(
      UserAttributes(
        data: {
          'expected_monthly_income': incomeAmount,
          if (hasGoal) 'saving_goal_name': name,
          if (hasGoal) 'saving_goal_amount': target,
          if (hasGoal) 'monthly_saving_amount': monthly,
          'onboarding_required': false,
          'onboarding_completed': true,
          'onboarding_skipped': false,
        },
      ),
    );
  }
}
