import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/utils/date_formatter.dart';
import '../core/widgets/hatched_bar_chart.dart';
import '../data/models/expense.dart';
import 'database_provider.dart';

class FinanceMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, 1);
  }

  void shiftMonth(int delta) {
    state = DateTime(state.year, state.month + delta, 1);
  }
}

final financeMonthProvider = NotifierProvider<FinanceMonthNotifier, DateTime>(
  FinanceMonthNotifier.new,
);

class FinanceSummary {
  const FinanceSummary({
    required this.totalIncome,
    required this.totalExpense,
    required this.netCash,
    required this.expenses,
    required this.last7DaysBars,
  });

  final int totalIncome;
  final int totalExpense;
  final int netCash;
  final List<Expense> expenses;
  final List<DailyCashflowBar> last7DaysBars;
}

final financeSummaryProvider = FutureProvider<FinanceSummary>((ref) async {
  ref.watch(dataVersionProvider);
  final monthDate = ref.watch(financeMonthProvider);
  final monthKey = AppDateFormatter.toMonthKey(monthDate);

  final bookingRepo = ref.watch(bookingRepositoryProvider);
  final expenseRepo = ref.watch(expenseRepositoryProvider);

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  final results = await Future.wait([
    bookingRepo.getIncomeForMonth(monthKey),
    expenseRepo.getTotalExpenseForMonth(monthKey),
    expenseRepo.getExpensesForMonth(monthKey),
    bookingRepo.getDailyIncomeSeries(today, 7),
    expenseRepo.getDailyExpenseSeries(today, 7),
  ]);

  final totalIncome = results[0] as int;
  final totalExpense = results[1] as int;
  final expenses = results[2] as List<Expense>;
  final dailyIncome = results[3] as Map<String, int>;
  final dailyExpense = results[4] as Map<String, int>;

  final bars = List<DailyCashflowBar>.generate(7, (index) {
    final day = today.subtract(Duration(days: 6 - index));
    final key = AppDateFormatter.toDateKey(day);
    return DailyCashflowBar(
      dayLabel: AppDateFormatter.formatDayInitial(day),
      dateLabel: AppDateFormatter.formatShortDate(day),
      income: dailyIncome[key] ?? 0,
      expense: dailyExpense[key] ?? 0,
      isToday: index == 6,
    );
  });

  return FinanceSummary(
    totalIncome: totalIncome,
    totalExpense: totalExpense,
    netCash: totalIncome - totalExpense,
    expenses: expenses,
    last7DaysBars: bars,
  );
});
