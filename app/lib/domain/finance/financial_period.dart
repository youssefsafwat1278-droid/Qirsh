import '../../core/utils/riyadh_time.dart';
import '../reporting/date_range.dart';

/// MALI-062n / 028 / 063n — the ONE canonical financial period contract.
///
/// Every financial window is a **half-open** interval `[from, to)`: a moment at
/// exactly `to` belongs to the NEXT period, never this one. Boundaries are
/// computed in the **business timezone**, which is the device-local zone
/// (`RiyadhTime`); a period is derived once, here, and reused by every surface
/// (dashboard, reports, budgets, comparisons, notifications) so they cannot
/// disagree. The week starts on **Saturday** (see [RiyadhTime.startOfWeek]).
///
/// Surfaces must obtain periods from this resolver rather than re-deriving day/
/// week/month boundaries with ad-hoc `DateTime` math.
enum FinancialPeriodKind { day, week, month, year }

class FinancialPeriod {
  const FinancialPeriod._();

  static DateRange day(DateTime moment) =>
      DateRange(RiyadhTime.startOfDay(moment), RiyadhTime.endOfDay(moment));

  /// Saturday-anchored week, half-open `[startOfWeek, +7 days)`.
  static DateRange week(DateTime moment) =>
      DateRange(RiyadhTime.startOfWeek(moment), RiyadhTime.endOfWeek(moment));

  /// Clamp the chosen day independently in each short month.
  static DateRange month(DateTime moment, {int startDay = 1}) {
    final local = moment.toLocal();
    DateTime boundary(int month) {
      final lastDay = DateTime(local.year, month + 1, 0).day;
      return DateTime(local.year, month, startDay.clamp(1, lastDay));
    }

    final current = boundary(local.month);
    return local.isBefore(current)
        ? DateRange(boundary(local.month - 1), current)
        : DateRange(current, boundary(local.month + 1));
  }

  static int calendarDaysBetween(DateTime from, DateTime to) =>
      DateTime.utc(to.year, to.month, to.day)
          .difference(DateTime.utc(from.year, from.month, from.day))
          .inDays;

  static DateRange year(DateTime moment) {
    final local = moment.toLocal();
    return DateRange(DateTime(local.year), DateTime(local.year + 1));
  }

  static DateRange of(FinancialPeriodKind kind, DateTime moment,
          {int monthStartDay = 1}) =>
      switch (kind) {
        FinancialPeriodKind.day => day(moment),
        FinancialPeriodKind.week => week(moment),
        FinancialPeriodKind.month => month(moment, startDay: monthStartDay),
        FinancialPeriodKind.year => year(moment),
      };

  /// A custom range. [toExclusive] is the half-open upper bound — pass the moment
  /// AFTER the last included instant (e.g. the day after the last day).
  static DateRange custom(DateTime from, DateTime toExclusive) =>
      DateRange(from, toExclusive);
}
