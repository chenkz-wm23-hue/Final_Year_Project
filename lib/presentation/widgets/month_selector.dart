import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

import '../state/expense_store.dart';

class MonthSelector extends StatelessWidget {
  const MonthSelector({super.key});
  @override
  Widget build(BuildContext context) {
    final store = ExpenseScope.of(context);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: appLine),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous month',
            onPressed: () => store.changeMonth(-1),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text(
              store.monthLabel,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          IconButton(
            tooltip: 'Next month',
            onPressed: () => store.changeMonth(1),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}
