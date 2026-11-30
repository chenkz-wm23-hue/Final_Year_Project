DateTime expenseToday([DateTime? now]) {
  final malaysiaTime = (now ?? DateTime.now()).toUtc().add(
    const Duration(hours: 8),
  );
  return DateTime(malaysiaTime.year, malaysiaTime.month, malaysiaTime.day);
}

bool isFutureExpenseDate(DateTime date, {DateTime? now}) =>
    DateTime(date.year, date.month, date.day).isAfter(expenseToday(now));

void validateExpenseDate(DateTime date) {
  if (isFutureExpenseDate(date)) throw const ExpenseValidationException();
}

class ExpenseValidationException implements Exception {
  const ExpenseValidationException();
  static const message =
      'Expense date cannot be in the future. Choose today or an earlier date.';
  @override
  String toString() => message;
}
