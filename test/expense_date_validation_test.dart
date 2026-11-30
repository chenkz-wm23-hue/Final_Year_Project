import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:final_year_project/business_logic/expense_validation.dart';
import 'package:final_year_project/presentation/state/expense_store.dart';
import 'package:final_year_project/presentation/screens/transaction_form_screen.dart';

void main() {
  Future<ExpenseStore> emptyStore() async {
    final store = ExpenseStore();
    for (final entry in store.entries.toList()) {
      await store.delete(entry.id);
    }
    addTearDown(store.dispose);
    return store;
  }

  test(
    'expense creates and edits accept today and past dates without income',
    () async {
      final store = await emptyStore();
      final today = expenseToday();
      final past = DateTime(today.year, today.month, today.day - 10);
      final future = DateTime(today.year, today.month, today.day + 1);
      Future<void> expense({int? id, DateTime? date}) => store.save(
        id: id,
        description: 'Lunch',
        amount: 25,
        date: date ?? today,
        category: 'Food',
        income: false,
      );
      await expense();
      await expense(date: past);
      final id = store.entries.last.id;
      await expectLater(
        expense(date: future),
        throwsA(isA<ExpenseValidationException>()),
      );
      await expectLater(
        expense(id: id, date: future),
        throwsA(isA<ExpenseValidationException>()),
      );
      expect(store.entries, hasLength(2));
      expect(store.entries.last.date, past);
    },
  );

  testWidgets('future month requires an explicit expense date before saving', (
    tester,
  ) async {
    final store = await emptyStore();
    final today = expenseToday();
    store.month = DateTime(today.year, today.month + 1);
    await tester.binding.setSurfaceSize(const Size(800, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => ExpenseScope(store: store, child: child!),
        home: const TransactionFormScreen(income: false),
      ),
    );
    await tester.enterText(find.byType(TextFormField).first, 'Lunch');
    await tester.enterText(find.byType(TextFormField).at(1), '23.45');
    final save = find.text('Save Expense');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(store.entries, isEmpty);
    expect(find.text('Choose today or an earlier date.'), findsOneWidget);
    await tester.ensureVisible(find.text('Date'));
    await tester.tap(find.text('Date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(store.entries.single.date, today);
    expect(store.entries.single.amount, 23.45);
    expect(tester.takeException(), isNull);
  });

  test('the expense calendar rolls over at midnight in Malaysia', () {
    final date = DateTime(2026, 11, 29);
    expect(
      isFutureExpenseDate(date, now: DateTime.utc(2026, 11, 28, 15, 59)),
      isTrue,
    );
    expect(
      isFutureExpenseDate(date, now: DateTime.utc(2026, 11, 28, 16)),
      isFalse,
    );
  });

  testWidgets(
    'manual expense picker ends today and saving works without income',
    (tester) async {
      final store = await emptyStore();
      await tester.binding.setSurfaceSize(const Size(800, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => ExpenseScope(store: store, child: child!),
          home: const TransactionFormScreen(income: false),
        ),
      );
      await tester.enterText(find.byType(TextFormField).at(0), 'Lunch');
      await tester.enterText(find.byType(TextFormField).at(1), '25');
      await tester.ensureVisible(find.text('Date'));
      await tester.tap(find.text('Date'));
      await tester.pumpAndSettle();
      final picker = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(picker.lastDate, expenseToday());
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save Expense'));
      await tester.tap(find.text('Save Expense'));
      await tester.pumpAndSettle();
      expect(store.entries.single.description, 'Lunch');
      expect(store.entries.single.date, expenseToday());
      expect(tester.takeException(), isNull);
    },
  );
}
