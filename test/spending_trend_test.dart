import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:final_year_project/presentation/state/expense_store.dart';
import 'package:final_year_project/presentation/widgets/spending_trend_card.dart';

void main() {
  testWidgets(
    'trend crosses January, excludes income, and follows month changes',
    (tester) async {
      final store = ExpenseStore()..month = DateTime(2024, 1);
      for (final entry in store.entries.toList()) {
        await store.delete(entry.id);
      }
      for (final month in [DateTime(2023, 12), DateTime(2024, 1)]) {
        await store.save(
          description: 'Salary',
          amount: 1000,
          date: month,
          category: 'Salary',
          income: true,
        );
        await store.save(
          description: 'Dinner',
          amount: month.month == 12 ? 100 : 25,
          date: month,
          category: 'Food',
          income: false,
        );
      }
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: ExpenseScope(
                store: store,
                child: const SingleChildScrollView(child: SpendingTrendCard()),
              ),
            ),
          ),
        ),
      );
      expect(
        find.text('RM 75.00 less recorded than the previous month.'),
        findsOneWidget,
      );
      expect(
        tester
            .widgetList<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .map((bar) => bar.value),
        [0, 0, 0, 0, 1, .25],
      );
      expect(tester.takeException(), isNull);
      store.changeMonth(6);
      await tester.pump();
      expect(
        find.text('No expenses recorded in these six months.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      store.dispose();
    },
  );
}
