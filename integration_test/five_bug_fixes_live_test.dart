import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:final_year_project/app.dart';
import 'package:final_year_project/business_logic/expense_validation.dart';
import 'package:final_year_project/business_logic/receipt_exchange.dart';
import 'package:final_year_project/config/supabase_config.dart';
import 'package:final_year_project/presentation/screens/dashboard_screen.dart';
import 'package:final_year_project/presentation/screens/receipt_scan_screen.dart';
import 'package:final_year_project/presentation/screens/transaction_form_screen.dart';
import 'package:final_year_project/presentation/state/expense_store.dart';
import 'package:final_year_project/presentation/widgets/saving_goal_dialog.dart';

import 'receipt_scan_test.dart' show FixturePicker, receiptImage;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('five fixes save correctly on a disposable account', (
    tester,
  ) async {
    final client = SupabaseClient(
      SupabaseConfig.url,
      SupabaseConfig.publishableKey,
      authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
    );
    addTearDown(client.dispose);
    final id = DateTime.now().microsecondsSinceEpoch;
    final random = Random.secure();
    final password =
        'Fq!7${List.generate(24, (_) => random.nextInt(36).toRadixString(36)).join()}';
    final signup = await client.auth.signUp(
      email: 'five-fixes-test-$id@example.org',
      password: password,
      data: {'full_name': 'Five Bug Fixes Emulator QA'},
    );
    final owner = signup.user!.id;
    debugPrint('FIVE FIXES QA ACCOUNT $owner');
    expect(signup.session, isNotNull);
    await tester.pumpWidget(SmartExpenseApp(client: client));

    Future<void> until(bool Function() ready) async {
      for (var i = 0; i < 120 && !ready(); i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(ready(), isTrue);
      await tester.pumpAndSettle();
    }

    Future<void> button(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> reveal(Finder finder) async {
      await tester.scrollUntilVisible(
        finder,
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
    }

    Future<void> enter(int index, String value) async {
      final formField = find.byType(TextFormField).at(index);
      await tester.ensureVisible(formField);
      await tester.enterText(formField, value);
      await tester.pumpAndSettle();
    }

    await until(() => find.text('Auto-allocate').evaluate().isNotEmpty);
    await enter(0, '1000.10');
    await button(find.text('Auto-allocate'));
    await button(find.text('Use 80/20 plan'));
    await enter(2, 'Laptop');
    await enter(3, '600');
    await button(find.text('Finish setup'));
    final dashboard = find.byType(DashboardScreen);
    await until(() => dashboard.evaluate().isNotEmpty);
    final store = ExpenseScope.of(tester.element(dashboard));
    expect(store.income, 1000.10);
    expect(store.budget, 800.08);
    expect(store.savingPlan!.monthlyAmount, 200.02);
    expect(
      client.auth.currentUser!.userMetadata!['onboarding_completed'],
      true,
    );
    final saved = await client
        .from('saving_goals')
        .select('monthly_amount')
        .eq('user_id', owner)
        .single();
    expect(saved['monthly_amount'], 200.02);
    debugPrint(
      'SETUP PASS RM1000.10 salary, RM800.08 budget and RM200.02 monthly goal persisted',
    );

    final nav = find.byType(NavigationBar);
    Future<void> go(String label) =>
        button(find.descendant(of: nav, matching: find.text(label)));
    await go('Budget');
    final editGoal = find.text('Update saving goal');
    await reveal(editGoal);
    await button(editGoal);
    for (final invalid in ['NaN', 'Infinity']) {
      await enter(1, invalid);
      expect(find.byType(SavingGoalDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await enter(1, '750');
    await enter(2, '220.50');
    await button(find.text('Save goal'));
    await until(() => find.byType(SavingGoalDialog).evaluate().isEmpty);
    final goal = await client
        .from('saving_goals')
        .select('target,monthly_amount')
        .eq('user_id', owner)
        .single();
    expect(goal['target'], 750);
    expect(goal['monthly_amount'], 220.50);
    debugPrint(
      'GOAL PASS NaN and Infinity stayed on form, corrected RM220.50 saved',
    );

    await go('Home');
    final prev = find.byTooltip('Previous month');
    await reveal(prev);
    await button(prev);
    final selected = store.month;
    final addManual = find.text('Add Expense');
    await reveal(addManual);
    await button(addManual);
    final today = expenseToday();
    final lastDay = DateTime(selected.year, selected.month + 1, 0).day;
    final expectedDate = DateTime(
      selected.year,
      selected.month,
      min(today.day, lastDay),
    );
    expect(find.text(dateLabel(expectedDate)), findsOneWidget);
    await enter(0, 'Historical QA expense');
    await enter(1, '17.30');
    await button(find.text('Save Expense'));
    await until(() => find.byType(TransactionFormScreen).evaluate().isEmpty);
    expect(store.month, selected);
    expect(store.expense, 17.30);
    final historical = await client
        .from('transactions')
        .select('transaction_date')
        .eq('user_id', owner)
        .eq('description', 'Historical QA expense')
        .single();
    expect(
      historical['transaction_date'],
      expectedDate.toIso8601String().split('T').first,
    );
    debugPrint('HISTORICAL EXPENSE PASS saved in selected month');

    final dir = await Directory.systemTemp.createTemp('five_bug_receipt_qa');
    addTearDown(() => dir.delete(recursive: true));
    final local = await receiptImage(
      dir,
      '73.40',
      footer: 'Exchange rate USD 1 = RM 4.10',
    );
    final foreign = await receiptImage(
      dir,
      '73.41',
      currency: 'USD',
      footer: 'Exchange rate USD 1 = MYR 4.10',
    );
    const realPhoto = String.fromEnvironment('QA_RESTAURANT_PHOTO');
    final restaurant = realPhoto.isEmpty
        ? await receiptImage(dir, '136.00', printedDate: '16/08/72')
        : realPhoto;
    final picker = FixturePicker([local, foreign, restaurant]);
    Future<void> scan() async {
      Navigator.of(tester.element(dashboard)).push<void>(
        MaterialPageRoute(builder: (_) => ReceiptScanScreen(picker: picker)),
      );
      await tester.pumpAndSettle();
      await button(find.text('Choose photo'));
    }

    Future<void> saveReceipt() async {
      final add = find.text('Add expense');
      await reveal(add);
      await button(add);
      await until(() => find.byType(ReceiptScanScreen).evaluate().isEmpty);
    }

    try {
      await scan();
      await until(
        () => find
            .text('Check the RM amount before adding your expense.')
            .evaluate()
            .isNotEmpty,
      );
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        '73.40',
      );
      await saveReceipt();
      expect(
        store.entries.where((e) => e.receiptPath != null).single.amount,
        73.40,
      );
      await scan();
      await until(
        () => find.textContaining('1 USD = RM').evaluate().isNotEmpty,
      );
      final usdRate = await latestReceiptRate('USD');
      final converted = double.parse((73.41 * usdRate.rate).toStringAsFixed(2));
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        converted.toStringAsFixed(2),
      );
      await saveReceipt();
      expect(
        store.entries.any(
          (e) => e.receiptPath != null && e.amount == converted,
        ),
        isTrue,
      );
      debugPrint(
        'CURRENCY PASS RM73.40 stayed RM73.40 and USD73.41 saved as RM ${converted.toStringAsFixed(2)}',
      );

      await scan();
      final invalidDate = find.text(ExpenseValidationException.message);
      await reveal(invalidDate);
      final before = store.entries.length;
      await reveal(find.text('Add expense'));
      await button(find.text('Add expense'));
      expect(store.entries, hasLength(before));
      final dateTile = find.text('Expense date');
      await tester.ensureVisible(dateTile);
      await button(dateTile);
      final dialog = find.byType(DatePickerDialog);
      final localizations = MaterialLocalizations.of(tester.element(dialog));
      await button(find.byTooltip(localizations.inputDateModeButtonLabel));
      final historicalDate = DateTime(2022, 6, 16);
      await tester.enterText(
        find.descendant(of: dialog, matching: find.byType(TextFormField)),
        localizations.formatCompactDate(historicalDate),
      );
      await button(find.text('OK'));
      expect(find.text(dateLabel(historicalDate)), findsOneWidget);
      await saveReceipt();
      final savedReceipt = await client
          .from('transactions')
          .select('transaction_date')
          .eq('user_id', owner)
          .eq('amount', 136)
          .single();
      expect(savedReceipt['transaction_date'], '2022-06-16');
      expect(tester.takeException(), isNull);
      debugPrint(
        'RECEIPT DATE PASS future OCR date withheld, 16 June 2022 saved',
      );
    } finally {
      for (final entry
          in store.entries
              .where((entry) => entry.receiptPath != null)
              .toList()) {
        await store.delete(entry.id);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });
}
