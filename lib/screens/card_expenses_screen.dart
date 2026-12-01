import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/billing_cycle.dart';
import '../models/expense.dart';
import '../providers/expense_provider.dart';
import '../services/rasb_file_service.dart';
import '../utils/formatters.dart';
import '../widgets/expense_tile.dart';

class CardExpensesScreen extends StatefulWidget {
  final String cardName;
  final BillingCycle cycle;

  const CardExpensesScreen({
    super.key,
    required this.cardName,
    required this.cycle,
  });

  @override
  State<CardExpensesScreen> createState() => _CardExpensesScreenState();
}

class _CardExpensesScreenState extends State<CardExpensesScreen> {
  bool _showAllTime = false;

  bool get _isRoyCard =>
      widget.cardName.toLowerCase() == Expense.cardRoy.toLowerCase();

  Color get _themeColor =>
      _isRoyCard ? Colors.blueGrey.shade700 : Colors.purple.shade700;

  @override
  Widget build(BuildContext context) {
    return Consumer<ExpenseProvider>(
      builder: (context, provider, _) {
        final activeCycle = _showAllTime ? null : widget.cycle;
        final expenses = provider.expensesForCard(
          widget.cardName,
          cycle: activeCycle,
        );
        final total = provider.cardTotal(
          widget.cardName,
          cycle: activeCycle,
        );
        final roySpendOnCard = expenses
            .where(
              (e) =>
                  e.spenderName.toLowerCase() ==
                  Expense.spenderRoy.toLowerCase(),
            )
            .fold(0.0, (sum, e) => sum + e.amount);
        final shanySpendOnCard = expenses
            .where(
              (e) =>
                  e.spenderName.toLowerCase() ==
                  Expense.spenderShany.toLowerCase(),
            )
            .fold(0.0, (sum, e) => sum + e.amount);

        final scopeLabel = _showAllTime ? 'All Time' : widget.cycle.shortLabel;

        return Scaffold(
          appBar: AppBar(
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.credit_card, color: _themeColor, size: 22),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '${widget.cardName} • $scopeLabel',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            actions: [
              if (expenses.isNotEmpty)
                IconButton(
                  tooltip: 'Share ${widget.cardName} expenses as .rasb',
                  icon: const Icon(Icons.ios_share),
                  onPressed: () async {
                    await RasbFileService.shareMultipleExpenses(
                      expenses,
                      label: '${widget.cardName}_$scopeLabel',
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

              // Card Summary Hero Card
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      _themeColor,
                      _themeColor.withValues(alpha: 0.82),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: _themeColor.withValues(alpha: 0.22),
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
                          '${widget.cardName} Total ($scopeLabel)',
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
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _SpenderPill(
                            label: 'Paid by Roy',
                            amount: roySpendOnCard,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _SpenderPill(
                            label: 'Paid by Shany',
                            amount: shanySpendOnCard,
                          ),
                        ),
                      ],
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
                      'Transactions (${expenses.length})',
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
                                Icons.credit_card_off_outlined,
                                size: 48,
                                color: _themeColor.withValues(alpha: 0.35),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'No expenses on ${widget.cardName} in $scopeLabel yet.',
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
                        padding: const EdgeInsets.only(bottom: 24, top: 4),
                        itemCount: expenses.length,
                        itemBuilder: (context, index) {
                          return ExpenseTile(expense: expenses[index]);
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SpenderPill extends StatelessWidget {
  final String label;
  final double amount;

  const _SpenderPill({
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
