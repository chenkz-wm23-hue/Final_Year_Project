import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:final_year_project/main.dart' as app;
import 'package:final_year_project/presentation/app_shell.dart';
import 'package:final_year_project/presentation/screens/dashboard_screen.dart';
import 'package:final_year_project/presentation/screens/receipt_scan_screen.dart';
import 'package:final_year_project/presentation/screens/risk_alerts_screen.dart';
import 'package:final_year_project/presentation/state/expense_store.dart';
import 'package:final_year_project/presentation/widgets/finance_charts.dart';

import 'receipt_scan_test.dart' show FixturePicker, receiptImage;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'live budget boundaries and dated receipt across all three screens',
    (tester) async {
      await app.main();
      for (
        var i = 0;
        i < 120 && find.byType(AppShell).evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(
        find.byType(AppShell),
        findsOneWidget,
        reason: 'Sign in on the emulator.',
      );
      await tester.pumpAndSettle();
      final dashboard = find.byType(DashboardScreen);
      final store = ExpenseScope.of(tester.element(dashboard));
      final client = Supabase.instance.client;
      final owner = client.auth.currentUser!.id;
      final current = store.month;
      final currentSpent = store.expense;
      final before = List.of(store.entries);
      final offset = Iterable<int>.generate(36, (i) => -1 - i).firstWhere((
        offset,
      ) {
        final month = DateTime(current.year, current.month + offset);
        return store.repository.budgetFor(month) == null &&
            !before.any(
              (e) => e.date.year == month.year && e.date.month == month.month,
            );
      });
      store.changeMonth(offset);
      final month = store.month;
      final purchase = DateTime(month.year, month.month, 15);
      final monthKey = month.toIso8601String().split('T').first;
      final receiptDate = purchase.toIso8601String().split('T').first;
      final monthLabel = store.monthLabel;
      final marker =
          'Budget receipt QA ${DateTime.now().microsecondsSinceEpoch}';
      final scratch = await Directory.systemTemp.createTemp(
        'budget_receipt_qa',
      );
      addTearDown(() => scratch.delete(recursive: true));
      final fixture = FixturePicker([
        await receiptImage(scratch, '0.21', printedDate: '06/07/2026'),
        await receiptImage(scratch, '0.20', printedDate: receiptDate),
      ]);

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> nav(String name) => tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(name),
        ),
      );

      Future<void> reveal(Finder f) async {
        await tester.scrollUntilVisible(
          f,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
      }

      Future<void> check(double? limit, String? title, {String? notice}) async {
        for (final page in ['Home', 'Budget']) {
          await nav(page);
          final graph = find.byType(BudgetChart);
          await reveal(graph);
          final chart = tester.widget<BudgetChart>(graph);
          expect(chart.spent, .30);
          expect(chart.budget, limit ?? 0);
          if (limit == null) {
            expect(
              find.textContaining('Budget usage will appear'),
              findsOneWidget,
            );
          } else {
            expect(find.text('Spent · RM 0.30'), findsOneWidget);
          }
          if (notice != null) expect(find.textContaining(notice), findsWidgets);
          expect(tester.takeException(), isNull);
        }
        await tap(find.byTooltip('Risk alerts'));
        expect(find.byType(RiskAlertsScreen), findsOneWidget);
        if (title == null) {
          expect(find.text('Monthly budget exceeded'), findsNothing);
          expect(find.text('Approaching budget limit'), findsNothing);
          expect(find.text('Monthly budget fully used'), findsNothing);
          expect(find.textContaining('uses 0%'), findsNothing);
          expect(store.riskAlerts, isEmpty);
        } else {
          expect(find.text(title), findsOneWidget);
          expect(
            find.text('You have spent RM 0.30 of ${money(limit!)}.'),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
        debugPrint(
          'THREE SCREENS PASS $monthLabel spent=0.30 limit=$limit alert=$title',
        );
      }

      double? temporaryBudget;
      try {
        await store.save(
          description: '$marker income',
          amount: 1,
          date: purchase,
          category: 'Allowance',
          income: true,
        );
        await store.save(
          description: '$marker first',
          amount: .10,
          date: purchase,
          category: 'Food',
          income: false,
        );
        await tester.pumpAndSettle();
        Navigator.of(tester.element(dashboard)).push<void>(
          MaterialPageRoute(builder: (_) => ReceiptScanScreen(picker: fixture)),
        );
        await tester.pumpAndSettle();
        await tap(find.text('Choose photo'));
        final chooseDate = find.text(
          'Choose the purchase date on your receipt',
        );
        final add = find.text('Add expense');
        await reveal(chooseDate);
        await reveal(add);
        await tap(add);
        expect(store.expense, .10);
        expect(find.byType(ReceiptScanScreen), findsOneWidget);
        debugPrint(
          'AMBIGUOUS DATE PASS expense was blocked until a date is selected',
        );
        await tester.scrollUntilVisible(
          find.text('Choose photo'),
          -300,
          scrollable: find.byType(Scrollable).first,
        );
        await tap(find.text('Choose photo'));
        final scanned = find.text(
          '${dateLabel(purchase)} · Check scanned date',
        );
        await reveal(scanned);
        await reveal(find.text('Description'));
        final description = find.byType(TextFormField).last;
        await tester.enterText(description, '$marker OCR');
        await reveal(add);
        await tap(add);
        await tester.pumpAndSettle();
        expect(find.byType(ReceiptScanScreen), findsNothing);
        expect(
          store.entries
              .singleWhere((entry) => entry.description == '$marker OCR')
              .date,
          purchase,
        );
        expect(
          store.transactions
                  .forMonth(current)
                  .where((entry) => !entry.income)
                  .map((e) => (e.amount * 100).round())
                  .fold(0, (a, b) => a + b) /
              100,
          currentSpent,
        );
        debugPrint(
          'NATIVE OCR PASS saved 0.20 to $receiptDate and preserved the current month',
        );
        await check(null, null, notice: 'Set a monthly budget');

        for (final (limit, title, notice) in [
          (.37, 'Approaching budget limit', '81% of your budget'),
          (.30, 'Monthly budget fully used', 'used your full budget'),
          (.29, 'Monthly budget exceeded', 'RM 0.01 over budget'),
        ]) {
          await nav('Budget');
          await tap(
            find.text(temporaryBudget == null ? 'Set Budget' : 'Update Budget'),
          );
          await tester.enterText(
            find.byType(TextFormField).last,
            limit.toStringAsFixed(2),
          );
          temporaryBudget = limit;
          await tap(find.text('Save'));
          for (
            var attempt = 0;
            attempt < 120 && find.byType(AlertDialog).evaluate().isNotEmpty;
            attempt++
          ) {
            await tester.pump(const Duration(milliseconds: 250));
          }
          expect(find.byType(AlertDialog), findsNothing);
          expect(store.budget, limit);
          await check(limit, title, notice: notice);
        }
        final income = store.entries.singleWhere(
          (e) => e.description == '$marker income',
        );
        final existing = store.entries.singleWhere(
          (e) => e.description == '$marker first',
        );
        await store.delete(income.id);
        await store.save(
          id: existing.id,
          description: '$marker corrected',
          amount: .10,
          date: purchase,
          category: 'Food',
          income: false,
        );
        expect(
          store.riskAlerts.any(
            (alert) => alert.title == 'Expenses exceed income',
          ),
          isTrue,
        );
        debugPrint('SAME-MONTH EDIT PASS and cash-flow warning remains active');
      } finally {
        for (final entry
            in store.entries
                .where((entry) => entry.description.startsWith(marker))
                .toList()) {
          await store.delete(entry.id);
        }
        if (temporaryBudget != null) {
          await client
              .from('budgets')
              .delete()
              .eq('user_id', owner)
              .eq('month', monthKey)
              .eq('amount', temporaryBudget);
        }
        expect(tester.takeException(), isNull);
      }
    },
  );
}
