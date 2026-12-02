import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:final_year_project/main.dart' as app;
import 'package:final_year_project/business_logic/monthly_budget_savings.dart';
import 'package:final_year_project/presentation/app_shell.dart';
import 'package:final_year_project/presentation/screens/account_setup_screen.dart';
import 'package:final_year_project/presentation/screens/dashboard_screen.dart';
import 'package:final_year_project/presentation/screens/edit_profile_screen.dart';
import 'package:final_year_project/presentation/screens/income_history_screen.dart';
import 'package:final_year_project/presentation/screens/login_screen.dart';
import 'package:final_year_project/presentation/screens/receipt_scan_screen.dart';
import 'package:final_year_project/presentation/screens/register_screen.dart';
import 'package:final_year_project/presentation/screens/splash_screen.dart';
import 'package:final_year_project/presentation/screens/transaction_form_screen.dart';
import 'package:final_year_project/presentation/screens/transactions_screen.dart';
import 'package:final_year_project/presentation/state/expense_store.dart';
import 'package:final_year_project/presentation/theme/app_theme.dart';
import 'package:final_year_project/presentation/widgets/finance_banner.dart';
import 'package:final_year_project/presentation/widgets/finance_charts.dart';

import 'receipt_scan_test.dart' show FixturePicker, receiptImage;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  void check(WidgetTester tester, String name) {
    final context = tester.element(find.byType(Scaffold).last);
    expect(
      Theme.of(context).colorScheme.primary,
      const Color(0xff4841b9),
      reason: name,
    );
    expect(
      Theme.of(context).scaffoldBackgroundColor,
      const Color(0xfff5f6fb),
      reason: name,
    );
    for (final banner in find.byType(FinanceBanner).evaluate()) {
      final decorated = find
          .descendant(
            of: find.byWidget(banner.widget),
            matching: find.byType(DecoratedBox),
          )
          .first;
      final decoration =
          tester.widget<DecoratedBox>(decorated).decoration as BoxDecoration;
      expect(decoration.gradient!.colors, const [
        Color(0xff292656),
        Color(0xff483ead),
        Color(0xff5651be),
      ], reason: name);
    }
    expect(tester.takeException(), isNull, reason: name);
    debugPrint('PURPLE PASS $name');
  }

  testWidgets('signed-in navigation and budget dialogs on Android', (
    tester,
  ) async {
    await app.main();
    for (var i = 0; i < 120 && find.byType(AppShell).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(
      find.byType(AppShell),
      findsOneWidget,
      reason: 'Requires an emulator session signed in with setup completed.',
    );
    await tester.pumpAndSettle();
    final store = ExpenseScope.of(tester.element(find.byType(DashboardScreen)));
    final month = store.monthLabel;
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    Future<void> nav(String label) => tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );
    check(tester, 'Dashboard');
    await nav('Budget');
    check(tester, 'Budget');
    final chart = tester.widget<BudgetChart>(find.byType(BudgetChart));
    expect(chart.budget, store.budget);
    expect(chart.spent, store.expense);
    debugPrint(
      'BUDGET $month limit=${money(chart.budget)} spent=${money(chart.spent)} remaining=${money(store.remaining)}',
    );
    await tap(find.text(store.budget > 0 ? 'Update Budget' : 'Set Budget'));
    expect(find.text('Budget · $month'), findsOneWidget);
    check(tester, 'Budget editor');
    await tap(find.text('Cancel'));
    await tester.scrollUntilVisible(
      find.byIcon(Icons.chevron_left),
      -240,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(find.byIcon(Icons.chevron_left));
    expect(store.monthLabel, isNot(month));
    await tap(find.byIcon(Icons.chevron_right));
    expect(store.monthLabel, month);
    final goal = find.textContaining(RegExp(r'^(Update|Set) saving goal$'));
    await tester.scrollUntilVisible(
      goal,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(goal);
    expect(find.byType(AlertDialog), findsOneWidget);
    check(tester, 'Saving goal editor');
    await tap(find.text('Cancel'));
    final history = find.text('Monthly savings history');
    final budgetHistory = MonthlyBudgetSavings.forYear(
      store.repository,
      store.month.year,
    );
    if (budgetHistory.isNotEmpty) {
      await tester.scrollUntilVisible(
        history,
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(history);
      final row = budgetHistory.first;
      final label = row.overspent > 0
          ? 'Over budget: ${money(row.overspent)}'
          : '${row.closed ? 'Saved' : 'Provisional savings'}: ${money(row.saved)}';
      expect(find.text(label), findsWidgets);
      check(tester, 'Budget savings history');
    }
    await nav('Expense');
    check(tester, 'Expenses');
    await nav('Profile');
    check(tester, 'Profile');
    await tap(find.text('Edit Profile'));
    expect(find.byType(EditProfileScreen), findsOneWidget);
    check(tester, 'Edit Profile');
    await tester.pageBack();
    await tester.pumpAndSettle();
    for (final label in ['Income', 'Recommendations', 'Risk Alerts']) {
      await tap(find.byTooltip('Open navigation menu'));
      await tap(
        find.descendant(of: find.byType(Drawer), matching: find.text(label)),
      );
      check(tester, label);
    }
    await nav('Scan');
    expect(find.byType(ReceiptScanScreen), findsOneWidget);
    check(tester, 'Scanner');
  });

  testWidgets('account and secondary screens with isolated Android fixtures', (
    tester,
  ) async {
    final store = ExpenseStore();
    final dir = await Directory.systemTemp.createTemp('purple_screen_check');
    addTearDown(() => dir.delete(recursive: true));
    final picker = FixturePicker([await receiptImage(dir, '24.50')]);
    Future<void> show(String name, Widget screen) async {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(name),
          theme: buildAppTheme(),
          builder: (_, child) => ExpenseScope(store: store, child: child!),
          home: screen,
        ),
      );
      await tester.pumpAndSettle();
      check(tester, name);
    }

    await show('Welcome', const SplashScreen());
    await show('Login', const LoginScreen());
    await show('Register', const RegisterScreen());
    await show(
      'Account setup',
      AccountSetupScreen(
        monthLabel: 'November 2026',
        onComplete: (_, _, _, _) async {},
        onSignOut: () async {},
      ),
    );
    await show('All transactions', const Scaffold(body: TransactionsScreen()));
    await show('Income history', const IncomeHistoryScreen());
    for (final income in [false, true]) {
      await show(
        'Add transaction income=$income',
        TransactionFormScreen(income: income),
      );
      await show(
        'Edit transaction income=$income',
        TransactionFormScreen(
          income: income,
          entry: store.entries.firstWhere((e) => e.income == income),
        ),
      );
    }
    await show('Receipt capture', ReceiptScanScreen(picker: picker));
    await tester.tap(find.text('Choose photo'));
    for (
      var i = 0;
      i < 80 && find.text('Review your receipt').evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(find.text('Receipt summary'), findsOneWidget);
    expect(find.text('Review your receipt'), findsOneWidget);
    check(tester, 'Receipt summary');
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
}
