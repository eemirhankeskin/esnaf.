import 'dart:math' as math;

import '../../core/game_random.dart';
import '../content/content_models.dart';
import '../entities/game_state.dart';

/// Makroekonomik göstergeleri, fiyat endekslerini ve temel şokları günceller.
abstract final class EconomyEngine {
  static const List<String> shockKinds = ['inflation', 'demand', 'fx', 'supply'];

  static String? step({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required DateTime date,
    required GameRandom rng,
  }) {
    final b = content.balance;
    final e = state.economy;

    double monthlyInflation =
        e.monthlyInflationBps + 0.04 * (b.inflationTargetBps - e.monthlyInflationBps) + rng.noise(10);
    double confidence = e.consumerConfidence + rng.noise(0.7);
    double unemployment = e.unemploymentBps + 0.02 * (900 - e.unemploymentBps) + rng.noise(6);
    double gdp = e.gdpGrowthBps + 0.02 * (350 - e.gdpGrowthBps) + rng.noise(5);
    double fx = e.fxMicros * (1 + (monthlyInflation - 160) / 10000 / b.monthlyDays + rng.noise(0.0006));
    double supplierCost =
        e.supplierCostIndexMicros * (1 + monthlyInflation / 10000 / b.monthlyDays + rng.noise(0.0010));
    final dailyInflation = math.pow(1 + monthlyInflation / 10000, 1 / b.monthlyDays).toDouble() - 1;
    double cpi = e.cpiIndexMicros * (1 + dailyInflation);
    double wage = e.wageIndexMicros * (1 + monthlyInflation / 10000 / b.monthlyDays * 1.02);
    double demand = e.demandIndexMicros + rng.noise(4500);

    String? shock;
    if (targetDay >= b.shockMinDay &&
        targetDay - state.lastShockDay >= b.shockCooldownDays &&
        rng.chanceBps(b.shockDailyChanceBps)) {
      shock = shockKinds[rng.range(0, shockKinds.length)];
      state.lastShockDay = targetDay;
      switch (shock) {
        case 'inflation':
          monthlyInflation += 75;
          confidence -= 4;
          cpi *= 1.006;
          supplierCost *= 1.02;
        case 'demand':
          confidence = math.max(18, confidence - 16);
          demand *= 0.90;
        case 'fx':
          fx *= 1.08;
          supplierCost *= 1.045;
        case 'supply':
          supplierCost *= 1.065;
      }
    }

    final inflationExcess = monthlyInflation - b.inflationTargetBps;
    final confidenceTarget = (60 - inflationExcess * 0.15 - (unemployment - 900) / 300 + (gdp - 350) / 150)
        .clamp(20.0, 90.0)
        .toDouble();
    confidence = confidence + 0.06 * (confidenceTarget - confidence);
    confidence = confidence.clamp(15.0, 92.0).toDouble();

    unemployment = unemployment.clamp(450.0, 2200.0).toDouble();
    gdp = gdp.clamp(-600.0, 950.0).toDouble();
    monthlyInflation = monthlyInflation.clamp(40.0, 900.0).toDouble();

    final demandTarget = 1000000 * (0.84 + confidence / 100 * 0.28) * (1 + (gdp - 350) / 10000 * 0.5);
    demand = (demand + 0.12 * (demandTarget - demand)).clamp(650000.0, 1500000.0).toDouble();

    if (date.day == 1) {
      final rateTarget = (monthlyInflation * 10 + 800).clamp(1500.0, 6500.0).toDouble();
      e.policyRateBps = (e.policyRateBps + (rateTarget - e.policyRateBps) * 0.5).round().clamp(500, 7000);
    }

    final competitorStart = content.competitors.isEmpty
        ? b.initialCompetitorPriceIndexMicros.toDouble()
        : content.competitors.fold<int>(0, (a, c) => a + c.priceIndexMicros) / content.competitors.length;
    final competitor = (state.market.competitorPriceIndexMicros +
            0.02 * (competitorStart - state.market.competitorPriceIndexMicros) +
            rng.noise(1400))
        .clamp(820000.0, 1180000.0)
        .toDouble();

    e.monthlyInflationBps = monthlyInflation.round();
    e.consumerConfidence = confidence.round();
    e.unemploymentBps = unemployment.round();
    e.gdpGrowthBps = gdp.round();
    e.fxMicros = math.max(1, fx.round());
    e.supplierCostIndexMicros = math.max(1, supplierCost.round());
    e.cpiIndexMicros = math.max(1, cpi.round());
    e.wageIndexMicros = math.max(1, wage.round());
    e.demandIndexMicros = math.max(1, demand.round());
    state.market.competitorPriceIndexMicros = competitor.round();
    return shock;
  }
}
