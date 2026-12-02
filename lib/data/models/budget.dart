class MonthlyBudget {
  final int year, month;
  final double amount;
  final bool isSample;
  const MonthlyBudget({
    required this.year,
    required this.month,
    required this.amount,
    this.isSample = false,
  });
  String get key => '$year-$month';
}
