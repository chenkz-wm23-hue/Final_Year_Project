import 'package:flutter/material.dart';

import '../../business_logic/account_setup.dart';
import '../state/auth_scope.dart';
import '../state/expense_store.dart';
import '../theme/app_colors.dart';
import 'app_card.dart';

class SavingGoalCard extends StatelessWidget {
  const SavingGoalCard({super.key, required this.onEdit});

  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final store = ExpenseScope.of(context);
    final user = AuthScope.maybeOf(context)?.client.auth.currentUser;
    final plan = store.savingPlan;
    final metadata = user?.userMetadata;
    final legacyName = metadata?['saving_goal_name'];
    final legacyTarget = metadata?['saving_goal_amount'];
    final legacyMonthly = metadata?['monthly_saving_amount'];
    final name = plan?.name ?? (legacyName is String ? legacyName.trim() : '');
    final target =
        plan?.target ?? (legacyTarget is num ? legacyTarget.toDouble() : 0.0);
    final monthly =
        plan?.monthlyAmount ??
        (legacyMonthly is num ? legacyMonthly.toDouble() : 0.0);
    final hasGoal =
        name.isNotEmpty &&
        target.isFinite &&
        target > 0 &&
        monthly.isFinite &&
        monthly > 0;
    if (!hasGoal && user == null) return const SizedBox.shrink();

    final progress = store.savingsProgress;
    final fraction = hasGoal
        ? (progress.goalSaved / target).clamp(0.0, 1.0)
        : 0.0;
    final months = hasGoal
        ? AccountSetup.monthsToReachGoal(
            goalAmount: target - progress.goalSaved,
            monthlySaving: monthly,
          )
        : null;
    final theme = Theme.of(context);
    Widget detail(String label, String value) => Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label: ',
            style: const TextStyle(color: appMuted),
          ),
          TextSpan(
            text: value,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );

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
                    Icons.savings_outlined,
                    color: appPrimary,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Saving goal',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: appMuted,
                      ),
                    ),
                    if (hasGoal)
                      Text(
                        name,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (!hasGoal)
            const Text('Choose a target and how much to set aside each month.')
          else ...[
            DecoratedBox(
              decoration: BoxDecoration(
                color: appTint,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          money(progress.goalSaved),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: appPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'of ${money(target)} saved',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: appMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    LinearProgressIndicator(
                      value: fraction,
                      minHeight: 7,
                      borderRadius: BorderRadius.circular(8),
                      color: appPrimary,
                      backgroundColor: Colors.white,
                      semanticsLabel: 'Saving goal progress',
                      semanticsValue: '${(fraction * 100).floor()}%',
                    ),
                    const SizedBox(height: 8),
                    Text(
                      fraction == 1
                          ? 'Goal reached'
                          : months == null
                          ? 'Goal in progress'
                          : '${(fraction * 100).floor()}% saved · About $months ${months == 1 ? 'month' : 'months'} left',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: appMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            detail('Planned savings', '${money(monthly)} per month'),
            if (plan != null) ...[
              const SizedBox(height: 5),
              detail('Reserved this month', money(progress.reservedThisMonth)),
              const SizedBox(height: 5),
              detail(
                'Available after savings',
                money(store.availableAfterSavings),
              ),
              if (progress.goalDraw > 0 ||
                  progress.reservedThisMonth < progress.plannedThisMonth) ...[
                const SizedBox(height: 12),
                Text(
                  progress.goalDraw > 0
                      ? '${money(progress.goalDraw)} used from goal savings this month.'
                      : 'Spending reduced the amount reserved this month.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ] else ...[
              const SizedBox(height: 8),
              const Text('Update this goal to start tracking saving progress.'),
            ],
          ],
          if (user != null) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onEdit,
              icon: Icon(hasGoal ? Icons.edit_outlined : Icons.add, size: 18),
              label: Text(hasGoal ? 'Update saving goal' : 'Set saving goal'),
            ),
          ],
        ],
      ),
    );
  }
}
