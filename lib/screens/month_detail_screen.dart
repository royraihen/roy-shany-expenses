import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/billing_cycle.dart';
import '../models/expense.dart';
import '../providers/expense_provider.dart';
import '../services/rasb_file_service.dart';
import '../utils/category_style.dart';
import '../utils/formatters.dart';
import '../widgets/expense_tile.dart';
import 'card_expenses_screen.dart';
import 'category_expenses_screen.dart';

class MonthDetailScreen extends StatelessWidget {
  final BillingCycle cycle;

  const MonthDetailScreen({
    super.key,
    required this.cycle,
  });

  @override
  Widget build(BuildContext context) {
    final cycleTitle = cycle.fullLabel;

    return Consumer<ExpenseProvider>(
      builder: (context, provider, _) {
        final allCycleExpenses = provider.expensesForCycle(cycle);
        final royExpenses = provider.expensesForPersonInCycle(
          Expense.spenderRoy,
          cycle,
        );
        final shanyExpenses = provider.expensesForPersonInCycle(
          Expense.spenderShany,
          cycle,
        );

        final total = provider.totalForCycle(cycle);
        final royTotal = provider.personTotalForCycle(
          Expense.spenderRoy,
          cycle,
        );
        final shanyTotal = provider.personTotalForCycle(
          Expense.spenderShany,
          cycle,
        );
        final royCardTotal = provider.cardTotalForCycle(
          Expense.cardRoy,
          cycle,
        );
        final shanyCardTotal = provider.cardTotalForCycle(
          Expense.cardShany,
          cycle,
        );

        return DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              title: Text(cycleTitle),
              actions: [
                if (allCycleExpenses.isNotEmpty)
                  IconButton(
                    tooltip: 'Share all $cycleTitle expenses as .rasb file',
                    icon: const Icon(Icons.ios_share),
                    onPressed: () async {
                      await RasbFileService.shareMultipleExpenses(
                        allCycleExpenses,
                        label: cycleTitle,
                      );
                    },
                  ),
              ],
              bottom: TabBar(
                tabs: [
                  Tab(
                    text:
                        "Roy (${royExpenses.length}) • ${AppFormatters.formatShekel(royTotal, compactIfWhole: true)}",
                  ),
                  Tab(
                    text:
                        "Shany (${shanyExpenses.length}) • ${AppFormatters.formatShekel(shanyTotal, compactIfWhole: true)}",
                  ),
                ],
              ),
            ),
            body: Column(
              children: [
                // Cycle Breakdown Summary Header
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 14, 16, 8),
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
                            'Total Cycle Spend',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.black54,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            AppFormatters.formatShekel(total),
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 18),
                      // Pressable Category Breakdown Chips for this Cycle
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: Expense.categories.map((cat) {
                          final meta = CategoryStyle.of(cat);
                          final catAmt =
                              provider.categoryTotal(cat, cycle: cycle);
                          return ActionChip(
                            avatar: Icon(
                              meta.icon,
                              size: 16,
                              color: meta.color,
                            ),
                            label: Text(
                              '${meta.name}: ${AppFormatters.formatShekel(catAmt, compactIfWhole: true)}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: meta.color,
                              ),
                            ),
                            backgroundColor: meta.color.withValues(alpha: 0.08),
                            side: BorderSide(
                              color: meta.color.withValues(alpha: 0.25),
                            ),
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => CategoryExpensesScreen(
                                    category: cat,
                                    cycle: cycle,
                                  ),
                                ),
                              );
                            },
                          );
                        }).toList(),
                      ),
                      const Divider(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: _MiniBreakdownStat(
                              label: Expense.cardRoy,
                              amount: royCardTotal,
                              color: Colors.blueGrey.shade700,
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => CardExpensesScreen(
                                      cardName: Expense.cardRoy,
                                      cycle: cycle,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          Expanded(
                            child: _MiniBreakdownStat(
                              label: Expense.cardShany,
                              amount: shanyCardTotal,
                              color: Colors.purple.shade700,
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => CardExpensesScreen(
                                      cardName: Expense.cardShany,
                                      cycle: cycle,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _PersonPurchaseList(
                        spenderName: Expense.spenderRoy,
                        expenses: royExpenses,
                        cycleTitle: cycleTitle,
                      ),
                      _PersonPurchaseList(
                        spenderName: Expense.spenderShany,
                        expenses: shanyExpenses,
                        cycleTitle: cycleTitle,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MiniBreakdownStat extends StatelessWidget {
  final String label;
  final double amount;
  final Color color;
  final VoidCallback? onTap;

  const _MiniBreakdownStat({
    required this.label,
    required this.amount,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 28,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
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
            if (onTap != null)
              Icon(
                Icons.chevron_right,
                size: 16,
                color: color.withValues(alpha: 0.7),
              ),
          ],
        ),
      ),
    );
  }
}

class _PersonPurchaseList extends StatelessWidget {
  final String spenderName;
  final List<Expense> expenses;
  final String cycleTitle;

  const _PersonPurchaseList({
    required this.spenderName,
    required this.expenses,
    required this.cycleTitle,
  });

  @override
  Widget build(BuildContext context) {
    if (expenses.isEmpty) {
      return Center(
        child: Text(
          "No purchases recorded for $spenderName in $cycleTitle.",
          style: TextStyle(color: Colors.grey.shade600),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(top: 6, bottom: 24),
      itemCount: expenses.length,
      itemBuilder: (context, index) {
        return ExpenseTile(
          expense: expenses[index],
          showSpenderBadge: false,
        );
      },
    );
  }
}
