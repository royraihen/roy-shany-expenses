import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../models/billing_cycle.dart';
import '../models/expense.dart';
import '../providers/expense_provider.dart';
import '../services/rasb_file_service.dart';
import '../utils/category_style.dart';
import '../utils/formatters.dart';

class AddExpenseScreen extends StatefulWidget {
  final String? initialCategory;

  const AddExpenseScreen({
    super.key,
    this.initialCategory,
  });

  @override
  State<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends State<AddExpenseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _reasonController = TextEditingController();
  final _reasonFocusNode = FocusNode();

  String? _selectedCategory;
  String _selectedBillType = Expense.billTypeOneTime;
  bool _showCategoryValidationError = false;
  String _selectedSpender = Expense.spenderRoy;
  String? _selectedCreditCard;
  bool _showCreditCardValidationError = false;
  DateTime _selectedDate = DateTime.now();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialCategory != null &&
        Expense.categories.contains(widget.initialCategory)) {
      _selectedCategory = widget.initialCategory;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _reasonController.dispose();
    _reasonFocusNode.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedDate),
    );
    if (!mounted) return;

    setState(() {
      _selectedDate = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime?.hour ?? _selectedDate.hour,
        pickedTime?.minute ?? _selectedDate.minute,
      );
    });
  }

  Future<void> _saveExpense({
    required bool openShareWindow,
    bool shareAsRasbFile = false,
  }) async {
    final isCategorySelected =
        _selectedCategory != null && _selectedCategory!.isNotEmpty;
    final isFormValid = _formKey.currentState?.validate() ?? false;
    final isCardSelected =
        _selectedCreditCard != null && _selectedCreditCard!.isNotEmpty;

    setState(() {
      _showCategoryValidationError = !isCategorySelected;
      _showCreditCardValidationError = !isCardSelected;
    });

    if (!isCategorySelected || !isFormValid || !isCardSelected) {
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final parsedAmount = double.parse(
        _amountController.text.trim().replaceAll(',', '.'),
      );
      final isBills = _selectedCategory == Expense.categoryBills;
      final expense = Expense(
        id: const Uuid().v4(),
        spenderName: _selectedSpender,
        amount: parsedAmount,
        timestamp: _selectedDate,
        category: _selectedCategory!,
        billType: isBills ? _selectedBillType : null,
        reason: _reasonController.text.trim(),
        creditCardUsed: _selectedCreditCard!,
      );

      // 1. Save locally and automatically sync in the background to the other phone
      final provider = context.read<ExpenseProvider>();
      await provider.addExpense(expense);

      if (!mounted) return;
      final catDisplay = expense.effectiveBillType != null
          ? '${expense.category} (${expense.effectiveBillType})'
          : expense.category;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Saved & auto-synced: $catDisplay → ${expense.reason} (${AppFormatters.formatShekel(expense.amount)})',
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.green.shade700,
        ),
      );
      Navigator.of(context).pop(expense);

      // 2. Optionally open the native share window for WhatsApp
      if (openShareWindow) {
        if (shareAsRasbFile) {
          await RasbFileService.shareSingleExpense(expense);
        } else {
          await RasbFileService.shareOneTapWhatsAppSync(expense);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving expense: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Widget _buildCategoryTile(String cat) {
    final meta = CategoryStyle.of(cat);
    final isSelected = _selectedCategory == cat;
    return Material(
      color: isSelected ? meta.color : meta.color.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          setState(() {
            final wasBills = _selectedCategory == Expense.categoryBills;
            _selectedCategory = cat;
            if (cat == Expense.categoryBills && !wasBills) {
              _selectedBillType = Expense.billTypeOneTime;
            }
            _showCategoryValidationError = false;
          });
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _reasonFocusNode.requestFocus();
            }
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? meta.color
                  : meta.color.withValues(alpha: 0.28),
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                meta.icon,
                size: 22,
                color: isSelected ? Colors.white : meta.color,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  meta.name,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: isSelected
                        ? Colors.white
                        : const Color(0xFF0F172A),
                  ),
                ),
              ),
              if (isSelected)
                const Icon(
                  Icons.check_circle,
                  size: 18,
                  color: Colors.white,
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedCycle = BillingCycle.fromDate(_selectedDate);
    final selectedCatMeta = _selectedCategory != null
        ? CategoryStyle.of(_selectedCategory!)
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Add New Expense'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // STEP 1: Category Selection (MANDATORY: Shany, Roy, Adam, Home, Bills)
              const Text(
                '1. Category *',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'Choose a main category first, then enter the expense details below.',
                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _showCategoryValidationError
                        ? Theme.of(context).colorScheme.error
                        : Colors.grey.shade300,
                    width: _showCategoryValidationError ? 1.5 : 1,
                  ),
                ),
                child: Column(
                  children: [
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 2.65,
                      children: Expense.categories
                          .where((cat) => cat != Expense.categoryBills)
                          .map((cat) => _buildCategoryTile(cat))
                          .toList(),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 48,
                      width: double.infinity,
                      child: _buildCategoryTile(Expense.categoryBills),
                    ),
                  ],
                ),
              ),
              if (_showCategoryValidationError)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 12),
                  child: Text(
                    'Please select a category (Shany, Roy, Adam, Home, or Bills).',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 12.5,
                    ),
                  ),
                ),

              // Bill Type Radio Buttons (shown when Bills is selected; default: One time)
              if (_selectedCategory == Expense.categoryBills) ...[
                const SizedBox(height: 16),
                const Text(
                  'Bill Type *',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF4F46E5),
                  ),
                ),
                const SizedBox(height: 8),
                Material(
                  color: Colors.white,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(
                      color: const Color(0xFF4F46E5).withValues(alpha: 0.45),
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: RadioGroup<String>(
                    groupValue: _selectedBillType,
                    onChanged: (value) {
                      if (value != null) {
                        setState(() {
                          _selectedBillType = value;
                        });
                      }
                    },
                    child: Column(
                      children: [
                        RadioListTile<String>(
                          value: Expense.billTypeOneTime,
                          title: const Text(
                            Expense.billTypeOneTime,
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Single payment bill',
                            style: TextStyle(fontSize: 12),
                          ),
                          secondary: const Icon(
                            Icons.event_available_rounded,
                            color: Color(0xFF4F46E5),
                          ),
                        ),
                        const Divider(height: 1),
                        RadioListTile<String>(
                          value: Expense.billTypeRecurring,
                          title: const Text(
                            Expense.billTypeRecurring,
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Monthly / repeating bill',
                            style: TextStyle(fontSize: 12),
                          ),
                          secondary: const Icon(
                            Icons.repeat_rounded,
                            color: Color(0xFF4F46E5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),

              // STEP 2: Expense Details / Reason (MANDATORY - Unlocked after category selection)
              Row(
                children: [
                  Text(
                    selectedCatMeta != null
                        ? '2. ${selectedCatMeta.name} → Expense Details *'
                        : '2. Expense Details *',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: selectedCatMeta?.color ?? const Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              GestureDetector(
                onTap: selectedCatMeta == null
                    ? () {
                        setState(() {
                          _showCategoryValidationError = true;
                        });
                      }
                    : null,
                child: AbsorbPointer(
                  absorbing: selectedCatMeta == null,
                  child: TextFormField(
                    controller: _reasonController,
                    focusNode: _reasonFocusNode,
                    enabled: selectedCatMeta != null,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: selectedCatMeta == null
                          ? Colors.grey.shade100
                          : Colors.white,
                      hintText: selectedCatMeta != null
                          ? selectedCatMeta.inputHint
                          : 'Select a category above first...',
                      prefixIcon: Icon(
                        selectedCatMeta?.icon ?? Icons.lock_outline,
                        color: selectedCatMeta?.color ?? Colors.grey.shade500,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: selectedCatMeta?.color ??
                              const Color(0xFF0F766E),
                          width: 2,
                        ),
                      ),
                    ),
                    validator: (value) {
                      if (_selectedCategory == null) {
                        return 'Please select a category above first.';
                      }
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter what this $_selectedCategory expense was for.';
                      }
                      return null;
                    },
                  ),
                ),
              ),
              const SizedBox(height: 22),

              // Amount field with Shekel symbol (₪)
              const Text(
                'Amount (${AppFormatters.shekelSymbol}) *',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  prefixText: '${AppFormatters.shekelSymbol} ',
                  prefixStyle: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F766E),
                  ),
                  hintText: '0.00',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter an amount in ${AppFormatters.shekelSymbol}.';
                  }
                  final normalized = value.trim().replaceAll(',', '.');
                  final parsed = double.tryParse(normalized);
                  if (parsed == null || parsed <= 0) {
                    return 'Please enter a valid amount greater than 0.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 22),

              // Spender selection (Roy vs Shany)
              const Text(
                'Paid By',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment<String>(
                    value: Expense.spenderRoy,
                    label: Text('Roy'),
                    icon: Icon(Icons.person),
                  ),
                  ButtonSegment<String>(
                    value: Expense.spenderShany,
                    label: Text('Shany'),
                    icon: Icon(Icons.person_outline),
                  ),
                ],
                selected: {_selectedSpender},
                onSelectionChanged: (selection) {
                  setState(() {
                    _selectedSpender = selection.first;
                  });
                },
              ),
              const SizedBox(height: 22),

              // Credit Card Used (Radio buttons - MANDATORY)
              const Text(
                'Credit Card Used *',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Material(
                color: Colors.white,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  side: BorderSide(
                    color: _showCreditCardValidationError
                        ? Theme.of(context).colorScheme.error
                        : Colors.grey.shade400,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: RadioGroup<String>(
                  groupValue: _selectedCreditCard,
                  onChanged: (value) {
                    setState(() {
                      _selectedCreditCard = value;
                      _showCreditCardValidationError = false;
                    });
                  },
                  child: Column(
                    children: [
                      RadioListTile<String>(
                        value: Expense.cardRoy,
                        title: const Text(
                          Expense.cardRoy,
                          style: TextStyle(fontWeight: FontWeight.w500),
                        ),
                        secondary: const Icon(
                          Icons.credit_card,
                          color: Color(0xFF2563EB),
                        ),
                      ),
                      const Divider(height: 1),
                      RadioListTile<String>(
                        value: Expense.cardShany,
                        title: const Text(
                          Expense.cardShany,
                          style: TextStyle(fontWeight: FontWeight.w500),
                        ),
                        secondary: const Icon(
                          Icons.credit_card,
                          color: Color(0xFFDB2777),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_showCreditCardValidationError)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 12),
                  child: Text(
                    'Please select which credit card was used (mandatory).',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              const SizedBox(height: 22),

              // Date & Time selector (showing active 10th-to-9th cycle)
              ListTile(
                tileColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.grey.shade300),
                ),
                leading: const Icon(Icons.calendar_today_outlined),
                title: const Text(
                  'Date & Time',
                  style: TextStyle(fontSize: 13, color: Colors.black54),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppFormatters.formatDateTime(_selectedDate),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                    Text(
                      'Billing cycle: ${selectedCycle.fullLabel}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF0F766E),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                trailing: TextButton(
                  onPressed: _pickDateTime,
                  child: const Text('Change'),
                ),
              ),
              const SizedBox(height: 30),

              // Primary Save & Auto-Sync button
              SizedBox(
                height: 54,
                child: FilledButton.icon(
                  onPressed: _isSaving
                      ? null
                      : () => _saveExpense(openShareWindow: false),
                  icon: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.cloud_done_outlined),
                  label: const Text(
                    'Save Expense (Auto-Syncs)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSaving
                          ? null
                          : () => _saveExpense(
                                openShareWindow: true,
                                shareAsRasbFile: false,
                              ),
                      icon: const Icon(Icons.link, size: 18),
                      label: const Text('Save & WhatsApp Link'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSaving
                          ? null
                          : () => _saveExpense(
                                openShareWindow: true,
                                shareAsRasbFile: true,
                              ),
                      icon: const Icon(Icons.attach_file, size: 18),
                      label: const Text('Save & .rasb File'),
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
