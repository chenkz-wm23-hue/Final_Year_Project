import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:final_year_project/app.dart';
import 'package:final_year_project/business_logic/expense_validation.dart';
import 'package:final_year_project/config/supabase_config.dart';
import 'package:final_year_project/presentation/screens/dashboard_screen.dart';
import 'package:final_year_project/presentation/screens/receipt_scan_screen.dart';
import 'package:final_year_project/presentation/state/expense_store.dart';

import 'receipt_scan_test.dart' show FixturePicker, receiptImage;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a fresh account generates history and rejects a future receipt', (
    tester,
  ) async {
    // The standalone client leaves the app's regular emulator login intact.
    final client = SupabaseClient(
      SupabaseConfig.url,
      SupabaseConfig.publishableKey,
      authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
    );
    final id = DateTime.now().microsecondsSinceEpoch;
    final random = Random.secure();
    final pass =
        'Qz!9${List.generate(24, (_) => random.nextInt(36).toRadixString(36)).join()}';
    final signup = await client.auth.signUp(
      email: 'expense-sample-test-$id@example.org',
      password: pass,
      data: {'full_name': 'Sample Expenses Emulator QA'},
    );
    debugPrint('SAMPLE QA ACCOUNT ${signup.user!.id}');
    expect(
      signup.session,
      isNotNull,
      reason: 'Requires auto-confirm for this test account.',
    );
    addTearDown(client.dispose);
    await tester.pumpWidget(SmartExpenseApp(client: client));

    Future<void> waitFor(Finder finder, {int seconds = 30}) async {
      for (
        var elapsed = 0;
        elapsed < seconds * 4 && finder.evaluate().isEmpty;
        elapsed++
      ) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(finder, findsWidgets);
    }

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> reveal(Finder finder) async {
      await tester.scrollUntilVisible(
        finder,
        260,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
    }

    final skip = find.text('Skip for now');
    await waitFor(skip);
    await tap(skip);
    final generate = find.text('Generate sample data');
    final remove = find.text('Remove sample data');
    await waitFor(generate);
    expect(
      tester.getCenter(generate).dy,
      lessThan(tester.getCenter(find.byTooltip('Add expense')).dy),
    );
    final dashboard = find.byType(DashboardScreen);
    final store = ExpenseScope.of(tester.element(dashboard));
    final selectedMonth = store.month;
    await tap(generate);
    await tap(find.text('Generate'));
    await waitFor(remove);
    final samples = store.entries.where((entry) => entry.isSample).toList();
    final months = {
      for (var diff = 1; diff <= 9; diff++)
        DateTime(selectedMonth.year, selectedMonth.month - diff),
    };
    expect(samples, hasLength(36));
    expect(
      samples.map((e) => DateTime(e.date.year, e.date.month)).toSet(),
      months,
    );
    for (final month in months) {
      final entries = samples.where(
        (entry) =>
            entry.date.year == month.year && entry.date.month == month.month,
      );
      final salary = entries.singleWhere((entry) => entry.income);
      expect(salary.category, 'Salary');
      expect(salary.amount, 1500);
      expect(salary.date, month);
      expect(entries.where((entry) => !entry.income), hasLength(3));
    }
    expect(store.income, 0);
    expect(store.expense, 0);
    await tap(find.byTooltip('Previous month'));
    expect(find.text('Income\nRM 1500.00'), findsOneWidget);
    expect(store.expense, greaterThan(0));
    expect(store.balance, store.income - store.expense);
    await tap(find.byTooltip('Next month'));
    expect(find.text('Income\nRM 0.00'), findsOneWidget);
    debugPrint(
      'SAMPLE HISTORY PASS 9 salaries and 27 expenses in 9 completed months',
    );
    final forecastWait = Stopwatch()..start();
    await reveal(find.text('AI Predictive Analytics'));
    final forecast = find.text('Predicted expenditure for the next month');
    final forecastFailed = find.text(
      'Unable to retrieve predictive analytics.',
    );
    for (var i = 0; i < 240; i++) {
      if (forecast.evaluate().isNotEmpty ||
          forecastFailed.evaluate().isNotEmpty) {
        break;
      }
      await tester.pump(const Duration(milliseconds: 250));
    }
    final timedOut = find.text(
      'The analytics server took too long. Please retry.',
    );
    expect(
      forecast,
      findsOneWidget,
      reason: timedOut.evaluate().isNotEmpty
          ? 'Dashboard showed the forecast timeout message.'
          : 'Dashboard did not show a successful forecast.',
    );
    debugPrint(
      'LIVE FORECAST PASS after ${forecastWait.elapsedMilliseconds} ms',
    );

    final scratch = await Directory.systemTemp.createTemp('future_receipt_qa');
    addTearDown(() => scratch.delete(recursive: true));
    final today = expenseToday();
    final date = DateTime(today.year, today.month, today.day + 1);
    final filename = await receiptImage(
      scratch,
      '7.30',
      printedDate: date.toIso8601String().split('T').first,
    );
    Navigator.of(tester.element(dashboard)).push<void>(
      MaterialPageRoute(
        builder: (_) => ReceiptScanScreen(picker: FixturePicker([filename])),
      ),
    );
    await tester.pumpAndSettle();
    await tap(find.text('Choose photo'));
    final dateMessage = find.textContaining(ExpenseValidationException.message);
    await reveal(dateMessage);
    await reveal(find.text('Add expense'));
    await tap(find.text('Add expense'));
    expect(find.byType(ReceiptScanScreen), findsOneWidget);
    expect(store.entries, hasLength(36));
    await tap(find.text('Expense date'));
    expect(
      tester.widget<DatePickerDialog>(find.byType(DatePickerDialog)).lastDate,
      today,
    );
    await tap(find.text('OK'));
    await reveal(find.text('Add expense'));
    await tap(find.text('Add expense'));
    expect(find.byType(ReceiptScanScreen), findsNothing);
    expect(store.expense, 7.30);
    expect(store.income, 0);
    debugPrint(
      'RECEIPT DATE PASS future date rejected, corrected date saved without income',
    );

    await tap(remove);
    await tap(find.text('Remove'));
    for (var i = 0; i < 120 && store.hasSampleExpenses; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(store.entries, hasLength(1));
    expect(store.entries.single.isSample, isFalse);
    expect(find.text('Generate sample data'), findsNothing);
    expect(tester.takeException(), isNull);
    debugPrint(
      'SAMPLE CLEANUP PASS sample rows removed, real expense preserved',
    );
    await store.delete(store.entries.single.id);
    await tester.pumpWidget(const SizedBox());
    await client.auth.signOut(scope: SignOutScope.local);
  });
}
