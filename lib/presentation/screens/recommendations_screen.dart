import 'package:flutter/material.dart';

import '../state/expense_store.dart';
import '../theme/app_colors.dart';
import '../widgets/month_selector.dart';
import '../widgets/insight_card.dart';
import '../widgets/insight_load_error.dart';

class RecommendationsScreen extends StatelessWidget {
  const RecommendationsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final store = ExpenseScope.of(context);
    final recommendations = store.recommendations;
    return RefreshIndicator(
      onRefresh: store.refreshInsights,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
        children: [
          const MonthSelector(),
          const SizedBox(height: 16),
          if (store.recommendationsUnavailable)
            InsightLoadError(
              message: recommendations.isEmpty
                  ? 'Saved recommendations could not be loaded. Check your connection and retry.'
                  : 'Showing suggestions from the transactions already loaded. Retry to load saved recommendations.',
            ),
          if (!store.recommendationsUnavailable && recommendations.isEmpty)
            InsightCard(
              icon: Icons.lightbulb_outline,
              color: appPrimary,
              title: 'No recommendations this month',
              description: store.monthly.isEmpty
                  ? 'Add income or expenses to get suggestions based on your activity.'
                  : 'Your recorded activity has not triggered any spending suggestions.',
              label: store.monthLabel,
            ),
          ...recommendations.map(
            (r) => InsightCard(
              icon: Icons.lightbulb_outline,
              color: appPrimary,
              title: r.title,
              description: r.description,
              label: r.label,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Suggestions are based on simple spending rules for the selected month.',
          ),
        ],
      ),
    );
  }
}
