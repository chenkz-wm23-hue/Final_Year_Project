import 'package:flutter/material.dart';

import '../../data/repositories/expense_repository.dart';
import '../../data/repositories/saving_repository.dart';
import '../../data/repositories/sample_expense_repository.dart';
import '../../data/models/saving_plan.dart';
import '../../data/repositories/insight_repository.dart';
import '../../data/repositories/in_memory_expense_repository.dart';
import '../../data/models/transaction.dart';
import '../../data/models/recommendation.dart';
import '../../data/models/risk_alert.dart';
import '../../business_logic/transaction_management.dart';
import '../../business_logic/budget_management.dart';
import '../../business_logic/dashboard_calculation.dart';
import '../../business_logic/expense_categorisation.dart';
import '../../business_logic/category_suggestion.dart';
import '../../business_logic/profile_management.dart';
import '../../business_logic/rule_based_recommendation.dart';
import '../../business_logic/rule_based_risk_evaluator.dart';
import '../../business_logic/savings_progress.dart';
export '../../data/models/transaction.dart';
export '../../data/models/category.dart';
export '../../data/models/risk_alert.dart';

String money(double value) => 'RM ${value.toStringAsFixed(2)}';
String dateLabel(DateTime date) => '${date.day}/${date.month}/${date.year}';

/// Presentation state: delegates operations to business services.
class ExpenseStore extends ChangeNotifier {
  ExpenseStore({ExpenseRepository? repository})
    : repository = repository ?? InMemoryExpenseRepository();
  final ExpenseRepository repository;
  int dataRevision = 0;
  bool _disposed = false;
  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  late final transactions = TransactionManagement(repository);
  late final budgets = BudgetManagement(repository);
  late final profiles = ProfileManagement(repository);
  final calculator = const DashboardCalculation();
  final recommendationService = const RuleBasedRecommendation();
  final riskService = const RuleBasedRiskEvaluator();
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  List<TransactionEntry> get entries => repository.transactions;
  bool get hasSampleExpenses =>
      entries.any((entry) => entry.isSample) ||
      repository.monthlyBudgets.any((budget) => budget.isSample);
  bool get showSampleExpenseAction =>
      repository is SampleExpenseRepository &&
      (hasSampleExpenses || entries.every((entry) => entry.income));

  Future<void> setSampleExpenses({required bool enabled}) async {
    final sampleRepository = repository as SampleExpenseRepository;
    if (enabled) {
      await sampleRepository.generateSampleExpenses();
    } else {
      await sampleRepository.clearSampleExpenses();
    }
    dataRevision++;
    notifyListeners();
  }

  List<TransactionEntry> get monthly => transactions.forMonth(month);
  DashboardSummary get summary => calculator.calculate(monthly, budget);
  InsightRepository? get _insights => switch (repository) {
    final InsightRepository insights => insights,
    _ => null,
  };
  List<Recommendation> get recommendations {
    final insights = _insights;
    if (insights != null && !insights.recommendationsUnavailable) {
      return insights.recommendationsFor(month);
    }
    return recommendationService.generate(summary);
  }

  List<RiskAlert> get riskAlerts =>
      _insights?.riskAlertsFor(month) ?? riskService.evaluate(summary);
  bool get recommendationsUnavailable =>
      _insights?.recommendationsUnavailable ?? false;
  bool get riskAlertsUnavailable => _insights?.riskAlertsUnavailable ?? false;
  bool get insightsUnavailable =>
      recommendationsUnavailable || riskAlertsUnavailable;
  Future<void> refreshInsights() async {
    final insights = _insights;
    if (insights != null) {
      await insights.refreshInsights();
      notifyListeners();
    }
  }

  String get name => repository.user.name;
  String get email => repository.user.email;
  String get phone => repository.user.phone;
  String get address => repository.user.address;
  String get monthLabel =>
      '${const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][month.month - 1]} ${month.year}';
  double get income => summary.income;
  double get expense => summary.expense;
  double get balance => summary.balance;
  SavingPlan? get savingPlan => repository is SavingRepository
      ? (repository as SavingRepository).savingPlan
      : null;
  SavingsProgress get savingsProgress =>
      SavingsProgress.calculate(repository, savingPlan, month);
  double get plannedMonthlySavings => savingsProgress.plannedThisMonth;
  double get monthlySavings => savingsProgress.reservedThisMonth;
  double get availableAfterSavings =>
      ((balance * 100).round() - (monthlySavings * 100).round()) / 100;
  Future<void> saveSavingGoal(
    String name,
    double target,
    double monthly,
  ) async {
    if (repository is! SavingRepository) {
      throw StateError('Savings unavailable');
    }
    await (repository as SavingRepository).saveSavingGoal(
      name,
      target,
      monthly,
    );
    dataRevision++;
    notifyListeners();
  }

  double get budget => budgets.amountFor(month);
  double get remaining => summary.remaining;
  double get ratio => summary.ratio;
  Map<String, double> get categoryTotals => summary.categoryTotals;
  List<MapEntry<String, double>> get categoriesBySpending =>
      categoryTotals.entries.toList()..sort((a, b) {
        final byAmount = b.value.compareTo(a.value);
        return byAmount == 0 ? a.key.compareTo(b.key) : byAmount;
      });
  void changeMonth(int offset) {
    month = DateTime(month.year, month.month + offset);
    notifyListeners();
  }

  Future<void> setBudget(double value) async {
    await budgets.save(month, value);
    dataRevision++;
    notifyListeners();
  }

  Future<void> save({
    int? id,
    required String description,
    required double amount,
    required DateTime date,
    required String category,
    required bool income,
    String? receiptPath,
    String? merchant,
  }) async {
    await transactions.save(
      id: id,
      description: description,
      amount: amount,
      date: date,
      category: category,
      income: income,
      receiptPath: receiptPath,
      merchant: merchant,
    );
    dataRevision++;
    notifyListeners();
  }

  Future<void> delete(int id) async {
    await transactions.delete(id);
    dataRevision++;
    notifyListeners();
  }

  Future<void> updateProfile(
    String name,
    String email,
    String phone,
    String address,
  ) async {
    await profiles.update(name, email, phone, address);
    notifyListeners();
  }

  HybridExpenseCategorisation get categorisation =>
      HybridExpenseCategorisation(ExpenseCategorisation(repository.keywords));
  CategorySuggestion categorySuggestion(String text) =>
      categorisation.suggest(text);
  CategorySuggestion receiptCategorySuggestion(List<String> lines) =>
      categorisation.suggestReceipt(lines);
  String suggestCategory(String text) => categorySuggestion(text).category;
  String suggestReceiptCategory(List<String> lines) =>
      receiptCategorySuggestion(lines).category;
}

class ExpenseScope extends InheritedNotifier<ExpenseStore> {
  const ExpenseScope({
    super.key,
    required ExpenseStore store,
    required super.child,
  }) : super(notifier: store);
  static ExpenseStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ExpenseScope>()!.notifier!;
}
