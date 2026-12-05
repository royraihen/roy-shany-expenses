import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../models/billing_cycle.dart';
import '../models/expense.dart';
import '../services/auto_sync_service.dart';
import '../services/database_helper.dart';
import '../services/rasb_file_service.dart';
import '../utils/formatters.dart';

class CycleSummary {
  final BillingCycle cycle;
  final double totalAmount;
  final double royTotal;
  final double shanyTotal;
  final Map<String, double> categoryTotals;
  final int transactionCount;

  const CycleSummary({
    required this.cycle,
    required this.totalAmount,
    required this.royTotal,
    required this.shanyTotal,
    required this.categoryTotals,
    required this.transactionCount,
  });
}

class SyncResult {
  final int importedCount;
  final int duplicateCount;
  final List<Expense> importedExpenses;

  const SyncResult({
    required this.importedCount,
    required this.duplicateCount,
    this.importedExpenses = const [],
  });
}

class ExpenseProvider extends ChangeNotifier {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  List<Expense> _allExpenses = [];
  final Set<String> _deletedIds = {};
  int _lastAppliedClearAllEpochMs = 0;
  String? _pairingPassword;
  String? _pendingNotificationBanner;
  bool _isLoading = true;
  bool _isSyncingCloud = false;
  Timer? _autoSyncTimer;

