import '../../application/session/game_session.dart';
import '../../core/game_clock.dart';
import '../../domain/entities/finance.dart';
import 'charts.dart';

/// Grafikler için son 7 günün gelir/gider noktaları. Rapor yoksa sıfır gösterilir.
List<BarPoint> last7DayPoints(GameSession session) {
  final state = session.state;
  final byDay = {for (final r in state.reports) r.day: r};
  final clock = session.clock;
  final points = <BarPoint>[];
  for (var i = 0; i < 7; i++) {
    final dayNumber = state.day - 6 + i;
    final DateTime date;
    if (dayNumber >= 1) {
      date = clock.dateForDayNumber(dayNumber);
    } else {
      date = clock.dateForUpcoming(state.day + i - 6);
    }
    final report = byDay[dayNumber];
    final label = GameClock.weekdayShort[clock.weekdayIndex(date)];
    points.add(BarPoint(
      label: label,
      incomeKurus: report?.revenueKurus ?? 0,
      expenseKurus: report?.totalExpenseKurus ?? 0,
    ));
  }
  return points;
}

/// Günlük net kârın son 30 günlük toplamı.
int trailingProfit(GameSession session) {
  final s = session.state;
  final start = s.reports.length > 30 ? s.reports.length - 30 : 0;
  return s.reports.sublist(start).fold<int>(0, (a, r) => a + r.netProfitKurus);
}

/// Son 7 günün ortalama net kârı.
int sevenDayAverageProfit(GameSession session) {
  final reports = session.state.reports;
  if (reports.isEmpty) return 0;
  final start = reports.length > 7 ? reports.length - 7 : 0;
  final slice = reports.sublist(start);
  return (slice.fold<int>(0, (a, r) => a + r.netProfitKurus) / slice.length).round();
}

/// En son raporun bir önceki rapora göre yüzde değişimi (0..1). Hesaplanamazsa null.
double? latestProfitChangeRatio(GameSession session) {
  final reports = session.state.reports;
  if (reports.length < 2) return null;
  final prev = reports[reports.length - 2].netProfitKurus;
  final last = reports.last.netProfitKurus;
  if (prev == 0) return null;
  return (last - prev) / prev.abs();
}

String moneyAxisLabel(int kurus) {
  final lira = kurus / 100;
  if (lira >= 1000000) return '${(lira / 1000000).toStringAsFixed(1).replaceAll('.', ',')} Mn';
  if (lira >= 1000) return '${(lira / 1000).toStringAsFixed(0)} B';
  return lira.toStringAsFixed(0);
}

/// [başlangıç, bitiş] gün numaraları için raporların toplamı.
DailyReport? buildPeriodSummary({
  required List<DailyReport> reports,
  required int fromDay,
  required int toDay,
}) {
  final slice = reports.where((r) => r.day >= fromDay && r.day <= toDay).toList();
  if (slice.isEmpty) return null;
  var revenue = 0;
  var cogs = 0;
  var salary = 0;
  var rent = 0;
  var utilities = 0;
  var other = 0;
  var severance = 0;
  var interestExp = 0;
  var fee = 0;
  var interestInc = 0;
  var net = 0;
  var visitors = 0;
  var buyers = 0;
  var unitsSold = 0;
  var unitsLost = 0;
  var stockout = 0;
  var satSum = 0;
  var repSum = 0;
  var last = slice.last;
  final topAgg = <String, int>{};
  for (final r in slice) {
    revenue += r.revenueKurus;
    cogs += r.cogsKurus;
    salary += r.salaryKurus;
    rent += r.rentKurus;
    utilities += r.utilitiesKurus;
    other += r.otherExpenseKurus;
    severance += r.severanceKurus;
    interestExp += r.interestExpenseKurus;
    fee += r.feeExpenseKurus;
    interestInc += r.interestIncomeKurus;
    net += r.netProfitKurus;
    visitors += r.visitors;
    buyers += r.buyers;
    unitsSold += r.unitsSold;
    unitsLost += r.unitsLost;
    stockout += r.stockoutProducts;
    satSum += r.avgSatisfaction;
    repSum += r.reputation;
    for (final p in r.topProducts) {
      topAgg[p.productId] = (topAgg[p.productId] ?? 0) + p.units;
    }
  }
  final topEntries = topAgg.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return DailyReport(
    day: last.day,
    revenueKurus: revenue,
    cogsKurus: cogs,
    salaryKurus: salary,
    rentKurus: rent,
    utilitiesKurus: utilities,
    otherExpenseKurus: other,
    severanceKurus: severance,
    interestExpenseKurus: interestExp,
    feeExpenseKurus: fee,
    interestIncomeKurus: interestInc,
    netProfitKurus: net,
    cashEndKurus: last.cashEndKurus,
    inventoryValueKurus: last.inventoryValueKurus,
    goodsInTransitKurus: last.goodsInTransitKurus,
    totalAssetsKurus: last.totalAssetsKurus,
    totalLiabilitiesKurus: last.totalLiabilitiesKurus,
    netAssetsKurus: last.netAssetsKurus,
    companyValueKurus: last.companyValueKurus,
    visitors: visitors,
    buyers: buyers,
    unitsSold: unitsSold,
    unitsLost: unitsLost,
    stockoutProducts: stockout,
    avgSatisfaction: (satSum / slice.length).round(),
    reputation: (repSum / slice.length).round(),
    topProducts: topEntries.take(3).map((e) => ProductSaleStat(productId: e.key, units: e.value, revenueKurus: 0, profitKurus: 0)).toList(),
  );
}
