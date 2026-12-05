import 'package:flutter/material.dart';
import '../models/expense.dart';

class CategoryMeta {
  final String name;
  final Color color;
  final IconData icon;
  final String inputHint;

  const CategoryMeta({
    required this.name,
    required this.color,
    required this.icon,
    required this.inputHint,
  });
}

class CategoryStyle {
  static const Map<String, CategoryMeta> _meta = {
    Expense.categoryShany: CategoryMeta(
      name: Expense.categoryShany,
      color: Color(0xFFDB2777),
      icon: Icons.person_3_rounded,
      inputHint: 'e.g., Clothes, Coffee, Cosmetics...',
    ),
    Expense.categoryRoy: CategoryMeta(
      name: Expense.categoryRoy,
      color: Color(0xFF2563EB),
      icon: Icons.person_rounded,
      inputHint: 'e.g., Coffee, Barber, Gym...',
    ),
    Expense.categoryAdam: CategoryMeta(
      name: Expense.categoryAdam,
      color: Color(0xFFD97706),
      icon: Icons.child_care_rounded,
      inputHint: 'e.g., Clothes, Toys, Diapers...',
    ),
    Expense.categoryHome: CategoryMeta(
      name: Expense.categoryHome,
      color: Color(0xFF0F766E),
      icon: Icons.home_rounded,
      inputHint: 'e.g., Meat from Carrefour, Groceries, Cleaning...',
    ),
    Expense.categoryBills: CategoryMeta(
      name: Expense.categoryBills,
      color: Color(0xFF4F46E5),
      icon: Icons.receipt_long_rounded,
      inputHint: 'e.g., Electricity, Water, Arnona, Internet...',
    ),
  };

  static CategoryMeta of(String category) {
    final normalized = Expense.normalizeCategory(category);
    return _meta[normalized] ?? _meta[Expense.categoryHome]!;
  }

  static Color colorOf(String category) => of(category).color;

  static IconData iconOf(String category) => of(category).icon;

  static String hintOf(String category) => of(category).inputHint;
}