  ExpenseProvider() {
    _autoSyncTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => syncWithCloudSilently(),
    );
  }

  @override
  void dispose() {
    _autoSyncTimer?.cancel();
    super.dispose();
  }

  List<Expense> get allExpenses => List.unmodifiable(_allExpenses);
  bool get isLoading => _isLoading;
  bool get isSyncingCloud => _isSyncingCloud;
  String? get pairingPassword => _pairingPassword;
  bool get isPaired =>
      _pairingPassword != null && _pairingPassword!.trim().isNotEmpty;

  String? consumeNotificationBanner() {
    final msg = _pendingNotificationBanner;
    _pendingNotificationBanner = null;
    return msg;
  }

  DateTime get now => DateTime.now();

  /// Loads all expenses and the one-time pairing password from local storage,
  /// then triggers automatic background cloud sync if paired.
  Future<void> loadExpenses({bool syncCloud = true}) async {
    try {
      _pairingPassword = await _dbHelper.getPairingPassword();
      _allExpenses = await _dbHelper.getAllExpenses();
    } finally {
      _isLoading = false;
      notifyListeners();
    }

    if (syncCloud && isPaired) {
      unawaited(syncWithCloudSilently());
    }
  }

  /// Sets and persists the one-time secret pairing password, then immediately syncs.
  Future<int> setPairingPassword(String password) async {
    final cleaned = password.trim();
    await _dbHelper.setPairingPassword(cleaned);
    _pairingPassword = cleaned;
    notifyListeners();
    return syncWithCloudSilently();
  }

  /// Automatically merges expenses between Roy's Android and Shany's iPhone in the background
  /// using the encrypted channel derived from [_pairingPassword].
  Future<int> syncWithCloudSilently() async {
    if (!isPaired || _isSyncingCloud) return 0;
    _isSyncingCloud = true;

    try {
      final cloudState = await AutoSyncService.pullFromCloud(
        pairingPassword: _pairingPassword,
      );
      if (cloudState == null) return 0;

      int newlyImported = 0;
      bool localChanged = false;

      // If a Clear-All command was triggered more recently than our last applied clear-all, wipe local expenses
      if (cloudState.lastClearAllEpochMs != null &&
          cloudState.lastClearAllEpochMs! > _lastAppliedClearAllEpochMs) {
        _lastAppliedClearAllEpochMs = cloudState.lastClearAllEpochMs!;
        if (_allExpenses.isNotEmpty) {
          await _dbHelper.deleteAllExpenses();
          localChanged = true;
        }
      }

      // Apply any cloud deletions locally
      for (final delId in cloudState.deletedIds) {
        _deletedIds.add(delId);
        if (await _dbHelper.expenseExists(delId)) {
          await _dbHelper.deleteExpense(delId);
          localChanged = true;
        }
      }

      // Import any cloud expenses that we don't have locally yet
      final List<Expense> newlyImportedExpenses = [];
      for (final remoteExpense in cloudState.expenses) {
        if (_deletedIds.contains(remoteExpense.id)) continue;
        final exists = await _dbHelper.expenseExists(remoteExpense.id);
        if (!exists) {
          await _dbHelper.insertExpense(remoteExpense);
          newlyImported++;
          newlyImportedExpenses.add(remoteExpense);
          localChanged = true;
        }
      }

      if (newlyImportedExpenses.isNotEmpty) {
        final String title;
        final String body;
        if (newlyImportedExpenses.length == 1) {
          final e = newlyImportedExpenses.first;
          final catLabel = e.effectiveBillType != null
              ? '${e.category} (${e.effectiveBillType})'
              : e.category;
          title =
              '💸 ${e.spenderName} added ${AppFormatters.formatShekel(e.amount)}';
          body = '$catLabel → ${e.reason} • ${e.creditCardUsed}';
        } else {
          title = '💸 ${newlyImportedExpenses.length} New Expenses Synced';
          body = newlyImportedExpenses
              .take(3)
              .map(
                (e) =>
                    '${e.spenderName}: ${AppFormatters.formatShekel(e.amount)} (${e.effectiveBillType != null ? '${e.category} - ${e.effectiveBillType}' : e.category} → ${e.reason})',
              )
              .join(', ');
        }
        _pendingNotificationBanner = '$title — $body';
        unawaited(
          RasbFileService.showExpenseNotification(title: title, body: body),
        );
      }

      if (localChanged) {
        _allExpenses = await _dbHelper.getAllExpenses();
        notifyListeners();
      }

      // Check if we have local expenses that aren't in the cloud yet; if so, push only the missing ones
      final remoteIds = cloudState.expenses.map((e) => e.id).toSet();
      final unpushedExpenses = _allExpenses
          .where((local) => !remoteIds.contains(local.id))
          .toList();
      final unpushedDeletions = _deletedIds.difference(cloudState.deletedIds);

      if (unpushedExpenses.isNotEmpty || unpushedDeletions.isNotEmpty) {
        await AutoSyncService.pushExpenses(
          pairingPassword: _pairingPassword,
          expenses: unpushedExpenses,
          deletedIds: unpushedDeletions,
        );
      }

      return newlyImported;
    } finally {
      _isSyncingCloud = false;
    }
  }

  /// Adds a new expense to local storage and automatically pushes to the encrypted cloud sync channel.
  Future<bool> addExpense(Expense expense) async {
    final inserted = await _dbHelper.insertExpense(expense);
    if (inserted) {
      _allExpenses = await _dbHelper.getAllExpenses();
      notifyListeners();
      unawaited(
        AutoSyncService.pushExpenses(
          pairingPassword: _pairingPassword,
          expenses: [expense],
          deletedIds: const {},
        ),
      );
    }
    return inserted;
  }

  /// Deletes an expense by ID locally and broadcasts the deletion to the encrypted cloud sync channel.
  Future<void> deleteExpense(String id) async {
    _deletedIds.add(id);
    await _dbHelper.deleteExpense(id);
    _allExpenses = await _dbHelper.getAllExpenses();
    notifyListeners();
    unawaited(
      AutoSyncService.pushExpenses(
        pairingPassword: _pairingPassword,
        expenses: const [],
        deletedIds: {id},
      ),
    );
  }

  /// Wipes all expenses on this device AND broadcasts an encrypted Clear-All event so the paired phone wipes them too.
  Future<void> clearAllExpensesFromBothSides() async {
    final idsToWipe = _allExpenses.map((e) => e.id).toSet();
    _deletedIds.addAll(idsToWipe);
    await _dbHelper.deleteAllExpenses();
    _allExpenses = [];
    notifyListeners();

    final epochMs = await AutoSyncService.pushClearAll(
      pairingPassword: _pairingPassword,
      currentIdsToWipe: _deletedIds,
    );
    _lastAppliedClearAllEpochMs = epochMs;
  }

  /// Imports one or multiple expenses from a JSON / .rasb / ?sync= string (checking for existing IDs).
  Future<SyncResult> importFromJsonString(String rawJson) async {
    final parsedExpenses = Expense.parseFlexibleJson(rawJson);
    int importedCount = 0;
    int duplicateCount = 0;
    final List<Expense> newlyImported = [];

    for (final expense in parsedExpenses) {
      final exists = await _dbHelper.expenseExists(expense.id);
      if (exists) {
        duplicateCount++;
      } else {
        await _dbHelper.insertExpense(expense);
        importedCount++;
        newlyImported.add(expense);
      }
    }

    if (importedCount > 0) {
      _allExpenses = await _dbHelper.getAllExpenses();
      notifyListeners();
      unawaited(
        AutoSyncService.pushExpenses(
          pairingPassword: _pairingPassword,
          expenses: newlyImported,
          deletedIds: const {},
        ),
      );
    }

    return SyncResult(
      importedCount: importedCount,
      duplicateCount: duplicateCount,
      importedExpenses: newlyImported,
    );
  }

  /// Exports a list of expenses as a compact JSON array string for bulk syncing.
  String exportExpensesToJson(List<Expense> expenses) {
    return json.encode(expenses.map((e) => e.toMap()).toList());
  }

  /// Active 10th-to-9th billing cycle (e.g., 10.11 - 9.12).
  BillingCycle get currentCycle => BillingCycle.fromDate(now);

  /// Returns expenses belonging to a given 10th-to-9th [cycle].
  List<Expense> expensesForCycle(BillingCycle cycle) {
    return _allExpenses.where((e) => cycle.contains(e.timestamp)).toList();
  }

  /// Returns current billing cycle's expenses (10th to 9th).
  List<Expense> get currentCycleExpenses => expensesForCycle(currentCycle);

  /// Returns expenses for a given [category]. If [cycle] is provided, filters to that cycle;
  /// otherwise returns all-time expenses for that category.
  List<Expense> expensesForCategory(String category, {BillingCycle? cycle}) {
    final normalized = Expense.normalizeCategory(category).toLowerCase();
    return _allExpenses.where((e) {
      if (e.category.toLowerCase() != normalized) return false;
      if (cycle != null && !cycle.contains(e.timestamp)) return false;
      return true;
    }).toList();
  }

  /// Category total spending in a specific [cycle] (or all time if [cycle] is null).
  double categoryTotal(String category, {BillingCycle? cycle}) {
    return expensesForCategory(category, cycle: cycle)
        .fold(0.0, (sum, item) => sum + item.amount);
  }

  /// Category total spending in the current 10th-to-9th cycle.
  double categoryTotalForCurrentCycle(String category) =>
      categoryTotal(category, cycle: currentCycle);

  /// Number of expenses in [category] during the current 10th-to-9th cycle.
  int categoryCountForCurrentCycle(String category) =>
      expensesForCategory(category, cycle: currentCycle).length;

  /// Returns expenses for a given person in a specific billing [cycle].
  List<Expense> expensesForPersonInCycle(
    String spenderName,
    BillingCycle cycle,
  ) {
    return _allExpenses
        .where(
          (e) =>
              e.spenderName.toLowerCase() == spenderName.toLowerCase() &&
              cycle.contains(e.timestamp),
        )
        .toList();
  }

  /// Total spending in a specific billing [cycle].
  double totalForCycle(BillingCycle cycle) {
    return expensesForCycle(cycle)
        .fold(0.0, (sum, item) => sum + item.amount);
  }

  /// Person's total spending in a specific billing [cycle].
  double personTotalForCycle(String spenderName, BillingCycle cycle) {
    return expensesForPersonInCycle(spenderName, cycle)
        .fold(0.0, (sum, item) => sum + item.amount);
  }

  /// Returns expenses paid using [cardName]. If [cycle] is provided, filters to that cycle;
  /// otherwise returns all-time expenses on that card.
  List<Expense> expensesForCard(String cardName, {BillingCycle? cycle}) {
    final normalized = cardName.trim().toLowerCase();
    return _allExpenses.where((e) {
      if (e.creditCardUsed.trim().toLowerCase() != normalized) return false;
      if (cycle != null && !cycle.contains(e.timestamp)) return false;
      return true;
    }).toList();
  }

  /// Card total in a specific [cycle] (or all time if [cycle] is null).
  double cardTotal(String cardName, {BillingCycle? cycle}) {
    return expensesForCard(cardName, cycle: cycle)
        .fold(0.0, (sum, item) => sum + item.amount);
  }

  /// Card total in a specific billing [cycle].
  double cardTotalForCycle(String cardName, BillingCycle cycle) {
    return cardTotal(cardName, cycle: cycle);
  }

  double get currentCycleTotal => totalForCycle(currentCycle);

  double get royCurrentCycleTotal =>
      personTotalForCycle(Expense.spenderRoy, currentCycle);

  double get shanyCurrentCycleTotal =>
      personTotalForCycle(Expense.spenderShany, currentCycle);

  double get royCardCurrentCycleTotal =>
      cardTotalForCycle(Expense.cardRoy, currentCycle);

  double get shanyCardCurrentCycleTotal =>
      cardTotalForCycle(Expense.cardShany, currentCycle);

  /// Generates a chronological list (newest first) of all 10th-to-9th billing cycles
  /// that have expenses, always including the current active billing cycle.
  List<CycleSummary> get allCycleSummaries {
    final Map<BillingCycle, List<Expense>> grouped = {};
    final activeCycle = currentCycle;
    grouped[activeCycle] = [];

    for (final expense in _allExpenses) {
      final cycle = BillingCycle.fromDate(expense.timestamp);
      grouped.putIfAbsent(cycle, () => []).add(expense);
    }

    final List<CycleSummary> summaries = grouped.entries.map((entry) {
      final cycle = entry.key;
      final items = entry.value;

      double total = 0;
      double roy = 0;
      double shany = 0;
      final Map<String, double> catTotals = {
        for (final cat in Expense.categories) cat: 0.0,
      };

      for (final e in items) {
        total += e.amount;
        if (e.spenderName.toLowerCase() == Expense.spenderRoy.toLowerCase()) {
          roy += e.amount;
        } else if (e.spenderName.toLowerCase() ==
            Expense.spenderShany.toLowerCase()) {
          shany += e.amount;
        }
        final cat = Expense.normalizeCategory(e.category);
        catTotals[cat] = (catTotals[cat] ?? 0.0) + e.amount;
      }

      return CycleSummary(
        cycle: cycle,
        totalAmount: total,
        royTotal: roy,
        shanyTotal: shany,
        categoryTotals: catTotals,
        transactionCount: items.length,
      );
    }).toList();

    summaries.sort((a, b) => b.cycle.compareTo(a.cycle));

    return summaries;
  }
}
