import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:expense_tracker/models/billing_cycle.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/screens/add_expense_screen.dart';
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

    // All 4 main categories should be visible
    expect(find.text('Shany'), findsWidgets);
    expect(find.text('Roy'), findsWidgets);
    expect(find.text('Adam'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);

    // Before selecting category, prompt indicates category must be selected first
    expect(find.text('Select a category above first...'), findsOneWidget);

    // Tap Home category
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();

    // After selecting Home, label updates to guide user input for Home
    expect(find.text('2. Home → Expense Details *'), findsOneWidget);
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
}
