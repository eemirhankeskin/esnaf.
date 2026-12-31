import 'dart:math' as math;

import '../../core/game_random.dart';
import '../content/content_models.dart';
import '../entities/banking.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/bank_math.dart';
import '../finance/ledger.dart';
import 'market_math.dart';

class SalesDayResult {
  int visitors = 0;
  int buyers = 0;
  int unitsSold = 0;
  int unitsLost = 0;
  int stockoutProducts = 0;
  List<ProductSaleStat> topProducts = [];
}

class _SegmentAllocation {
  _SegmentAllocation({required this.expectedUnits, required this.qualityWeighted});
  final double expectedUnits;
  final double qualityWeighted;
}

class _ProductSale {
  _ProductSale({required this.units, required this.revenueKurus, required this.cogsKurus});
  final int units;
  final int revenueKurus;
  final int cogsKurus;
}

/// Müşteri trafiği, segment seçimi, satış, memnuniyet ve sadakat motoru.
abstract final class SalesEngine {
  static SalesDayResult run({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required DateTime date,
    required GameRandom rng,
    required LedgerWriter ledger,
  }) {
    final b = content.balance;
    final result = SalesDayResult();
    final location = content.location(state.store.locationId);
    final products = content.products;
    final priceIndex = MarketMath.priceIndexBps(state, content) / 10000.0;

    final preStock = {for (final p in products) p.id: state.products[p.id]!.stockUnits};
    final inStockCount = products.where((p) => preStock[p.id]! > 0).length;
    final variety = products.isEmpty ? 0.0 : inStockCount / products.length;
    final posBank = state.banking.posBankId == null ? null : content.banksById[state.banking.posBankId];
    final posActive = posBank != null;

    final isWeekend = date.weekday >= DateTime.saturday;
    double traffic = location.baseTraffic *
        ((isWeekend ? b.weekendTrafficBps : b.weekdayTrafficBps) / 10000.0);
    traffic *= 0.80 + state.company.reputation / 100.0 * 0.45;
    traffic *= 0.82 + state.customers.averageSatisfaction / 100.0 * 0.36;
    traffic *= 0.88 + state.economy.consumerConfidence / 100.0 * 0.20;
    traffic *= state.economy.demandIndexMicros / 1000000.0;
    traffic *= rng.factor(0.06);
    final totalVisitors = math.max(0, traffic.round());

    final coverage = MarketMath.staffCoverage(state, content, totalVisitors).clamp(0.0, 1.05).toDouble();

    final categoryAppeal = <String, int>{};
    for (final p in products) {
      categoryAppeal[p.categoryId] = (categoryAppeal[p.categoryId] ?? 0) + p.appealBps;
    }

    final expectedUnits = <String, double>{for (final p in products) p.id: 0};
    final segmentAllocations = <String, _SegmentAllocation>{};
    final buyersBySegment = <String, int>{};
    var totalSegVisitors = 0;
    var totalBuyers = 0;

    for (final seg in content.segments) {
      final metric = state.customers.segments[seg.id];
      if (metric == null) continue;

      final segVisitors = (totalVisitors *
              seg.shareBps /
              10000.0 *
              (0.90 + metric.loyalty / 100.0 * 0.17))
          .round();
      totalSegVisitors += segVisitors;

      final priceSens = seg.priceSensitivityBps / 10000.0;
      double conversion = seg.baseConversionBps / 10000.0;
      conversion *= 0.88 + metric.loyalty / 100.0 * 0.22;
      conversion *= 0.92 + metric.satisfaction / 100.0 * 0.14;
      conversion *= math.exp(-priceSens * 0.12 * (priceIndex - 1));
      conversion *= 0.72 + 0.28 * coverage;
      conversion *= 0.70 + 0.30 * variety;
      conversion *= 0.90 + 0.10 * (state.company.reputation / 50.0).clamp(0.7, 1.3);
      // POS varsa kartlı ödeme kolaylığı segmentin kart kullanım oranına göre dönüşümü artırır.
      if (posActive) {
        conversion *= 1 + (b.posCardBoostBps / 10000.0) * (seg.cardShareBps / 10000.0);
      }
      conversion = conversion.clamp(0.18, 0.94).toDouble();

      final buyers = (segVisitors * conversion).round();
      totalBuyers += buyers;
      buyersBySegment[seg.id] = buyers;
      final basket = seg.basketUnitsMicros / 1000000.0 * (0.92 + metric.satisfaction / 100.0 * 0.12);
      final unitsBudget = buyers * basket;

      final raw = <String, double>{};
      var totalWeight = 0.0;
      for (final p in products) {
        final ps = state.products[p.id]!;
        final ref = MarketMath.referencePrice(state, p);
        final priceRatio = ps.priceKurus / ref - 1.0;
        final qualityPart = (p.quality - 55) / 50.0;
        final brand = p.brandId == null ? null : content.brandsById[p.brandId];
        final reputationPart = (state.company.reputation - 50) / 50.0;
        final brandPart = brand == null
            ? reputationPart
            : 0.7 * ((brand.strength - 50) / 50.0) + 0.3 * reputationPart;
        final utility = -priceSens * priceRatio +
            (seg.qualitySensitivityBps / 10000.0) * qualityPart +
            (seg.brandSensitivityBps / 10000.0) * brandPart +
            (seg.loyaltyWeightBps / 10000.0) * (metric.loyalty / 100.0 * 0.6);
        final season = content.seasonFor(p)[date.month - 1] / 1000000.0;
        final appealShare = p.appealBps / math.max(1, categoryAppeal[p.categoryId]!);
        final categoryWeight = (seg.categoryWeightsBps[p.categoryId] ?? 0) / 10000.0;
        final weight = categoryWeight * appealShare * season * math.exp(utility.clamp(-5.0, 5.0));
        raw[p.id] = weight;
        totalWeight += weight;
      }

      if (unitsBudget <= 0 || totalWeight <= 0) {
        segmentAllocations[seg.id] = _SegmentAllocation(expectedUnits: 0, qualityWeighted: 0);
        continue;
      }

      var qualityWeighted = 0.0;
      var segUnits = 0.0;
      for (final p in products) {
        final units = unitsBudget * raw[p.id]! / totalWeight;
        expectedUnits[p.id] = expectedUnits[p.id]! + units;
        qualityWeighted += units * p.quality;
        segUnits += units;
      }
      segmentAllocations[seg.id] = _SegmentAllocation(expectedUnits: segUnits, qualityWeighted: qualityWeighted);
    }

    var posCardShareBps = 0;
    if (posActive && totalBuyers > 0) {
      var weighted = 0;
      var denominator = 0;
      for (final seg in content.segments) {
        final buyers = buyersBySegment[seg.id] ?? 0;
        weighted += seg.cardShareBps * buyers;
        denominator += buyers;
      }
      if (denominator > 0) posCardShareBps = (weighted / denominator).round();
    }
    final posCommissionBps = posBank != null ? BankMath.posCommissionBps(state, posBank) : 0;
    var cardGrossTotal = 0;
    var cardCommissionTotal = 0;
    var cardNetTotal = 0;

    final sales = <String, _ProductSale>{};
    for (final p in products) {
      final ps = state.products[p.id]!;
      final expected = expectedUnits[p.id] ?? 0;
      final wanted = rng.stochasticRound(expected);

      if (preStock[p.id]! <= 0) {
        if (expected >= 0.5) {
          result.unitsLost += wanted;
          result.stockoutProducts += 1;
        }
        continue;
      }
      if (wanted <= 0) continue;

      final stockBefore = ps.stockUnits;
      final costBefore = ps.totalCostKurus;
      final sold = math.min(wanted, stockBefore);
      final lost = wanted - sold;
      result.unitsLost += lost;
      if (lost > 0) result.stockoutProducts += 1;
      if (sold <= 0) continue;

      final cogs = stockBefore > 0 ? (costBefore * sold / stockBefore).round() : 0;
      final revenue = sold * ps.priceKurus;
      ps.stockUnits = stockBefore - sold;
      ps.totalCostKurus = math.max(0, costBefore - cogs);
      ps.soldTotal += sold;
      ps.lastSoldDay = targetDay;

      var cardGross = 0;
      if (posActive && posCardShareBps > 0) {
        cardGross = (revenue * posCardShareBps / 10000).round().clamp(0, revenue);
        final commission = (cardGross * posCommissionBps / 10000).round().clamp(0, cardGross);
        cardGrossTotal += cardGross;
        cardCommissionTotal += commission;
        cardNetTotal += cardGross - commission;
      }
      final cashRevenue = revenue - cardGross;
      if (cashRevenue > 0) {
        ledger.post(
          'sale',
          cardGross > 0
              ? '${p.name} satışı ($sold adet, nakit kısım)'
              : '${p.name} satışı ($sold adet)',
          (tx) {
            tx.debit(Accounts.cash, cashRevenue);
            tx.credit(Accounts.sales, cashRevenue);
          },
          relatedId: p.id,
        );
      }
      if (cogs > 0) {
        ledger.post('cogs', '${p.name} satış maliyeti', (tx) {
          tx.debit(Accounts.cogs, cogs);
          tx.credit(Accounts.inventory, cogs);
        }, relatedId: p.id);
      }

      sales[p.id] = _ProductSale(units: sold, revenueKurus: revenue, cogsKurus: cogs);
      result.unitsSold += sold;
    }

    // Kartlı satışlar: brüt satış geliri, POS komisyonu (gider) ve bankaya
    // geçecek net tahsilat alacağı ayrı kaydedilir. Net tutar, bankanın
    // ödeme politikasına göre ileride vadesiz hesaba aktarılır.
    if (posBank != null && cardGrossTotal > 0) {
      ledger.post('pos_sale', 'Kartlı satışlar (${posBank.name} POS)', (tx) {
        tx.debit(Accounts.posReceivable, cardNetTotal);
        tx.debit(Accounts.posCommission, cardCommissionTotal);
        tx.credit(Accounts.sales, cardGrossTotal);
      }, relatedId: posBank.id);
      if (cardNetTotal > 0) {
        state.banking.pendingCardSettlements.add(CardSettlement(
          id: state.allocateId('pos'),
          bankId: posBank.id,
          grossKurus: cardGrossTotal,
          commissionKurus: cardCommissionTotal,
          netKurus: cardNetTotal,
          saleDay: targetDay,
          settlementDay: targetDay + posBank.posSettlementDays,
        ));
      }
    }

    final soldSorted = sales.entries.toList()
      ..sort((a, b) {
        final byUnits = b.value.units.compareTo(a.value.units);
        return byUnits != 0 ? byUnits : b.value.revenueKurus.compareTo(a.value.revenueKurus);
      });
    result.topProducts = soldSorted.take(5).map((e) {
      return ProductSaleStat(
        productId: e.key,
        units: e.value.units,
        revenueKurus: e.value.revenueKurus,
        profitKurus: e.value.revenueKurus - e.value.cogsKurus,
      );
    }).toList();

    result.visitors = totalSegVisitors;
    result.buyers = totalBuyers;

    final fulfilledRatio = (result.unitsSold + result.unitsLost) == 0
        ? 1.0
        : (result.unitsSold / (result.unitsSold + result.unitsLost)).clamp(0.0, 1.0).toDouble();

    for (final seg in content.segments) {
      final metric = state.customers.segments[seg.id];
      if (metric == null) continue;
      final allocation = segmentAllocations[seg.id];
      final avgQuality = allocation != null && allocation.expectedUnits > 0.5
          ? allocation.qualityWeighted / allocation.expectedUnits
          : 60.0;

      final priceSens = seg.priceSensitivityBps / 10000.0;
      final priceScore = math.exp(-priceSens * 0.45 * (priceIndex - 1)).clamp(0.35, 1.10).toDouble();
      final qualityScore = (avgQuality / 80.0).clamp(0.0, 1.10).toDouble();
      final availabilityScore = fulfilledRatio;
      final serviceScore = coverage.clamp(0.0, 1.05).toDouble();
      final varietyScore = variety.clamp(0.0, 1.0).toDouble();

      final w = seg.satisfactionWeightsBps;
      final totalW = w.values.fold<int>(0, (a, b) => a + b);
      final score = totalW <= 0
          ? 0.6
          : (priceScore * (w['price'] ?? 0) +
                  qualityScore * (w['quality'] ?? 0) +
                  availabilityScore * (w['availability'] ?? 0) +
                  serviceScore * (w['service'] ?? 0) +
                  varietyScore * (w['variety'] ?? 0)) /
              totalW;
      final targetSat = (score * 100).clamp(0.0, 98.0).toDouble();
      final newSat = (metric.satisfaction + (targetSat - metric.satisfaction) * 0.10).round().clamp(5, 98);
      metric.satisfaction = newSat;
      final loyaltyTarget = (newSat * 0.80 + state.company.reputation * 0.20).clamp(5.0, 95.0);
      metric.loyalty = (metric.loyalty + (loyaltyTarget - metric.loyalty) * 0.06).round().clamp(5, 95);
    }

    final repTarget = (state.customers.averageSatisfaction * 0.85 + 8).clamp(5.0, 95.0);
    state.company.reputation = (state.company.reputation + (repTarget - state.company.reputation) * 0.03)
        .round()
        .clamp(1, 99);
    return result;
  }
}
