import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../state/expense_store.dart';
import '../theme/app_colors.dart';
import 'app_card.dart';

/// Each bar is one calendar month, including months without expenses.
class SpendingTrendCard extends StatelessWidget {
  const SpendingTrendCard({super.key});

  @override
  Widget build(BuildContext context) {
    final store = ExpenseScope.of(context);
    final end = store.month;
    final cents = List<int>.filled(6, 0);
    for (final entry in store.entries) {
      final age =
          (end.year - entry.date.year) * 12 + end.month - entry.date.month;
      if (!entry.income && age >= 0 && age < cents.length) {
        cents[5 - age] += (entry.amount * 100).round();
      }
    }
    final peak = cents.reduce(math.max);
    final delta = cents.last - cents[4];
    final dates = MaterialLocalizations.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Spending trend',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text('Six months ending ${dates.formatMonthYear(end)}'),
          const SizedBox(height: 12),
          if (peak == 0)
            const Text('No expenses recorded in these six months.')
          else ...[
            for (var i = 0; i < cents.length; i++) ...[
              Wrap(
                spacing: 10,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    dates.formatMonthYear(
                      DateTime(end.year, end.month - 5 + i),
                    ),
                  ),
                  Text(
                    money(cents[i] / 100),
                    style: TextStyle(
                      fontWeight: i == 5 ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: cents[i] / peak,
                  minHeight: 7,
                  borderRadius: BorderRadius.circular(4),
                  color: i == 5 ? appPrimary : const Color(0xff9290d8),
                  backgroundColor: const Color(0xffefedf8),
                ),
              ),
              const SizedBox(height: 8),
            ],
            Text(
              delta == 0
                  ? 'Same recorded spending as last month.'
                  : '${money(delta.abs() / 100)} ${delta > 0 ? 'more' : 'less'} recorded than the previous month.',
            ),
          ],
        ],
      ),
    );
  }
}
