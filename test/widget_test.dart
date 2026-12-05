import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:expense_tracker/models/billing_cycle.dart';
import 'package:expense_tracker/models/budget_config.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/screens/add_expense_screen.dart';
import 'package:expense_tracker/screens/budget_setup_screen.dart';
import 'package:expense_tracker/screens/card_expenses_screen.dart';
import 'package:expense_tracker/services/auto_sync_service.dart';
import 'package:expense_tracker/utils/formatters.dart';

void main() {
  test('BillingCycle calculates 10th-to-9th cycles accurately', () {
    // 10 Nov 2026 starts 10.11 - 9.12
    final startBoundary = BillingCycle.fromDate(DateTime(2026, 11, 10, 0, 0));
    expect(startBoundary.shortLabel, equals('10.11 - 9.12'));
    expect(startBoundary.fullLabel, equals('10.11 - 9.12.2026'));

    // 2 Dec 2026 belongs to 10.11 - 9.12
    final midCycle = BillingCycle.fromDate(DateTime(2026, 12, 2, 14, 0));
    expect(midCycle, equals(startBoundary));
    expect(startBoundary.contains(DateTime(2026, 12, 9, 23, 59, 59)), isTrue);
    expect(startBoundary.contains(DateTime(2026, 11, 9, 23, 59, 59)), isFalse);
    expect(startBoundary.contains(DateTime(2026, 12, 10, 0, 0, 0)), isFalse);

    // 9 Nov 2026 belongs to 10.10 - 9.11
    final prevCycle = BillingCycle.fromDate(DateTime(2026, 11, 9, 23, 59));
    expect(prevCycle.shortLabel, equals('10.10 - 9.11'));

    // Cross-year rollover: 10 Dec 2026 -> 9 Jan 2027
    final crossYearStart = BillingCycle.fromDate(DateTime(2026, 12, 10));
    final crossYearJan = BillingCycle.fromDate(DateTime(2027, 1, 9, 18, 0));
    expect(crossYearStart, equals(crossYearJan));
    expect(crossYearStart.shortLabel, equals('10.12 - 9.01'));
    expect(crossYearStart.fullLabel, equals('10.12.2026 - 9.01.2027'));
  });

  test(
      'Expense category & .rasb serialization, backward compatibility, Shekel formatting, and P2P password encryption work properly',
      () {
    final now = DateTime(2026, 11, 10, 14, 30);
    final expense = Expense(
      id: '123e4567-e89b-12d3-a456-426614174000',
      spenderName: Expense.spenderRoy,
      amount: 150.5,
      timestamp: now,
      category: Expense.categoryHome,
      reason: 'Meat from Carfur',
      creditCardUsed: Expense.cardRoy,
    );

    final rasbContent = json.encode({
      'format': 'rasb',
      'version': 1,
      'app': 'Roy & Shany Budget',
      'exportedAt': now.toIso8601String(),
      'expenses': [expense.toMap()],
    });

    final parsed = Expense.parseFlexibleJson(rasbContent);
    expect(parsed.length, 1);
    expect(parsed.first.id, expense.id);
    expect(parsed.first.category, Expense.categoryHome);
    expect(parsed.first.reason, 'Meat from Carfur');

    // Backward compatibility: legacy JSON without category defaults to Home
    final legacyJson = json.encode({
      'id': 'legacy-1',
      'spenderName': Expense.spenderShany,
      'amount': 42.0,
      'timestamp': now.toIso8601String(),
      'reason': 'Coffee',
      'creditCardUsed': Expense.cardShany,
    });
    final legacyParsed = Expense.parseFlexibleJson(legacyJson);
    expect(legacyParsed.first.category, Expense.categoryHome);
    expect(legacyParsed.first.effectiveBillType, isNull);

    // Bills category supports One time (default) and Recurring
    final recurringBill = Expense(
      id: 'bill-1',
      spenderName: Expense.spenderRoy,
      amount: 320.0,
      timestamp: now,
      category: Expense.categoryBills,
      billType: Expense.billTypeRecurring,
      reason: 'Internet',
      creditCardUsed: Expense.cardRoy,
    );
    final parsedBill = Expense.fromJson(recurringBill.toJson());
    expect(parsedBill.category, Expense.categoryBills);
    expect(parsedBill.effectiveBillType, Expense.billTypeRecurring);
    expect(parsedBill.isRecurringBill, isTrue);

    final defaultBill = Expense.fromMap({
      'id': 'bill-2',
      'spenderName': Expense.spenderShany,
      'amount': 500.0,
      'timestamp': now.toIso8601String(),
      'category': Expense.categoryBills,
      'reason': 'Electricity',
      'creditCardUsed': Expense.cardShany,
    });
    expect(defaultBill.effectiveBillType, Expense.billTypeOneTime);
    expect(defaultBill.isRecurringBill, isFalse);

    final formatted = AppFormatters.formatShekel(expense.amount);
    expect(formatted.contains('₪'), isTrue);

    // Verify P2P topic derivation and authenticated encryption
    final topicA = AutoSyncService.deriveTopic('RoyAndShanySecret!');
    final topicB = AutoSyncService.deriveTopic('DifferentPassword');
    expect(topicA, isNot(equals(topicB)));

    final encrypted =
        AutoSyncService.encryptPayload(rasbContent, 'RoyAndShanySecret!');
    expect(encrypted.contains('Meat from Carfur'), isFalse);

    final decryptedRight =
        AutoSyncService.decryptPayload(encrypted, 'RoyAndShanySecret!');
    expect(decryptedRight, equals(rasbContent));

    final decryptedWrong =
        AutoSyncService.decryptPayload(encrypted, 'WrongPassword');
    expect(decryptedWrong, isNull);
  });

  testWidgets('AddExpenseScreen requires category selection before input',
      (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ExpenseProvider(),
        child: const MaterialApp(
          home: AddExpenseScreen(),
        ),
      ),
    );

    // All 5 main categories should be visible
    expect(find.text('Shany'), findsWidgets);
    expect(find.text('Roy'), findsWidgets);
    expect(find.text('Adam'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Bills'), findsOneWidget);

    // Bill Type radio buttons should be hidden before Bills is selected
    expect(find.text('One time'), findsNothing);
    expect(find.text('Recurring'), findsNothing);

    // Before selecting category, prompt indicates category must be selected first
    expect(find.text('Select a category above first...'), findsOneWidget);

    // Tap Bills category -> One time & Recurring radio buttons appear with One time default
    await tester.tap(find.text('Bills'));
    await tester.pumpAndSettle();

    expect(find.text('One time'), findsOneWidget);
    expect(find.text('Recurring'), findsOneWidget);

    final radioGroup = tester.widget<RadioGroup<String>>(
      find.byWidgetPredicate(
        (w) =>
            w is RadioGroup<String> &&
            w.groupValue == Expense.billTypeOneTime,
      ),
    );
    expect(radioGroup.groupValue, equals(Expense.billTypeOneTime));

    // Switch to Recurring
    await tester.tap(find.text('Recurring'));
    await tester.pumpAndSettle();

    final updatedRadioGroup = tester.widget<RadioGroup<String>>(
      find.byWidgetPredicate(
        (w) =>
            w is RadioGroup<String> &&
            w.groupValue == Expense.billTypeRecurring,
      ),
    );
    expect(updatedRadioGroup.groupValue, equals(Expense.billTypeRecurring));

    await tester.scrollUntilVisible(
      find.text('2. Bills → Expense Details *'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('2. Bills → Expense Details *'), findsOneWidget);

    // Scroll back up to tap Home category -> Bill Type radio buttons disappear and label updates
    await tester.scrollUntilVisible(
      find.text('Home'),
      -120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();

    expect(find.text('2. Home → Expense Details *'), findsOneWidget);
    expect(find.text('One time'), findsNothing);
    expect(find.text('Recurring'), findsNothing);
  });

  testWidgets('CardExpensesScreen renders card summary and All Time toggle',
      (tester) async {
    const cycle = BillingCycle(startYear: 2026, startMonth: 11);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ExpenseProvider(),
        child: const MaterialApp(
          home: CardExpensesScreen(
            cardName: Expense.cardRoy,
            cycle: cycle,
          ),
        ),
      ),
    );

    expect(find.text("Roy's Card • 10.11 - 9.12"), findsOneWidget);
    expect(find.text("Roy's Card Total (10.11 - 9.12)"), findsOneWidget);

    await tester.tap(find.text('All Time'));
    await tester.pumpAndSettle();

    expect(find.text("Roy's Card • All Time"), findsOneWidget);
  });

  test('BudgetConfig serialization, savings math, and BillingCycle pace work',
      () {
    const cycle = BillingCycle(startYear: 2026, startMonth: 11);
    expect(cycle.totalDays, equals(30));
    expect(cycle.dayNumberFor(DateTime(2026, 11, 10)), equals(1));
    expect(cycle.dayNumberFor(DateTime(2026, 12, 4)), equals(25));
    expect(cycle.daysRemainingFrom(DateTime(2026, 12, 4)), equals(6));
    expect(cycle.progressRatioFor(DateTime(2026, 12, 4)), closeTo(25 / 30, 0.001));

    final config = BudgetConfig.suggestedStarter().copyWith(
      monthlyIncome: 20000,
      updatedAtEpochMs: 1700000000000,
    );
    expect(config.totalBudget, equals(12000));
    expect(config.projectedSavings, equals(8000));
    expect(config.savingsRatePct, equals(40));

    final parsed = BudgetConfig.fromJson(config.toJson());
    expect(parsed.totalBudget, equals(12000));
    expect(parsed.budgetForCategory(Expense.categoryHome), equals(4000));
    expect(parsed.budgetForCategory(Expense.categoryBills), equals(3500));
    expect(parsed.monthlyIncome, equals(20000));
    expect(parsed.alertAt80Percent, isTrue);
    expect(parsed.autoCarryRecurringBills, isTrue);
    expect(parsed.syncBudgetsToBothPhones, isTrue);
    expect(parsed.updatedAtEpochMs, equals(1700000000000));
  });

  testWidgets('BudgetSetupScreen displays starter plan and toggles',
      (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ExpenseProvider(),
        child: const MaterialApp(
          home: BudgetSetupScreen(),
        ),
      ),
    );

    expect(find.text('Total Monthly Budget'), findsOneWidget);
    expect(find.text('₪12,000'), findsOneWidget);
    expect(find.text('Shany'), findsOneWidget);
    expect(find.text('Roy'), findsOneWidget);
    expect(find.text('Adam'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Bills'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Save Budget Plan'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Alert at 80% of category budget'), findsOneWidget);
    expect(find.text('Auto-carry recurring bills each cycle'), findsOneWidget);
    expect(find.text('Sync budgets to both phones'), findsOneWidget);
    expect(find.text('Save Budget Plan'), findsOneWidget);
  });
}
