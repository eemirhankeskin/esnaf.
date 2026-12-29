import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/bank_commands.dart';
import 'package:is_simulasyonu/domain/commands/market_commands.dart';
import 'package:is_simulasyonu/domain/commands/staff_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/engine/daily_simulation.dart';
import 'package:is_simulasyonu/domain/engine/market_math.dart';
import 'package:is_simulasyonu/domain/entities/game_state.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';

import '../test_helpers.dart';

class PolicyResult {
  PolicyResult(this.state, {required this.ordersPlaced, required this.depositEvents, required this.loanTaken});
  final GameState state;
  final int ordersPlaced;
  final int depositEvents;
  final bool loanTaken;
}

/// Dengeli bir oyuncu politikası: haftalık fiyat ayarı, günlük hızlı sipariş,
/// düzenli mevduat ve 45. günde küçük bir kredi.
PolicyResult playBalancedPolicy(
  GameContent content, {
  required int seed,
  required int days,
  int priceFactorBps = 10400,
  int depositKeepKurus = 0,
}) {
  var s = stockedTestGame(content, seed: seed);
  var ordersPlaced = 0;
  var depositEvents = 0;
  var loanTaken = false;
  final b = content.balance;

  for (var d = 1; d <= days; d++) {
    if (d % 7 == 1) {
      for (final p in content.products) {
        final target = (MarketMath.referencePrice(s, p) * priceFactorBps / 10000).round();
        if ((s.products[p.id]!.priceKurus - target).abs() > 25) {
          try {
            s = MarketCommands.setPrice(base: s, content: content, productId: p.id, priceKurus: target).state;
          } on GameException {
            // Geçersiz fiyat aralığında atla.
          }
        }
      }
    }

    try {
      final out = MarketCommands.quickOrder(base: s, content: content);
      if (out.state.orders.length > s.orders.length) ordersPlaced++;
      s = out.state;
    } on GameException {
      // Nakit veya kapasite yetersizse atla.
    }

    if (s.employees.length < 2 && d % 10 == 0 && LedgerMath.cash(s) > 6000000 && s.employees.length < b.maxEmployees) {
      try {
        s = StaffCommands.hireEmployee(base: s, content: content).state;
      } on GameException {
        // atla
      }
    }

    if (depositKeepKurus > 0 && d % 30 == 0) {
      final cash = LedgerMath.cash(s);
      if (cash > depositKeepKurus + b.depositMinKurus) {
        final amount = ((cash - depositKeepKurus) ~/ b.depositStepKurus) * b.depositStepKurus;
        if (amount >= b.depositMinKurus) {
          try {
            s = BankCommands.openDeposit(base: s, content: content, bankId: 'bank_netpara', amountKurus: amount, termDays: 30).state;
            depositEvents++;
          } on GameException {
            // atla
          }
        }
      }
    }

    if (d == 45 && !loanTaken) {
      try {
        s = BankCommands.takeLoan(base: s, content: content, bankId: 'bank_tarim', amountKurus: 3000000, termMonths: 12).state;
        loanTaken = true;
      } on GameException {
        // limit yoksa atla
      }
    }

    final out = DailySimulation.advance(base: s, content: content, newRevision: s.revision + 1);
    s = out.state;

    if (s.day != d) throw StateError('Gün sayacı hatalı: ${s.day} != $d');
    if (s.reports.length != d) throw StateError('Rapor sayısı hatalı: ${s.reports.length} != $d');
    LedgerMath.assertBalanced(s);
    if (LedgerMath.cash(s) < 0) throw StateError('Kasa negatif: gün $d');
    if (s.reservedCapacityUnits > s.store.capacityUnits) throw StateError('Kapasite aşıldı: gün $d');
    final profitFromReports = s.reports.fold<int>(0, (a, r) => a + r.netProfitKurus);
    if (profitFromReports != LedgerMath.cumulativeProfit(s)) {
      throw StateError('Rapor kârı defterle uyuşmuyor: gün $d');
    }
  }
  return PolicyResult(s, ordersPlaced: ordersPlaced, depositEvents: depositEvents, loanTaken: loanTaken);
}

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  test('30 gün dengeli politika: istikrarlı satış, kârlılık ve stok devri', () {
    final result = playBalancedPolicy(content, seed: 2026, days: 30);
    final s = result.state;
    final units = s.reports.fold<int>(0, (a, r) => a + r.unitsSold);
    final lost = s.reports.fold<int>(0, (a, r) => a + r.unitsLost);
    final profitableDays = s.reports.where((r) => r.netProfitKurus > 0).length;
    expect(result.ordersPlaced, greaterThan(5));
    expect(units, greaterThan(6000));
    expect(units, greaterThan(lost * 3));
    expect(profitableDays, greaterThanOrEqualTo(24));
    expect(s.employees.length, 2, reason: 'Politika uygun olduğunda ikinci çalışan işe alınır');
    expect(s.orders, isEmpty);
    expect(s.finance.loans, isEmpty);
    expect(s.lastReport!.companyValueKurus, greaterThan(LedgerMath.netAssets(s)));
  });

  test('365 gün dengeli politika: büyüme, kredi taksitleri, mevduat döngüsü ve enflasyon', () {
    final result = playBalancedPolicy(content, seed: 2026, days: 365, depositKeepKurus: 8000000);
    final s = result.state;
    final profitableDays = s.reports.where((r) => r.netProfitKurus > 0).length;
    final totalSales = s.reports.fold<int>(0, (a, r) => a + r.revenueKurus);
    final totalUnits = s.reports.fold<int>(0, (a, r) => a + r.unitsSold);
    final totalLost = s.reports.fold<int>(0, (a, r) => a + r.unitsLost);

    expect(s.day, 365);
    expect(s.reports.length, 365);
    expect(profitableDays, greaterThan(280));
    expect(totalSales, greaterThan(5000000));
    expect(totalUnits, greaterThan(totalLost * 3));
    expect(result.ordersPlaced, greaterThan(200));
    expect(result.loanTaken, isTrue);
    expect(result.depositEvents, greaterThanOrEqualTo(6));
    expect(s.economy.cpiIndexMicros, greaterThan(1000000));
    expect(MarketMath.monthlyRent(s, content), greaterThan(content.balance.monthlyRentKurus));
    expect(MarketMath.marketSalary(s, content), greaterThan(content.balance.employeeBaseSalaryKurus));
    expect(s.finance.loans, hasLength(1), reason: '45. günde alınan 12 taksitlik kredi 365. günde hâlâ 2 taksitlik bakiyeye sahiptir');
    expect(s.finance.loans.single.lateCount, 0);
    expect(s.finance.loans.single.remainingInstallments, 2);
    expect(s.finance.deposits.length, lessThanOrEqualTo(1));
    expect(s.inbox.length, lessThanOrEqualTo(content.balance.maxInbox));
    expect(s.lastReport!.avgSatisfaction, greaterThanOrEqualTo(60));
    expect(s.lastReport!.companyValueKurus, greaterThan(LedgerMath.netAssets(s)));
  }, timeout: const Timeout(Duration(minutes: 3)));
}
