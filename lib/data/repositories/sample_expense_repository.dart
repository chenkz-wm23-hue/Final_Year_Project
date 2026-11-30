abstract interface class SampleExpenseRepository {
  Future<void> generateSampleExpenses();
  Future<void> clearSampleExpenses();
}
