import 'dart:typed_data';

import 'receipt_repository.dart';
import 'setup_income_repository.dart';
import 'sample_expense_repository.dart';
import 'saving_repository.dart';
import '../models/saving_plan.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'expense_repository.dart';
import 'insight_repository.dart';
import '../models/recommendation.dart';
import '../models/risk_alert.dart';
import '../models/transaction.dart';
import '../models/user.dart';
import '../models/budget.dart';
import '../models/category.dart';
import '../models/keyword.dart';

/// One repository per authenticated account. Cache changes only after server success.
class SupabaseExpenseRepository
    implements
        ExpenseRepository,
        InsightRepository,
        ReceiptRepository,
        SavingRepository,
        SampleExpenseRepository,
        SetupIncomeRepository {
  SupabaseExpenseRepository(this.client, this.userId);
  final SupabaseClient client;
  final String userId;

  @override
  Future<void> saveAccountSetup({
    required DateTime month,
    required double income,
    required double budget,
    String? goalName,
    double? goalAmount,
  }) async {
    _checkSession();
    await client
        .rpc(
          'save_account_setup',
          params: {
            'p_month': _date(DateTime(month.year, month.month)),
            'p_income': income,
            'p_budget': budget,
            'p_goal_name': goalName,
            'p_goal_amount': goalAmount,
          },
        )
        .timeout(const Duration(seconds: 30));
    await load();
  }

  @override
  Future<void> generateSampleExpenses() async {
    _checkSession();
    await client
        .rpc('generate_sample_expenses')
        .timeout(const Duration(seconds: 30));
    await load();
  }

  @override
  Future<void> clearSampleExpenses() async {
    _checkSession();
    await client
        .rpc('clear_sample_expenses')
        .timeout(const Duration(seconds: 30));
    await load();
  }

  @override
  Future<void> recordSetupIncome(double amount, DateTime month) async {
    _checkSession();
    await client
        .rpc(
          'record_setup_income',
          params: {
            'p_amount': amount,
            'p_month': _date(DateTime(month.year, month.month)),
          },
        )
        .timeout(const Duration(seconds: 20));
    await load();
  }

  @override
  SavingPlan? savingPlan;

  @override
  Future<void> refreshSavings() async {
    _checkSession();
    await client
        .rpc('refresh_saving_goal')
        .timeout(const Duration(seconds: 20));
    final goal = await client
        .from('saving_goals')
        .select()
        .eq('user_id', userId)
        .maybeSingle();
    final allocations = await client
        .from('saving_allocations')
        .select()
        .eq('user_id', userId)
        .order('month');
    _checkSession();
    savingPlan = goal == null
        ? null
        : SavingPlan(
            name: goal['name'] as String,
            target: (goal['target'] as num).toDouble(),
            monthlyAmount: (goal['monthly_amount'] as num).toDouble(),
            startMonth: DateTime.tryParse(goal['start_month'] as String? ?? ''),
            completedAt: DateTime.tryParse(
              goal['completed_at'] as String? ?? '',
            ),
            allocations: {
              for (final row in allocations)
                DateTime.parse(row['month'] as String): (row['amount'] as num)
                    .toDouble(),
            },
          );
  }

  @override
  Future<void> saveSavingGoal(
    String name,
    double target,
    double monthly,
  ) async {
    _checkSession();
    await client
        .rpc(
          'save_saving_goal',
          params: {'p_name': name, 'p_target': target, 'p_monthly': monthly},
        )
        .timeout(const Duration(seconds: 20));
    await refreshSavings();
  }

  static const receiptBucket = 'expense-receipts';
  @override
  Future<String> uploadReceipt(String key, Uint8List png) async {
    _checkSession();
    if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(key) ||
        png.isEmpty ||
        png.length > 15728640) {
      throw ArgumentError('Invalid receipt image');
    }
    final path = '$userId/$key.png';
    await client.storage
        .from(receiptBucket)
        .uploadBinary(
          path,
          png,
          fileOptions: const FileOptions(
            contentType: 'image/png',
            upsert: true,
          ),
        )
        .timeout(const Duration(seconds: 30));
    _checkSession();
    return path;
  }

  @override
  Future<Uint8List> downloadReceipt(String path) async {
    _checkSession();
    if (!path.startsWith('$userId/')) throw StateError('Receipt access denied');
    final bytes = await client.storage
        .from(receiptBucket)
        .download(path)
        .timeout(const Duration(seconds: 30));
    _checkSession();
    return bytes;
  }

  @override
  Future<List<TransactionEntry>> receiptCandidates(
    DateTime date,
    double amount,
  ) async {
    _checkSession();
    final rows = await client
        .from('transactions')
        .select()
        .eq('user_id', userId)
        .eq('transaction_type', 'expense')
        .eq('transaction_date', _date(date))
        .gte('amount', amount - .011)
        .lte('amount', amount + .011)
        .limit(100)
        .timeout(const Duration(seconds: 20));
    _checkSession();
    return rows.map(_transaction).toList();
  }

  List<TransactionEntry> _entries = [];
  List<MonthlyBudget> _budgets = [];
  List<Map<String, dynamic>> _categoryRows = [];
  List<CategoryKeyword> _keywords = [];
  List<Map<String, dynamic>> _recommendations = [], _alerts = [];
  int _insightsRefreshId = 0;
  @override
  bool recommendationsUnavailable = false;
  @override
  bool riskAlertsUnavailable = false;

  @override
  List<Recommendation> recommendationsFor(DateTime month) => _recommendations
      .where((r) => r['month'] == _date(DateTime(month.year, month.month)))
      .map(
        (r) => Recommendation(
          title: r['title'] as String,
          description: r['description'] as String,
          label: r['label'] as String,
        ),
      )
      .toList();

  @override
  List<RiskAlert> riskAlertsFor(DateTime month) => _alerts
      .where((r) => r['month'] == _date(DateTime(month.year, month.month)))
      .map(
        (r) => RiskAlert(
          title: r['title'] as String,
          description: r['description'] as String,
          label: r['label'] as String,
          severity: r['severity'] == 'high'
              ? RiskSeverity.high
              : RiskSeverity.warning,
        ),
      )
      .toList();

  @override
  Future<void> refreshInsights() async {
    final refreshId = ++_insightsRefreshId;
    final [recommendations, alerts] = await Future.wait([
      _readInsights('recommendations'),
      _readInsights('risk_alerts'),
    ]);
    if (refreshId != _insightsRefreshId) return;
    _recommendations = recommendations ?? [];
    _alerts = alerts ?? [];
    recommendationsUnavailable = recommendations == null;
    riskAlertsUnavailable = alerts == null;
  }

  Future<List<Map<String, dynamic>>?> _readInsights(String table) async {
    try {
      _checkSession();
      final rows = await _readAll(
        table,
        owned: true,
      ).timeout(const Duration(seconds: 10));
      _checkSession();
      return rows;
    } catch (_) {
      // Source writes may already be committed. Do not report a failed save
      // and encourage a duplicate transaction just because this read failed.
      return null;
    }
  }

  UserProfile _user = const UserProfile(name: '', email: '');
  void _checkSession() {
    if (client.auth.currentUser?.id != userId) {
      throw StateError('Your session changed. Please sign in again.');
    }
  }

  Future<List<Map<String, dynamic>>> _readAll(
    String table, {
    bool owned = false,
  }) async {
    final rows = <Map<String, dynamic>>[];
    for (int offset = 0; ; offset += 500) {
      var query = client.from(table).select();
      if (owned) query = query.eq('user_id', userId);
      final page = await query.order('id').range(offset, offset + 499);
      rows.addAll(page);
      if (page.length < 500) return rows;
    }
  }

  Future<void> load() async {
    _checkSession();
    // The server chooses the actual calendar month and deduplicates retries.
    await client.rpc('refresh_monthly_salary');
    await refreshSavings();
    _checkSession();
    final categories = await _readAll('categories');
    final keywords = await _readAll('keywords');
    final profile = await client
        .from('profiles')
        .select()
        .eq('id', userId)
        .single();
    final transactions = await _readAll('transactions', owned: true);
    final budgets = await _readAll('budgets', owned: true);
    _checkSession();
    _categoryRows = categories;
    _keywords = keywords
        .map(
          (r) => CategoryKeyword(
            r['keyword'] as String,
            categories.firstWhere((c) => c['id'] == r['category_id'])['name']
                as String,
          ),
        )
        .toList();
    _user = UserProfile(
      name: profile['full_name'] as String,
      email: client.auth.currentUser!.email ?? '',
      phone: profile['phone'] as String,
      address: profile['address'] as String,
    );
    _entries = transactions.map(_transaction).toList();
    _budgets = budgets.map((r) {
      final month = DateTime.parse(r['month'] as String);
      return MonthlyBudget(
        year: month.year,
        month: month.month,
        amount: (r['amount'] as num).toDouble(),
        isSample: r['is_sample'] == true,
      );
    }).toList();
    await refreshInsights();
  }

  TransactionEntry _transaction(Map<String, dynamic> row) => TransactionEntry(
    id: (row['id'] as num).toInt(),
    description: row['description'] as String,
    category:
        _categoryRows.firstWhere((c) => c['id'] == row['category_id'])['name']
            as String,
    amount: (row['amount'] as num).toDouble(),
    date: DateTime.parse(row['transaction_date'] as String),
    income: row['transaction_type'] == 'income',
    isSample: row['is_sample'] == true,
    receiptPath: row['receipt_path'] as String?,
    merchant: row['receipt_merchant'] as String?,
  );
  @override
  List<TransactionEntry> get transactions => List.unmodifiable(_entries);
  // Zero is a new-entry marker. Supabase generates the actual ID on INSERT.
  @override
  int nextTransactionId() => 0;
  @override
  Future<void> upsertTransaction(TransactionEntry entry) async {
    _checkSession();
    final type = entry.income ? 'income' : 'expense';
    final category = _categoryRows.firstWhere(
      (c) => c['name'] == entry.category && c['transaction_type'] == type,
    );
    final values = {
      'user_id': userId,
      'description': entry.description,
      'amount': entry.amount,
      'transaction_date': _date(entry.date),
      'transaction_type': type,
      'category_id': category['id'],
      if (entry.receiptPath != null) 'receipt_path': entry.receiptPath,
      if (entry.merchant != null) 'receipt_merchant': entry.merchant,
    };
    final Map<String, dynamic> row;
    if (entry.id == 0) {
      row = entry.receiptPath == null
          ? await client.from('transactions').insert(values).select().single()
          : await client
                .from('transactions')
                .upsert(values, onConflict: 'user_id,receipt_path')
                .select()
                .single();
    } else {
      row = await client
          .from('transactions')
          .update(values)
          .eq('id', entry.id)
          .eq('user_id', userId)
          .select()
          .single();
    }
    _checkSession();
    final saved = _transaction(row);
    _entries = [..._entries.where((e) => e.id != saved.id), saved];
    await refreshInsights();
  }

  @override
  Future<void> deleteTransaction(int id) async {
    _checkSession();
    final receiptPath = _entries
        .where((entry) => entry.id == id)
        .firstOrNull
        ?.receiptPath;
    await client
        .from('transactions')
        .delete()
        .eq('id', id)
        .eq('user_id', userId)
        .select()
        .single();
    _checkSession();
    _entries = _entries.where((e) => e.id != id).toList();
    if (receiptPath != null) {
      try {
        await client.storage
            .from(receiptBucket)
            .remove([receiptPath])
            .timeout(const Duration(seconds: 15));
      } catch (_) {
        // The expense deletion is already committed. Do not report it as failed.
        // A failed cleanup leaves a private orphan, never a public receipt.
      }
    }
    await refreshInsights();
  }

  @override
  MonthlyBudget? budgetFor(DateTime month) {
    for (final budget in _budgets) {
      if (budget.year == month.year && budget.month == month.month) {
        return budget;
      }
    }
    return null;
  }

  @override
  Iterable<MonthlyBudget> get monthlyBudgets => List.unmodifiable(_budgets);

  @override
  Future<void> saveBudget(MonthlyBudget budget) async {
    _checkSession();
    final row = await client
        .from('budgets')
        .upsert({
          'user_id': userId,
          'month': _date(DateTime(budget.year, budget.month)),
          'amount': budget.amount,
        }, onConflict: 'user_id,month')
        .select()
        .single();
    _checkSession();
    final saved = MonthlyBudget(
      year: budget.year,
      month: budget.month,
      amount: (row['amount'] as num).toDouble(),
      isSample: row['is_sample'] == true,
    );
    _budgets = [..._budgets.where((b) => b.key != saved.key), saved];
    await refreshInsights();
  }

  @override
  UserProfile get user => _user;
  @override
  Future<void> saveUser(UserProfile profile) async {
    _checkSession();
    // Email is owned by Auth, not the profiles table. The profile form is read-only for email.
    await client
        .from('profiles')
        .update({
          'full_name': profile.name,
          'phone': profile.phone,
          'address': profile.address,
        })
        .eq('id', userId)
        .select()
        .single();
    _checkSession();
    _user = UserProfile(
      name: profile.name,
      email: client.auth.currentUser!.email ?? '',
      phone: profile.phone,
      address: profile.address,
    );
  }

  @override
  List<Category> get categories => _categoryRows
      .map(
        (r) => Category(
          r['name'] as String,
          income: r['transaction_type'] == 'income',
        ),
      )
      .toList();
  @override
  List<CategoryKeyword> get keywords => List.unmodifiable(_keywords);
  static String _date(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
