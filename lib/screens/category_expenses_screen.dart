import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/billing_cycle.dart';
import '../models/expense.dart';
import '../providers/expense_provider.dart';
import '../services/rasb_file_service.dart';
import '../utils/category_style.dart';
import '../utils/formatters.dart';
import '../widgets/expense_tile.dart';
import '../widgets/mark_bill_paid_sheet.dart';
import 'add_expense_screen.dart';

class CategoryExpensesScreen extends StatefulWidget {
  final String category;
  final BillingCycle cycle;

  const CategoryExpensesScreen({
    super.key,
    required this.category,
    required this.cycle,
  });

  @override
  State<CategoryExpensesScreen> createState() => _CategoryExpensesScreenState();
}

class _CategoryExpensesScreenState extends State<CategoryExpensesScreen> {
  bool _showAllTime = false;
  String? _billTypeFilter; // null = All, 'One time', or 'Recurring'

  @override
  Widget build(BuildContext context) {
    final catMeta = CategoryStyle.of(widget.category);
    final isBillsCategory = catMeta.name == Expense.categoryBills;

    return Consumer<ExpenseProvider>(
      builder: (context, provider, _) {
        final activeCycle = _showAllTime ? null : widget.cycle;
        final allCategoryExpenses = provider.expensesForCategory(
          catMeta.name,
          cycle: activeCycle,
        );
        final recurringTotal = allCategoryExpenses
            .where((e) => e.isRecurringBill)
            .fold(0.0, (sum, e) => sum + e.amount);
        final oneTimeTotal = allCategoryExpenses
            .where((e) => !e.isRecurringBill)
            .fold(0.0, (sum, e) => sum + e.amount);

        final expenses = isBillsCategory && _billTypeFilter != null
            ? allCategoryExpenses
                .where((e) => e.effectiveBillType == _billTypeFilter)
                .toList()
            : allCategoryExpenses;
        final total = expenses.fold(0.0, (sum, e) => sum + e.amount);
        final allCategoryTotal =
            allCategoryExpenses.fold(0.0, (sum, e) => sum + e.amount);
        final catBudget =
            provider.budgetConfig.budgetForCategory(catMeta.name);
        final showCategoryBudget = !_showAllTime && catBudget > 0;
        final upcomingBills = isBillsCategory && !_showAllTime
            ? provider.upcomingRecurringBillsForCycle(widget.cycle)
            : const [];
        final royCardTotal = expenses
            .where(
              (e) =>
                  e.creditCardUsed.toLowerCase() ==
                  Expense.cardRoy.toLowerCase(),
            )
            .fold(0.0, (sum, e) => sum + e.amount);
        final shanyCardTotal = expenses
            .where(
              (e) =>
                  e.creditCardUsed.toLowerCase() ==
                  Expense.cardShany.toLowerCase(),
            )
            .fold(0.0, (sum, e) => sum + e.amount);

        final scopeLabel = _showAllTime ? 'All Time' : widget.cycle.shortLabel;

        return Scaffold(
          appBar: AppBar(
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(catMeta.icon, color: catMeta.color, size: 22),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '${catMeta.name} • $scopeLabel',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            actions: [
              if (expenses.isNotEmpty)
                IconButton(
                  tooltip: 'Share ${catMeta.name} expenses as .rasb',
                  icon: const Icon(Icons.ios_share),
                  onPressed: () async {
                    await RasbFileService.shareMultipleExpenses(
                      expenses,
                      label: '${catMeta.name}_$scopeLabel',
                    );
                  },
                ),
            ],
          ),
          body: Column(
            children: [
              // Scope toggle: Current 10th-9th Cycle vs All Time
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<bool>(
                    segments: [
                      ButtonSegment<bool>(
                        value: false,
                        label: Text(widget.cycle.shortLabel),
                        icon: const Icon(Icons.date_range, size: 18),
                      ),
                      const ButtonSegment<bool>(
                        value: true,
                        label: Text('All Time'),
                        icon: Icon(Icons.all_inclusive, size: 18),
                      ),
                    ],
                    selected: {_showAllTime},
                    onSelectionChanged: (selection) {
                      setState(() {
                        _showAllTime = selection.first;
                      });
                    },
                  ),
                ),
              ),

              // Category Summary Hero Card
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      catMeta.color,
                      catMeta.color.withValues(alpha: 0.82),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: catMeta.color.withValues(alpha: 0.22),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${catMeta.name} Total ($scopeLabel)',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${expenses.length} item${expenses.length == 1 ? '' : 's'}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      AppFormatters.formatShekel(total),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (showCategoryBudget) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Budget: ${AppFormatters.formatShekel(catBudget, compactIfWhole: true)}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            allCategoryTotal <= catBudget
                                ? '${AppFormatters.formatShekel(catBudget - allCategoryTotal, compactIfWhole: true)} left'
                                : '+${AppFormatters.formatShekel(allCategoryTotal - catBudget, compactIfWhole: true)} over',
                            style: TextStyle(
                              color: allCategoryTotal <= catBudget
                                  ? Colors.white
                                  : const Color(0xFFFEE2E2),
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: LinearProgressIndicator(
                          value: (allCategoryTotal / catBudget).clamp(0.0, 1.0),
                          minHeight: 7,
                          backgroundColor: Colors.white.withValues(alpha: 0.24),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            allCategoryTotal > catBudget
                                ? const Color(0xFFFCA5A5)
                                : Colors.white,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _CategoryCardPill(
                            label: Expense.cardRoy,
                            amount: royCardTotal,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _CategoryCardPill(
                            label: Expense.cardShany,
                            amount: shanyCardTotal,
                          ),
                        ),
                      ],
                    ),
                    if (isBillsCategory) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _CategoryCardPill(
                              label: Expense.billTypeOneTime,
                              amount: oneTimeTotal,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _CategoryCardPill(
                              label: Expense.billTypeRecurring,
                              amount: recurringTotal,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              if (isBillsCategory)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: _billTypeFilter == null,
                        onSelected: (_) =>
                            setState(() => _billTypeFilter = null),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text(Expense.billTypeOneTime),
                        selected: _billTypeFilter == Expense.billTypeOneTime,
                        onSelected: (_) => setState(
                          () => _billTypeFilter = Expense.billTypeOneTime,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text(Expense.billTypeRecurring),
                        selected: _billTypeFilter == Expense.billTypeRecurring,
                        onSelected: (_) => setState(
                          () => _billTypeFilter = Expense.billTypeRecurring,
                        ),
                      ),
                    ],
                  ),
                ),

              if (upcomingBills.isNotEmpty)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF4F46E5).withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFF4F46E5).withValues(alpha: 0.22),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Upcoming Recurring (${upcomingBills.length})',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF4F46E5),
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...upcomingBills.map(
                        (bill) => Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${bill.reason} • ~${AppFormatters.formatShekel(bill.estimatedAmount, compactIfWhole: true)}',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              FilledButton.tonal(
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                ),
                                onPressed: () =>
                                    MarkBillPaidSheet.show(context, bill),
                                child: const Text(
                                  'Mark Paid',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 4,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${catMeta.name} Expenses (${expenses.length})',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: expenses.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                catMeta.icon,
                                size: 48,
                                color: catMeta.color.withValues(alpha: 0.35),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'No ${catMeta.name} expenses in $scopeLabel yet.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 92, top: 4),
                        itemCount: expenses.length,
                        itemBuilder: (context, index) {
                          return ExpenseTile(
                            expense: expenses[index],
                            showCategoryBadge: false,
                          );
                        },
                      ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: catMeta.color,
            foregroundColor: Colors.white,
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AddExpenseScreen(
                    initialCategory: catMeta.name,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.add),
            label: Text(
              'Add to ${catMeta.name}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        );
      },
    );
  }
}

class _CategoryCardPill extends StatelessWidget {
  final String label;
  final double amount;

  const _CategoryCardPill({
    required this.label,
    required this.amount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            AppFormatters.formatShekel(amount),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}
