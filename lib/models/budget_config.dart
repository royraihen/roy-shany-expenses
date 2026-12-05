import 'dart:convert';
import 'expense.dart';

class BudgetConfig {
  final Map<String, double> categoryBudgets;
  final double monthlyIncome;
  final bool alertAt80Percent;
  final bool autoCarryRecurringBills;
  final bool syncBudgetsToBothPhones;
  final int updatedAtEpochMs;

  const BudgetConfig({
    required this.categoryBudgets,
    this.monthlyIncome = 0.0,
    this.alertAt80Percent = true,
    this.autoCarryRecurringBills = true,
    this.syncBudgetsToBothPhones = true,
    this.updatedAtEpochMs = 0,
  });

  factory BudgetConfig.empty() {
    return BudgetConfig(
      categoryBudgets: {
        for (final cat in Expense.categories) cat: 0.0,
      },
      monthlyIncome: 0.0,
      alertAt80Percent: true,
      autoCarryRecurringBills: true,
      syncBudgetsToBothPhones: true,
      updatedAtEpochMs: 0,
    );
  }

  /// Suggested starter values shown when opening Budget Setup for the first time.
  factory BudgetConfig.suggestedStarter() {
    return const BudgetConfig(
      categoryBudgets: {
        Expense.categoryShany: 1500.0,
        Expense.categoryRoy: 1500.0,
        Expense.categoryAdam: 1500.0,
        Expense.categoryHome: 4000.0,
        Expense.categoryBills: 3500.0,
      },
      monthlyIncome: 0.0,
      alertAt80Percent: true,
      autoCarryRecurringBills: true,
      syncBudgetsToBothPhones: true,
      updatedAtEpochMs: 0,
    );
  }

  double budgetForCategory(String category) {
    final normalized = Expense.normalizeCategory(category);
    return (categoryBudgets[normalized] ?? 0.0).clamp(0.0, double.infinity);
  }

  double get totalBudget => categoryBudgets.values
      .fold(0.0, (sum, value) => sum + (value > 0 ? value : 0.0));

  bool get hasBudget => totalBudget > 0;

  double get projectedSavings =>
      monthlyIncome > 0 ? (monthlyIncome - totalBudget) : 0.0;

  int get savingsRatePct =>
      monthlyIncome > 0 ? ((projectedSavings / monthlyIncome) * 100).round() : 0;

  BudgetConfig copyWith({
    Map<String, double>? categoryBudgets,
    double? monthlyIncome,
    bool? alertAt80Percent,
    bool? autoCarryRecurringBills,
    bool? syncBudgetsToBothPhones,
    int? updatedAtEpochMs,
  }) {
    return BudgetConfig(
      categoryBudgets: categoryBudgets ?? Map<String, double>.from(this.categoryBudgets),
      monthlyIncome: monthlyIncome ?? this.monthlyIncome,
      alertAt80Percent: alertAt80Percent ?? this.alertAt80Percent,
      autoCarryRecurringBills:
          autoCarryRecurringBills ?? this.autoCarryRecurringBills,
      syncBudgetsToBothPhones:
          syncBudgetsToBothPhones ?? this.syncBudgetsToBothPhones,
      updatedAtEpochMs: updatedAtEpochMs ?? this.updatedAtEpochMs,
    );
  }

  Map<String, dynamic> toMap() {
    final normalizedBudgets = <String, double>{
      for (final cat in Expense.categories) cat: budgetForCategory(cat),
    };
    return {
      'categoryBudgets': normalizedBudgets,
      'monthlyIncome': monthlyIncome,
      'alertAt80Percent': alertAt80Percent,
      'autoCarryRecurringBills': autoCarryRecurringBills,
      'syncBudgetsToBothPhones': syncBudgetsToBothPhones,
      'updatedAtEpochMs': updatedAtEpochMs,
    };
  }

  factory BudgetConfig.fromMap(Map<String, dynamic> map) {
    final rawBudgets = map['categoryBudgets'];
    final Map<String, double> parsedBudgets = {
      for (final cat in Expense.categories) cat: 0.0,
    };
    if (rawBudgets is Map) {
      rawBudgets.forEach((key, value) {
        final normalizedCat = Expense.normalizeCategory(key.toString());
        final parsed = value is num
            ? value.toDouble()
            : double.tryParse(value.toString()) ?? 0.0;
        parsedBudgets[normalizedCat] = parsed > 0 ? parsed : 0.0;
      });
    }

    final rawIncome = map['monthlyIncome'];
    final parsedIncome = rawIncome is num
        ? rawIncome.toDouble()
        : double.tryParse(rawIncome?.toString() ?? '') ?? 0.0;

    final rawUpdated = map['updatedAtEpochMs'];
    final parsedUpdated = rawUpdated is int
        ? rawUpdated
        : int.tryParse(rawUpdated?.toString() ?? '') ?? 0;

    return BudgetConfig(
      categoryBudgets: parsedBudgets,
      monthlyIncome: parsedIncome > 0 ? parsedIncome : 0.0,
      alertAt80Percent: map['alertAt80Percent'] != false,
      autoCarryRecurringBills: map['autoCarryRecurringBills'] != false,
      syncBudgetsToBothPhones: map['syncBudgetsToBothPhones'] != false,
      updatedAtEpochMs: parsedUpdated,
    );
  }

  String toJson() => json.encode(toMap());

  factory BudgetConfig.fromJson(String source) =>
      BudgetConfig.fromMap(json.decode(source) as Map<String, dynamic>);
}

/// An expected recurring bill carried over from a previous cycle that has not
/// yet been marked paid in the active 10th-to-9th billing cycle.
class UpcomingRecurringBill {
  final String reason;
  final double estimatedAmount;
  final String defaultSpender;
  final String defaultCreditCard;
  final DateTime lastPaidDate;

  const UpcomingRecurringBill({
    required this.reason,
    required this.estimatedAmount,
    required this.defaultSpender,
    required this.defaultCreditCard,
    required this.lastPaidDate,
  });

  String get normalizedKey => reason.trim().toLowerCase();
}
