import 'package:flutter/material.dart';

import '../state/expense_store.dart';
import 'async_button.dart';

class InsightLoadError extends StatelessWidget {
  const InsightLoadError({
    super.key,
    this.message =
        'Saved insights could not be loaded. Check your connection and retry.',
  });

  final String message;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(message),
      AsyncButton(
        label: 'Retry',
        onPressed: ExpenseScope.of(context).refreshInsights,
      ),
    ],
  );
}
