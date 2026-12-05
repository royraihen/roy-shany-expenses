import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/billing_cycle.dart';
import '../models/budget_config.dart';
import '../models/expense.dart';
import '../providers/expense_provider.dart';
import '../services/rasb_file_service.dart';
import '../utils/category_style.dart';
import '../utils/formatters.dart';
import '../widgets/expense_tile.dart';
import '../widgets/mark_bill_paid_sheet.dart';
import '../widgets/pairing_dialog.dart';
import 'add_expense_screen.dart';
import 'budget_setup_screen.dart';
import 'card_expenses_screen.dart';
import 'category_expenses_screen.dart';
import 'history_screen.dart';
import 'person_expenses_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _promptedPairing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      RasbFileService.initialize(onRasbOpened: _handleIncomingRasbFile);
    });
  }

  Future<void> _handleIncomingRasbFile(RasbPayload payload) async {
    if (!mounted) return;
    final provider = context.read<ExpenseProvider>();

    try {
      final result = await provider.importFromJsonString(payload.content);
      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (ctx) {
          final hasNew = result.importedCount > 0;
          return AlertDialog(
            title: Row(
              children: [
                Icon(
                  hasNew ? Icons.check_circle : Icons.info_outline,
                  color: hasNew ? Colors.green.shade700 : Colors.blueGrey,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    hasNew
                        ? 'Synced .rasb File!'
                        : 'Already Synced (.rasb)',
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'File: ${payload.fileName}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Colors.grey.shade600,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 10),
                if (hasNew) ...[
                  Text(
                    'Imported ${result.importedCount} new expense${result.importedCount == 1 ? '' : 's'}:',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  ...result.importedExpenses.take(5).map(
                        (e) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '• [${e.category}] ${e.reason}: ${AppFormatters.formatShekel(e.amount)} (${e.spenderName}, ${e.creditCardUsed})',
                            style: const TextStyle(fontSize: 13.5),
                          ),
                        ),
                      ),
                  if (result.importedExpenses.length > 5)
                    Text(
                      '...and ${result.importedExpenses.length - 5} more.',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                ] else
                  Text(
                    'All ${result.duplicateCount} expense${result.duplicateCount == 1 ? '' : 's'} in this .rasb file already exist in your local database.',
                  ),
              ],
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Great'),
              ),
            ],
          );
        },
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not parse .rasb file (${payload.fileName}): $e'),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _triggerOneTapSync(BuildContext context) async {
    final provider = context.read<ExpenseProvider>();
    if (!provider.isPaired) {
      await PairingDialog.show(context);
      return;
    }
    final added = await provider.syncWithCloudSilently();
    if (!context.mounted) return;

    final msg = added > 0
        ? 'Synced $added new expense${added == 1 ? '' : 's'}!'
        : 'Everything is synced and up to date!';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.green.shade700,
      ),
    );
  }

  Future<void> _confirmAndClearAllBothSides(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.delete_forever, color: Colors.red),
            SizedBox(width: 8),
            Expanded(child: Text('Clear All (Both Phones)?')),
          ],
        ),
        content: const Text(
          'This will permanently remove ALL expenses from both your Android phone and Shany\'s iPhone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete All on Both'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await context.read<ExpenseProvider>().clearAllExpensesFromBothSides();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Cleared all expenses from both phones!',
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  void _openPersonDetails(
    BuildContext context,
    String spenderName,
    BillingCycle cycle,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PersonExpensesScreen(
          spenderName: spenderName,
          cycle: cycle,
        ),
      ),
    );
  }

  void _openCategoryDetails(
    BuildContext context,
    String category,
    BillingCycle cycle,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CategoryExpensesScreen(
          category: category,
          cycle: cycle,
        ),
      ),
    );
  }

  void _openCardDetails(
    BuildContext context,
    String cardName,
    BillingCycle cycle,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CardExpensesScreen(
          cardName: cardName,
          cycle: cycle,
        ),
      ),
    );
  }

  void _openBudgetSetup(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const BudgetSetupScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ExpenseProvider>(
      builder: (context, provider, _) {
        if (!provider.isLoading && !provider.isPaired && !_promptedPairing) {
          _promptedPairing = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              PairingDialog.show(context, barrierDismissible: false);
            }
          });
        }

        final bannerMsg = provider.consumeNotificationBanner();
        if (bannerMsg != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Row(
                    children: [
                      const Icon(
                        Icons.notifications_active,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(bannerMsg)),
                    ],
                  ),
                  behavior: SnackBarBehavior.floating,
                  duration: const Duration(seconds: 5),
                  backgroundColor: const Color(0xFF0F766E),
                ),
              );
            }
          });
        }

        final currentCycle = provider.currentCycle;
        final cycleTitle = currentCycle.shortLabel;
        final budgetConfig = provider.budgetConfig;
        final hasBudget = budgetConfig.hasBudget;
        final totalBudget = provider.currentCycleBudget;
        final totalSpend = provider.currentCycleTotal;
        final remainingBudget = provider.currentCycleRemainingBudget;
        final upcomingBills = provider.upcomingRecurringBillsForCurrentCycle;
        final reservedRecurring = provider.reservedRecurringBillsTotal;
        final safeToSpend = provider.safeToSpendRemaining;
        final dailySafe = provider.dailySafeToSpend;
        final dayNum = currentCycle.dayNumberFor(provider.now);
        final totalDays = currentCycle.totalDays;
        final paceRatio = currentCycle.progressRatioFor(provider.now);
        final roySpend = provider.royCurrentCycleTotal;
        final shanySpend = provider.shanyCurrentCycleTotal;
        final royCardSpend = provider.royCardCurrentCycleTotal;
        final shanyCardSpend = provider.shanyCardCurrentCycleTotal;
        final currentExpenses = provider.currentCycleExpenses;

        final maxPersonSpend = math.max(roySpend, shanySpend);
        final royRatio = maxPersonSpend > 0 ? (roySpend / maxPersonSpend) : 0.0;
        final shanyRatio =
            maxPersonSpend > 0 ? (shanySpend / maxPersonSpend) : 0.0;

        final roySharePct =
            totalSpend > 0 ? ((roySpend / totalSpend) * 100).round() : 0;
        final shanySharePct =
            totalSpend > 0 ? ((shanySpend / totalSpend) * 100).round() : 0;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Roy & Shany Budget'),
            actions: [
              IconButton(
                tooltip: 'Sync Now',
                icon: const Icon(Icons.cloud_sync_outlined),
                onPressed: () => _triggerOneTapSync(context),
              ),
              IconButton(
                tooltip: 'Cycle Budget Setup',
                icon: Icon(
                  Icons.tune_rounded,
                  color: hasBudget ? const Color(0xFF0F766E) : null,
                ),
                onPressed: () => _openBudgetSetup(context),
              ),
              IconButton(
                tooltip: 'Pairing Password (P2P Encryption)',
                icon: Icon(
                  provider.isPaired ? Icons.vpn_key : Icons.vpn_key_off_outlined,
                  color: provider.isPaired
                      ? const Color(0xFF0F766E)
                      : Colors.orange.shade700,
                ),
                onPressed: () => PairingDialog.show(context),
              ),
              IconButton(
                tooltip: 'All-Time History',
                icon: const Icon(Icons.history),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const HistoryScreen()),
                  );
                },
              ),
              if (!kIsWeb)
                IconButton(
                  tooltip: 'Clear All Expenses (Both Phones)',
                  icon: const Icon(
                    Icons.delete_forever_outlined,
                    color: Colors.redAccent,
                  ),
                  onPressed: () => _confirmAndClearAllBothSides(context),
                ),
            ],
          ),
          body: provider.isLoading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: provider.loadExpenses,
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 96),
                    children: [
                      // Total Current Billing Cycle (10th to 9th) Budget & Pace Hero Card
                      _BudgetHeroCard(
                        cycleTitle: cycleTitle,
                        fullCycleLabel: currentCycle.fullLabel,
                        dayNumber: dayNum,
                        totalDays: totalDays,
                        paceRatio: paceRatio,
                        itemCount: currentExpenses.length,
                        hasBudget: hasBudget,
                        totalBudget: totalBudget,
                        totalSpend: totalSpend,
                        remainingBudget: remainingBudget,
                        reservedRecurring: reservedRecurring,
                        safeToSpend: safeToSpend,
                        dailySafe: dailySafe,
                        monthlyIncome: budgetConfig.monthlyIncome,
                        onSync: () => _triggerOneTapSync(context),
                        onSetupBudget: () => _openBudgetSetup(context),
                        onOpenHistory: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const HistoryScreen(),
                            ),
                          );
                        },
                      ),

                      // Interactive 5 Main Categories Grid (Shany, Roy, Adam, Home + full-width Bills)
                      Container(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  hasBudget ? 'Category Budgets' : 'Categories',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                  ),
                                  onPressed: () => _openBudgetSetup(context),
                                  icon: const Icon(Icons.tune_rounded, size: 16),
                                  label: Text(
                                    hasBudget ? 'Edit Limits' : 'Set Budgets',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            GridView.count(
                              crossAxisCount: 2,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                              childAspectRatio: 1.38,
                              children: Expense.categories
                                  .where((cat) => cat != Expense.categoryBills)
                                  .map((cat) {
                                final meta = CategoryStyle.of(cat);
                                final catTotal =
                                    provider.categoryTotalForCurrentCycle(cat);
                                final catCount =
                                    provider.categoryCountForCurrentCycle(cat);
                                final catBudget =
                                    budgetConfig.budgetForCategory(cat);
                                final hasCatBudget = catBudget > 0;
                                final progressRatio = hasCatBudget
                                    ? (catTotal / catBudget).clamp(0.0, 1.0)
                                    : (totalSpend > 0
                                        ? (catTotal / totalSpend)
                                            .clamp(0.0, 1.0)
                                        : 0.0);
                                final displayPct = hasCatBudget
                                    ? ((catTotal / catBudget) * 100).round()
                                    : (totalSpend > 0
                                        ? ((catTotal / totalSpend) * 100)
                                            .round()
                                        : 0);

                                return _CategoryDashboardCard(
                                  meta: meta,
                                  amount: catTotal,
                                  budgetLimit: hasCatBudget ? catBudget : null,
                                  itemCount: catCount,
                                  shareRatio: progressRatio,
                                  sharePercentage: displayPct,
                                  onTap: () => _openCategoryDetails(
                                    context,
                                    cat,
                                    currentCycle,
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 10),
                            Builder(
                              builder: (context) {
                                final billsMeta =
                                    CategoryStyle.of(Expense.categoryBills);
                                final billsList = provider.expensesForCategory(
                                  Expense.categoryBills,
                                  cycle: currentCycle,
                                );
                                final billsTotal =
                                    provider.categoryTotalForCurrentCycle(
                                  Expense.categoryBills,
                                );
                                final billsBudget = budgetConfig
                                    .budgetForCategory(Expense.categoryBills);
                                final hasBillsBudget = billsBudget > 0;
                                final recurringCount = billsList
                                    .where((e) => e.isRecurringBill)
                                    .length;
                                final oneTimeCount =
                                    billsList.length - recurringCount;
                                final billsRatio = hasBillsBudget
                                    ? (billsTotal / billsBudget).clamp(0.0, 1.0)
                                    : (totalSpend > 0
                                        ? (billsTotal / totalSpend)
                                            .clamp(0.0, 1.0)
                                        : 0.0);
                                final billsPct = hasBillsBudget
                                    ? ((billsTotal / billsBudget) * 100).round()
                                    : (totalSpend > 0
                                        ? ((billsTotal / totalSpend) * 100)
                                            .round()
                                        : 0);
                                final billsDetail = billsList.isEmpty
                                    ? '0 paid this cycle'
                                    : '${billsList.length} paid ($recurringCount recurring • $oneTimeCount one time)';

                                return _CategoryDashboardCard(
                                  meta: billsMeta,
                                  amount: billsTotal,
                                  budgetLimit:
                                      hasBillsBudget ? billsBudget : null,
                                  itemCount: billsList.length,
                                  subtitleOverride: billsDetail,
                                  upcomingCount: upcomingBills.length,
                                  upcomingAmount: reservedRecurring,
                                  shareRatio: billsRatio,
                                  sharePercentage: billsPct,
                                  compactHorizontal: true,
                                  onTap: () => _openCategoryDetails(
                                    context,
                                    Expense.categoryBills,
                                    currentCycle,
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),

                      // Upcoming Recurring Bills Autopilot Strip
                      if (upcomingBills.isNotEmpty)
                        _UpcomingRecurringBillsCard(
                          bills: upcomingBills,
                          cycle: currentCycle,
                          onMarkPaid: (bill) =>
                              MarkBillPaidSheet.show(context, bill),
                          onDismiss: (bill) => provider
                              .dismissUpcomingRecurringBill(
                                currentCycle,
                                bill.reason,
                              ),
                        ),

                      // Interactive Visual Bars Section (Paid By: Roy vs Shany)
                      Container(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Paid By ($cycleTitle)',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  'Tap a bar for details',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Roy's Interactive Bar
                            _InteractiveSpenderBar(
                              name: Expense.spenderRoy,
                              amount: roySpend,
                              fillRatio: royRatio,
                              sharePercentage: roySharePct,
                              color: const Color(0xFF2563EB),
                              onTap: () => _openPersonDetails(
                                context,
                                Expense.spenderRoy,
                                currentCycle,
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Shany's Interactive Bar
                            _InteractiveSpenderBar(
                              name: Expense.spenderShany,
                              amount: shanySpend,
                              fillRatio: shanyRatio,
                              sharePercentage: shanySharePct,
                              color: const Color(0xFFDB2777),
                              onTap: () => _openPersonDetails(
                                context,
                                Expense.spenderShany,
                                currentCycle,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Credit Card Breakdown & Smart Split Summary
                      Container(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Credit Cards & Balance Summary',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                                Text(
                                  'Tap a card',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: _CardTotalChip(
                                    cardName: Expense.cardRoy,
                                    amount: royCardSpend,
                                    color: Colors.blueGrey.shade700,
                                    onTap: () => _openCardDetails(
                                      context,
                                      Expense.cardRoy,
                                      currentCycle,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _CardTotalChip(
                                    cardName: Expense.cardShany,
                                    amount: shanyCardSpend,
                                    color: Colors.purple.shade700,
                                    onTap: () => _openCardDetails(
                                      context,
                                      Expense.cardShany,
                                      currentCycle,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (totalSpend > 0) ...[
                              const SizedBox(height: 10),
                              _BalanceInsightBanner(
                                roySpend: roySpend,
                                shanySpend: shanySpend,
                              ),
                            ],
                          ],
                        ),
                      ),

                      // Recent Current Billing Cycle Expenses Header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 12, 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '$cycleTitle Expenses',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (currentExpenses.isNotEmpty)
                              TextButton.icon(
                                onPressed: () async {
                                  await RasbFileService.shareMultipleExpenses(
                                    currentExpenses,
                                    label: currentCycle.fullLabel,
                                  );
                                },
                                icon: const Icon(Icons.ios_share, size: 16),
                                label: const Text('Share Cycle .rasb'),
                              ),
                          ],
                        ),
                      ),

                      if (currentExpenses.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 32,
                          ),
                          child: Column(
                            children: [
                              Icon(
                                Icons.receipt_long_outlined,
                                size: 48,
                                color: Colors.grey.shade400,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'No expenses recorded for $cycleTitle yet.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Tap "+ Add Expense" to select a category and record an expense.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.grey.shade500,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        ...currentExpenses.map(
                          (expense) => ExpenseTile(expense: expense),
                        ),
                    ],
                  ),
                ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AddExpenseScreen()),
              );
            },
            icon: const Icon(Icons.add),
            label: const Text(
              'Add Expense',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        );
      },
    );
  }
}

class _BudgetHeroCard extends StatelessWidget {
  final String cycleTitle;
  final String fullCycleLabel;
  final int dayNumber;
  final int totalDays;
  final double paceRatio;
  final int itemCount;
  final bool hasBudget;
  final double totalBudget;
  final double totalSpend;
  final double remainingBudget;
  final double reservedRecurring;
  final double safeToSpend;
  final double dailySafe;
  final double monthlyIncome;
  final VoidCallback onSync;
  final VoidCallback onSetupBudget;
  final VoidCallback onOpenHistory;

  const _BudgetHeroCard({
    required this.cycleTitle,
    required this.fullCycleLabel,
    required this.dayNumber,
    required this.totalDays,
    required this.paceRatio,
    required this.itemCount,
    required this.hasBudget,
    required this.totalBudget,
    required this.totalSpend,
    required this.remainingBudget,
    required this.reservedRecurring,
    required this.safeToSpend,
    required this.dailySafe,
    required this.monthlyIncome,
    required this.onSync,
    required this.onSetupBudget,
    required this.onOpenHistory,
  });

  @override
  Widget build(BuildContext context) {
    final isOverBudget = hasBudget && remainingBudget < 0;
    final spendRatio =
        hasBudget && totalBudget > 0 ? (totalSpend / totalBudget) : 0.0;
    final reservedRatio = hasBudget && totalBudget > 0
        ? ((totalSpend + reservedRecurring) / totalBudget)
        : 0.0;
    final isPacingFast = hasBudget &&
        !isOverBudget &&
        (safeToSpend < 0 || spendRatio > paceRatio + 0.08 || spendRatio >= 0.85);

    final Color pillBg;
    final Color pillFg;
    final String pillText;

    if (isOverBudget) {
      pillBg = const Color(0xFFFEE2E2);
      pillFg = const Color(0xFF991B1B);
      pillText =
          'Over Budget by ${AppFormatters.formatShekel(remainingBudget.abs(), compactIfWhole: true)}';
    } else if (safeToSpend < 0) {
      pillBg = const Color(0xFFFEF3C7);
      pillFg = const Color(0xFF92400E);
      pillText =
          'Upcoming bills exceed left by ${AppFormatters.formatShekel(safeToSpend.abs(), compactIfWhole: true)}';
    } else if (isPacingFast) {
      pillBg = const Color(0xFFFEF3C7);
      pillFg = const Color(0xFF92400E);
      pillText =
          'Spending Fast • ${AppFormatters.formatShekel(dailySafe, compactIfWhole: true)}/day safe';
    } else {
      pillBg = const Color(0xFFCCFBF1);
      pillFg = const Color(0xFF065F46);
      pillText =
          'On Track • ${AppFormatters.formatShekel(dailySafe, compactIfWhole: true)}/day safe to spend';
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isOverBudget
              ? const [Color(0xFF991B1B), Color(0xFF7F1D1D)]
              : const [Color(0xFF0F766E), Color(0xFF115E59)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: (isOverBudget
                    ? const Color(0xFF991B1B)
                    : const Color(0xFF0F766E))
                .withValues(alpha: 0.24),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Cycle $cycleTitle • Day $dayNumber of $totalDays',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$itemCount items',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (hasBudget) ...[
            Text(
              isOverBudget
                  ? '${AppFormatters.formatShekel(remainingBudget.abs(), compactIfWhole: true)} over'
                  : '${AppFormatters.formatShekel(remainingBudget, compactIfWhole: true)} left',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 34,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              reservedRecurring > 0
                  ? 'Spent ${AppFormatters.formatShekel(totalSpend, compactIfWhole: true)} of ${AppFormatters.formatShekel(totalBudget, compactIfWhole: true)} • Reserved ${AppFormatters.formatShekel(reservedRecurring, compactIfWhole: true)} recurring'
                  : 'Spent ${AppFormatters.formatShekel(totalSpend, compactIfWhole: true)} of ${AppFormatters.formatShekel(totalBudget, compactIfWhole: true)} budget',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 14),
            _BudgetPaceProgressBar(
              spendRatio: spendRatio.clamp(0.0, 1.0),
              reservedRatio: reservedRatio.clamp(0.0, 1.0),
              paceRatio: paceRatio,
            ),
            const SizedBox(height: 12),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: pillBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  pillText,
                  style: TextStyle(
                    color: pillFg,
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            if (monthlyIncome > 0) ...[
              const SizedBox(height: 8),
              Center(
                child: Text(
                  'Projected Savings: ${AppFormatters.formatShekel(monthlyIncome - totalSpend - reservedRecurring, compactIfWhole: true)} (Income ${AppFormatters.formatShekel(monthlyIncome, compactIfWhole: true)})',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ] else ...[
            Text(
              AppFormatters.formatShekel(totalSpend),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 36,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Billing period: $fullCycleLabel',
              style: const TextStyle(
                color: Colors.white60,
                fontSize: 12,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: onSetupBudget,
                  icon: const Icon(Icons.tune_rounded, size: 17),
                  label: Text(
                    hasBudget ? 'Budget' : 'Set Budget',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: onSync,
                  icon: const Icon(Icons.sync, size: 17),
                  label: const Text('Sync', overflow: TextOverflow.ellipsis),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: onOpenHistory,
                  icon: const Icon(Icons.calendar_month_outlined, size: 17),
                  label: const Text('History', overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BudgetPaceProgressBar extends StatelessWidget {
  final double spendRatio;
  final double reservedRatio;
  final double paceRatio;

  const _BudgetPaceProgressBar({
    required this.spendRatio,
    required this.reservedRatio,
    required this.paceRatio,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final clampedPace = paceRatio.clamp(0.02, 0.98);
        final tickLeft = (width * clampedPace) - 1.5;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 18,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(
                    height: 8,
                    width: width,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  if (reservedRatio > spendRatio)
                    Container(
                      height: 8,
                      width: width * reservedRatio,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.48),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  Container(
                    height: 8,
                    width: width * spendRatio,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  Positioned(
                    left: tickLeft.clamp(0.0, width - 3),
                    child: Container(
                      width: 3,
                      height: 18,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF08A),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: 14,
              child: Stack(
                children: [
                  Positioned(
                    left: (width * clampedPace - 18)
                        .clamp(0.0, math.max(0.0, width - 42)),
                    child: const Text(
                      'Today',
                      style: TextStyle(
                        color: Color(0xFFFEF08A),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _UpcomingRecurringBillsCard extends StatelessWidget {
  final List<UpcomingRecurringBill> bills;
  final BillingCycle cycle;
  final Future<bool?> Function(UpcomingRecurringBill bill) onMarkPaid;
  final void Function(UpcomingRecurringBill bill) onDismiss;

  const _UpcomingRecurringBillsCard({
    required this.bills,
    required this.cycle,
    required this.onMarkPaid,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final totalExpected =
        bills.fold(0.0, (sum, b) => sum + b.estimatedAmount);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFF4F46E5).withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.repeat_rounded,
                    size: 18,
                    color: Color(0xFF4F46E5),
                  ),
                  SizedBox(width: 6),
                  Text(
                    'Upcoming Recurring Bills',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF4F46E5).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '~${AppFormatters.formatShekel(totalExpected, compactIfWhole: true)}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF4F46E5),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...bills.map((bill) {
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF4F46E5).withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF4F46E5).withValues(alpha: 0.16),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          bill.reason,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '~${AppFormatters.formatShekel(bill.estimatedAmount, compactIfWhole: true)} • ${bill.defaultCreditCard}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          const Color(0xFF4F46E5).withValues(alpha: 0.14),
                      foregroundColor: const Color(0xFF4F46E5),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => onMarkPaid(bill),
                    child: const Text(
                      'Mark Paid',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Skip for ${cycle.shortLabel}',
                    icon: Icon(
                      Icons.close,
                      size: 18,
                      color: Colors.grey.shade500,
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onDismiss(bill),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _CategoryDashboardCard extends StatelessWidget {
  final CategoryMeta meta;
  final double amount;
  final double? budgetLimit;
  final int itemCount;
  final String? subtitleOverride;
  final int upcomingCount;
  final double upcomingAmount;
  final double shareRatio;
  final int sharePercentage;
  final bool compactHorizontal;
  final VoidCallback onTap;

  const _CategoryDashboardCard({
    required this.meta,
    required this.amount,
    this.budgetLimit,
    required this.itemCount,
    this.subtitleOverride,
    this.upcomingCount = 0,
    this.upcomingAmount = 0,
    required this.shareRatio,
    required this.sharePercentage,
    this.compactHorizontal = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasBudget = budgetLimit != null && budgetLimit! > 0;
    final isOver = hasBudget && amount > budgetLimit!;
    final isWarning = hasBudget && !isOver && sharePercentage >= 80;
    final barColor = isOver
        ? const Color(0xFFDC2626)
        : (isWarning ? const Color(0xFFD97706) : meta.color);

    final subtitleText =
        subtitleOverride ?? '$itemCount item${itemCount == 1 ? '' : 's'}';

    final amountText = hasBudget
        ? '${AppFormatters.formatShekel(amount, compactIfWhole: true)} / ${AppFormatters.formatShekel(budgetLimit!, compactIfWhole: true)}'
        : AppFormatters.formatShekel(amount, compactIfWhole: true);

    return Material(
      color: isOver
          ? const Color(0xFFFEF2F2)
          : meta.color.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isOver
                  ? const Color(0xFFDC2626).withValues(alpha: 0.45)
                  : (isWarning
                      ? const Color(0xFFD97706).withValues(alpha: 0.4)
                      : meta.color.withValues(alpha: 0.24)),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: meta.color,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      meta.icon,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      meta.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (compactHorizontal) ...[
                    Text(
                      amountText,
                      style: TextStyle(
                        fontSize: hasBudget ? 15 : 18,
                        fontWeight: FontWeight.bold,
                        color: barColor,
                      ),
                    ),
                    const SizedBox(width: 4),
                  ] else if (hasBudget && (isOver || isWarning)) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: barColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$sharePercentage%',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: barColor,
                        ),
                      ),
                    ),
                  ],
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: meta.color,
                  ),
                ],
              ),
              if (!compactHorizontal)
                Text(
                  amountText,
                  style: TextStyle(
                    fontSize: hasBudget ? 14.5 : 18,
                    fontWeight: FontWeight.bold,
                    color: barColor,
                  ),
                  overflow: TextOverflow.ellipsis,
                )
              else
                const SizedBox(height: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: shareRatio == 0 ? 0.0 : shareRatio,
                      minHeight: 5,
                      backgroundColor: barColor.withValues(alpha: 0.16),
                      valueColor: AlwaysStoppedAnimation<Color>(barColor),
                    ),
                  ),
                  const SizedBox(height: 5),
                  if (compactHorizontal && upcomingCount > 0)
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.teal.shade50,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '$itemCount Paid',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.teal.shade800,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: meta.color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '$upcomingCount Upcoming (~${AppFormatters.formatShekel(upcomingAmount, compactIfWhole: true)} recurring)',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: meta.color,
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            isOver
                                ? '+${AppFormatters.formatShekel(amount - budgetLimit!, compactIfWhole: true)} over'
                                : subtitleText,
                            style: TextStyle(
                              fontSize: 11,
                              color: isOver ? barColor : Colors.grey.shade700,
                              fontWeight:
                                  isOver ? FontWeight.w700 : FontWeight.w500,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$sharePercentage%',
                          style: TextStyle(
                            fontSize: 11,
                            color: barColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InteractiveSpenderBar extends StatelessWidget {
  final String name;
  final double amount;
  final double fillRatio;
  final int sharePercentage;
  final Color color;
  final VoidCallback onTap;

  const _InteractiveSpenderBar({
    required this.name,
    required this.amount,
    required this.fillRatio,
    required this.sharePercentage,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final clampedRatio = fillRatio.clamp(0.0, 1.0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: 0.2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: color,
                    child: Text(
                      name[0],
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "$name's Spending",
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    AppFormatters.formatShekel(amount),
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right, size: 20, color: color),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  height: 18,
                  width: double.infinity,
                  child: Stack(
                    children: [
                      Container(
                        color: color.withValues(alpha: 0.12),
                      ),
                      FractionallySizedBox(
                        widthFactor: clampedRatio == 0 ? 0.02 : clampedRatio,
                        child: Container(
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '$sharePercentage% of cycle total',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade700,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    "View $name's list",
                    style: TextStyle(
                      fontSize: 12,
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardTotalChip extends StatelessWidget {
  final String cardName;
  final double amount;
  final Color color;
  final VoidCallback onTap;

  const _CardTotalChip({
    required this.cardName,
    required this.amount,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              Icon(Icons.credit_card, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cardName,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                        fontWeight: FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      AppFormatters.formatShekel(amount),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: color.withValues(alpha: 0.75),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BalanceInsightBanner extends StatelessWidget {
  final double roySpend;
  final double shanySpend;

  const _BalanceInsightBanner({
    required this.roySpend,
    required this.shanySpend,
  });

  @override
  Widget build(BuildContext context) {
    final diff = (roySpend - shanySpend).abs();
    final halfDiff = diff / 2.0;

    String text;
    if (diff < 0.01) {
      text = 'Roy and Shany are completely even this cycle!';
    } else if (roySpend > shanySpend) {
      text =
          'Roy spent ${AppFormatters.formatShekel(diff)} more • 50/50 balance: ${AppFormatters.formatShekel(halfDiff)}';
    } else {
      text =
          'Shany spent ${AppFormatters.formatShekel(diff)} more • 50/50 balance: ${AppFormatters.formatShekel(halfDiff)}';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0F766E).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.balance,
            size: 16,
            color: Color(0xFF0F766E),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF0F766E),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
