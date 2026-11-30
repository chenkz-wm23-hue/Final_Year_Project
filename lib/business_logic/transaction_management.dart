import 'dart:async';

import '../data/repositories/expense_repository.dart';
import '../data/models/transaction.dart';
import 'expense_validation.dart';

class TransactionManagement {
  final ExpenseRepository repository;
  const TransactionManagement(this.repository);
  List<TransactionEntry> forMonth(DateTime month) =>
      repository.transactions
          .where(
            (e) => e.date.year == month.year && e.date.month == month.month,
          )
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));
  FutureOr<void> save({
    int? id,
    required String description,
    required double amount,
    required DateTime date,
    required String category,
    required bool income,
    String? receiptPath,
    String? merchant,
  }) {
    if (description.trim().isEmpty || !amount.isFinite || amount <= 0) {
      throw ArgumentError('Enter a description and positive amount.');
    }
    if (!income) validateExpenseDate(date);
    final previous = repository.transactions
        .where((entry) => entry.id == id)
        .firstOrNull;
    return repository.upsertTransaction(
      TransactionEntry(
        id: id ?? repository.nextTransactionId(),
        description: description.trim(),
        category: category,
        amount: amount,
        date: date,
        income: income,
        isSample: previous?.isSample ?? false,
        receiptPath: receiptPath ?? previous?.receiptPath,
        merchant: merchant ?? previous?.merchant,
      ),
    );
  }

  FutureOr<void> delete(int id) => repository.deleteTransaction(id);
}
