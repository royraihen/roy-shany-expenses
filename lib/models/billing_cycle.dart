class BillingCycle implements Comparable<BillingCycle> {
  static const int cycleStartDay = 10;

  final int startYear;
  final int startMonth;

  const BillingCycle({
    required this.startYear,
    required this.startMonth,
  });

  /// Returns the 10th-to-9th billing cycle containing [date].
  /// Examples:
  /// - 10 Nov 2026 -> 10.11 - 9.12 (startYear: 2026, startMonth: 11)
  /// - 02 Dec 2026 -> 10.11 - 9.12 (startYear: 2026, startMonth: 11)
  /// - 09 Dec 2026 -> 10.11 - 9.12 (startYear: 2026, startMonth: 11)
  /// - 10 Dec 2026 -> 10.12 - 9.01 (startYear: 2026, startMonth: 12)
  factory BillingCycle.fromDate(DateTime date) {
    if (date.day >= cycleStartDay) {
      return BillingCycle(startYear: date.year, startMonth: date.month);
    }
    final prevMonth = DateTime(date.year, date.month - 1, 1);
    return BillingCycle(
      startYear: prevMonth.year,
      startMonth: prevMonth.month,
    );
  }

  /// Inclusive start of the cycle: 10th of [startMonth] at 00:00:00.
  DateTime get startDate => DateTime(startYear, startMonth, cycleStartDay);

  /// Exclusive end of the cycle: 10th of the next month at 00:00:00.
  DateTime get exclusiveEndDate =>
      DateTime(startYear, startMonth + 1, cycleStartDay);

  /// Inclusive last calendar day of the cycle: 9th of the next month.
  DateTime get inclusiveEndDate =>
      DateTime(startYear, startMonth + 1, cycleStartDay - 1);

  int get endYear => inclusiveEndDate.year;
  int get endMonth => inclusiveEndDate.month;

  bool contains(DateTime date) {
    return !date.isBefore(startDate) && date.isBefore(exclusiveEndDate);
  }

  /// Total calendar days in this 10th-to-9th billing cycle (28-31 days).
  int get totalDays => exclusiveEndDate.difference(startDate).inDays;

  /// 1-based day index within this cycle (clamped to `1..totalDays`).
  int dayNumberFor(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    final diff = normalized.difference(startDate).inDays + 1;
    return diff.clamp(1, totalDays);
  }

  /// Inclusive days remaining in this cycle starting from [date] (at least 1).
  int daysRemainingFrom(DateTime date) {
    final remaining = totalDays - dayNumberFor(date) + 1;
    return remaining.clamp(1, totalDays);
  }

  /// Expected pace ratio (`0.0..1.0`) for [date] within this cycle.
  double progressRatioFor(DateTime date) {
    if (totalDays <= 0) return 1.0;
    return (dayNumberFor(date) / totalDays).clamp(0.0, 1.0);
  }

  String get key => '$startYear-${startMonth.toString().padLeft(2, '0')}';

  /// Concise range label matching "10.11 - 9.12".
  String get shortLabel {
    final sm = startMonth.toString().padLeft(2, '0');
    final em = endMonth.toString().padLeft(2, '0');
    return '$cycleStartDay.$sm - ${cycleStartDay - 1}.$em';
  }

  /// Range label with year (e.g., "10.11 - 9.12.2026" or "10.12.2026 - 9.01.2027").
  String get fullLabel {
    final sm = startMonth.toString().padLeft(2, '0');
    final em = endMonth.toString().padLeft(2, '0');
    if (startYear == endYear) {
      return '$cycleStartDay.$sm - ${cycleStartDay - 1}.$em.$endYear';
    }
    return '$cycleStartDay.$sm.$startYear - ${cycleStartDay - 1}.$em.$endYear';
  }

  @override
  int compareTo(BillingCycle other) {
    final yearCmp = startYear.compareTo(other.startYear);
    if (yearCmp != 0) return yearCmp;
    return startMonth.compareTo(other.startMonth);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BillingCycle &&
        other.startYear == startYear &&
        other.startMonth == startMonth;
  }

  @override
  int get hashCode => Object.hash(startYear, startMonth);

  @override
  String toString() => fullLabel;
}
