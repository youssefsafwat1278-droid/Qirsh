import 'package:flutter_test/flutter_test.dart';
import 'package:money_companion/features/transactions/transactions_providers.dart';

void main() {
  test('monthly presets meet at the selected day in a short month', () {
    final before = transactionsRangeForPreset(
      TransactionsDatePreset.thisMonth,
      now: DateTime(2028, 2, 28, 23, 59),
      monthStartDay: 31,
    );
    final after = transactionsRangeForPreset(
      TransactionsDatePreset.thisMonth,
      now: DateTime(2028, 2, 29, 12),
      monthStartDay: 31,
    );
    final previous = transactionsRangeForPreset(
      TransactionsDatePreset.previousMonth,
      now: DateTime(2028, 2, 29, 12),
      monthStartDay: 31,
    );
    expect(before.from, DateTime(2028, 1, 31));
    expect(after.from, DateTime(2028, 2, 29));
    expect(previous.from, before.from);
    expect(previous.to, after.from);
  });

  test('rolling presets resolve to the current time on each read', () {
    final stored = TransactionsDateRange(
      preset: TransactionsDatePreset.today,
      from: DateTime(2026, 7, 5),
      to: DateTime(2026, 7, 5, 9),
    );

    final effective = effectiveTransactionsRange(
      stored,
      now: DateTime(2026, 7, 5, 12, 16),
    );

    expect(effective.from, DateTime(2026, 7, 5));
    expect(effective.to, DateTime(2026, 7, 5, 12, 16));
  });

  test('custom ranges stay fixed', () {
    final stored = TransactionsDateRange(
      preset: TransactionsDatePreset.custom,
      from: DateTime(2026, 6, 1),
      to: DateTime(2026, 6, 30, 23, 59),
    );

    final effective = effectiveTransactionsRange(
      stored,
      now: DateTime(2026, 7, 5, 12, 16),
    );

    expect(identical(effective, stored), isTrue);
  });
}
