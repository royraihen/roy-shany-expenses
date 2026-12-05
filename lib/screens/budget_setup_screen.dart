import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/budget_config.dart';
import '../models/expense.dart';
import '../providers/expense_provider.dart';
import '../utils/category_style.dart';
import '../utils/formatters.dart';

class BudgetSetupScreen extends StatefulWidget {
  const BudgetSetupScreen({super.key});

  @override
  State<BudgetSetupScreen> createState() => _BudgetSetupScreenState();
}

class _BudgetSetupScreenState extends State<BudgetSetupScreen> {
  late Map<String, double> _categoryBudgets;
  late Map<String, TextEditingController> _categoryControllers;
  late TextEditingController _incomeController;
  late double _monthlyIncome;
  late bool _alertAt80Percent;
  late bool _autoCarryRecurringBills;
  late bool _syncBudgetsToBothPhones;
  bool _isUsingSuggestedStarter = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final existing = context.read<ExpenseProvider>().budgetConfig;
    final initial = existing.hasBudget
        ? existing
        : BudgetConfig.suggestedStarter();
    _isUsingSuggestedStarter = !existing.hasBudget;

    _categoryBudgets = {
      for (final cat in Expense.categories)
        cat: initial.budgetForCategory(cat),
    };
    _categoryControllers = {
      for (final cat in Expense.categories)
        cat: TextEditingController(
          text: _formatInputValue(_categoryBudgets[cat] ?? 0),
        ),
    };
    _monthlyIncome = initial.monthlyIncome;
    _incomeController = TextEditingController(
      text: _monthlyIncome > 0 ? _formatInputValue(_monthlyIncome) : '',
    );
    _alertAt80Percent = existing.alertAt80Percent;
    _autoCarryRecurringBills = existing.autoCarryRecurringBills;
    _syncBudgetsToBothPhones = existing.syncBudgetsToBothPhones;
  }

  @override
  void dispose() {
    for (final c in _categoryControllers.values) {
      c.dispose();
    }
    _incomeController.dispose();
    super.dispose();
  }

  String _formatInputValue(double value) {
    if (value <= 0) return '0';
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(0);
  }

  double get _totalBudget => _categoryBudgets.values
      .fold(0.0, (sum, value) => sum + (value > 0 ? value : 0.0));

  Future<void> _saveBudget() async {
    setState(() => _isSaving = true);
    try {
      final config = BudgetConfig(
        categoryBudgets: Map<String, double>.from(_categoryBudgets),
        monthlyIncome: _monthlyIncome,
        alertAt80Percent: _alertAt80Percent,
        autoCarryRecurringBills: _autoCarryRecurringBills,
        syncBudgetsToBothPhones: _syncBudgetsToBothPhones,
      );
      await context.read<ExpenseProvider>().saveBudgetConfig(config);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            config.hasBudget
                ? 'Saved budget plan (${AppFormatters.formatShekel(config.totalBudget, compactIfWhole: true)}/cycle)${config.syncBudgetsToBothPhones ? ' & synced' : ''}'
                : 'Budget limits cleared',
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF0F766E),
        ),
      );
      Navigator.of(context).pop(true);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _clearBudgets() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Budget Limits?'),
        content: const Text(
          'This removes monthly budget caps and returns the dashboard to standard expense tracking mode. Your expenses will not be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Clear Limits'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await context.read<ExpenseProvider>().saveBudgetConfig(
          BudgetConfig.empty().copyWith(
            alertAt80Percent: _alertAt80Percent,
            autoCarryRecurringBills: _autoCarryRecurringBills,
            syncBudgetsToBothPhones: _syncBudgetsToBothPhones,
          ),
        );
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final cycle = context.read<ExpenseProvider>().currentCycle;
    final totalBudget = _totalBudget;
    final projectedSavings =
        _monthlyIncome > 0 ? (_monthlyIncome - totalBudget) : 0.0;
    final savingsPct = _monthlyIncome > 0
        ? ((projectedSavings / _monthlyIncome) * 100).round()
        : 0;

    return Scaffold(
      appBar: AppBar(
        title: Text('Cycle Budget Setup (${cycle.shortLabel})'),
        actions: [
          if (context.read<ExpenseProvider>().budgetConfig.hasBudget)
            TextButton(
              onPressed: _isSaving ? null : _clearBudgets,
              child: const Text('Clear'),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            // Total Monthly Budget + Optional Income / Savings Summary Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF0F766E).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: const Color(0xFF0F766E).withValues(alpha: 0.25),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total Monthly Budget',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        AppFormatters.formatShekel(
                          totalBudget,
                          compactIfWhole: true,
                        ),
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F766E),
                        ),
                      ),
                    ],
                  ),
                  if (_isUsingSuggestedStarter) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Starter suggestions pre-filled — adjust each category below and tap Save.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.savings_outlined,
                          size: 18,
                          color: Colors.teal.shade700,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Monthly Income (optional):',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF334155),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _incomeController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            textAlign: TextAlign.end,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                            decoration: const InputDecoration(
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              prefixText: '${AppFormatters.shekelSymbol} ',
                              hintText: '0',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (val) {
                              setState(() {
                                _monthlyIncome =
                                    double.tryParse(val.trim()) ?? 0.0;
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_monthlyIncome > 0) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: projectedSavings >= 0
                            ? Colors.green.shade50
                            : Colors.red.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: projectedSavings >= 0
                              ? Colors.green.shade200
                              : Colors.red.shade200,
                        ),
                      ),
                      child: Text(
                        projectedSavings >= 0
                            ? 'Savings Goal: ${AppFormatters.formatShekel(projectedSavings, compactIfWhole: true)} ($savingsPct% of income)'
                            : 'Budget exceeds income by ${AppFormatters.formatShekel(projectedSavings.abs(), compactIfWhole: true)}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: projectedSavings >= 0
                              ? Colors.green.shade800
                              : Colors.red.shade800,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),

            // 5 Category Budget Sliders & Inputs
            const Text(
              'Category Limits',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                children: Expense.categories.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final cat = entry.value;
                  final meta = CategoryStyle.of(cat);
                  final value = _categoryBudgets[cat] ?? 0.0;
                  final sliderMax = math.max(10000.0, (value / 500).ceil() * 500.0);

                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: meta.color.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                meta.icon,
                                size: 20,
                                color: meta.color,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    meta.name,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                  SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      activeTrackColor: meta.color,
                                      thumbColor: meta.color,
                                      inactiveTrackColor:
                                          meta.color.withValues(alpha: 0.18),
                                      overlayColor:
                                          meta.color.withValues(alpha: 0.12),
                                      trackHeight: 4,
                                    ),
                                    child: Slider(
                                      value: value.clamp(0.0, sliderMax),
                                      min: 0,
                                      max: sliderMax,
                                      divisions: (sliderMax / 50).round(),
                                      onChanged: (newVal) {
                                        final rounded =
                                            (newVal / 50).round() * 50.0;
                                        setState(() {
                                          _categoryBudgets[cat] = rounded;
                                          _categoryControllers[cat]!.text =
                                              _formatInputValue(rounded);
                                        });
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 96,
                              child: TextField(
                                controller: _categoryControllers[cat],
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                textAlign: TextAlign.end,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                                decoration: InputDecoration(
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 10,
                                  ),
                                  prefixText: AppFormatters.shekelSymbol,
                                  prefixStyle: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: meta.color,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onChanged: (raw) {
                                  final parsed =
                                      double.tryParse(raw.trim()) ?? 0.0;
                                  setState(() {
                                    _categoryBudgets[cat] =
                                        parsed > 0 ? parsed : 0.0;
                                  });
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (idx < Expense.categories.length - 1)
                        Divider(height: 1, color: Colors.grey.shade200),
                    ],
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 18),

            // Smart Budgeting Toggles
            Material(
              color: Colors.white,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text(
                      'Alert at 80% of category budget',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      'Notify when a category nears or exceeds its limit',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: _alertAt80Percent,
                    onChanged: (v) => setState(() => _alertAt80Percent = v),
                  ),
                  Divider(height: 1, color: Colors.grey.shade200),
                  SwitchListTile(
                    title: const Text(
                      'Auto-carry recurring bills each cycle',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      'Reserve unpaid recurring bills in Safe to Spend with 1-tap Mark Paid',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: _autoCarryRecurringBills,
                    onChanged: (v) =>
                        setState(() => _autoCarryRecurringBills = v),
                  ),
                  Divider(height: 1, color: Colors.grey.shade200),
                  SwitchListTile(
                    title: const Text(
                      'Sync budgets to both phones',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      'Automatically share budget changes via encrypted P2P sync',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: _syncBudgetsToBothPhones,
                    onChanged: (v) =>
                        setState(() => _syncBudgetsToBothPhones = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Save Budget Plan Button
            SizedBox(
              height: 54,
              child: FilledButton.icon(
                onPressed: _isSaving ? null : _saveBudget,
                icon: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_circle_outline),
                label: const Text(
                  'Save Budget Plan',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
