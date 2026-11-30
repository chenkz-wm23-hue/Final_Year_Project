abstract interface class SetupIncomeRepository {
  Future<void> recordSetupIncome(double amount, DateTime month);
  Future<void> saveAccountSetup({
    required DateTime month,
    required double income,
    required double budget,
    String? goalName,
    double? goalAmount,
  });
}
