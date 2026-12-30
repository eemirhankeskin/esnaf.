import 'dart:math' as math;

import '../content/content_models.dart';
import '../entities/game_state.dart';
import '../realestate/contract_math.dart';

abstract final class MarketMath {
  /// Ürünün piyasa referans fiyatı: taban fiyat × enflasyon × rakip fiyat düzeyi.
  static int referencePrice(GameState state, ProductDef product) {
    final cpi = state.economy.cpiIndexMicros / 1000000;
    final comp = state.market.competitorPriceIndexMicros / 1000000;
    return math.max(1, (product.baseRetailKurus * cpi * comp).round());
  }

  /// Tedarikçi teklifinin güncel birim fiyatı: maliyet endeksi + günlük
  /// deterministik piyasa dalgalanması (±0,6%) ile değişkenlik gösterir.
  static int offerPrice(GameState state, SupplierOfferDef offer) {
    final index = state.economy.supplierCostIndexMicros / 1000000;
    final waveBps = (_hash('${offer.id}:${state.day}') % 121) - 60;
    return math.max(1, (offer.baseUnitPriceKurus * index * (10000 + waveBps) / 10000).round());
  }

  static int _hash(String input) {
    var h = 0;
    for (final c in input.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return h;
  }

  static int monthlyRent(GameState state, GameContent content) {
    // Satın alınan dükkânda kira işlemez.
    if (state.store.owned) return 0;
    final lease = state.contracts.activeLease;
    if (lease != null) {
      return ContractMath.effectiveMonthlyRent(lease.monthlyRentKurus, state.economy.cpiIndexMicros);
    }
    // Aktif sözleşmesi olmayan eski kayıtlar için piyasa kirası.
    final location = content.location(state.store.locationId);
    final cpi = state.economy.cpiIndexMicros / 1000000;
    return (content.balance.monthlyRentKurus * location.rentMultiplierBps / 10000 * cpi).round();
  }

  /// Kira sözleşmesi kiracıya bakım sorumluluğu yüklediyse günlük bakım gideri.
  static int dailyMaintenance(GameState state, int daysInMonth) {
    final lease = state.contracts.activeLease;
    if (lease == null || state.store.owned) return 0;
    final monthly = ContractMath.monthlyMaintenanceKurus(
      monthlyRentKurus: lease.monthlyRentKurus,
      cpiIndexMicros: state.economy.cpiIndexMicros,
      maintenanceResponsible: lease.maintenanceResponsible,
    );
    return daysInMonth <= 0 ? 0 : (monthly / daysInMonth).round();
  }

  static int dailyRent(GameState state, GameContent content, int daysInMonth) {
    final monthly = monthlyRent(state, content);
    return (monthly / daysInMonth).round();
  }

  /// Piyasadaki güncel aylık maaş düzeyi (enflasyonla endeksli).
  static int marketSalary(GameState state, GameContent content) {
    final index = state.economy.wageIndexMicros / 1000000;
    return (content.balance.employeeBaseSalaryKurus * index).round();
  }

  /// Çalışanların ziyaretçi trafiğine göre hizmet kapasitesi.
  static double staffCoverage(GameState state, GameContent content, int visitors) {
    if (state.employees.isEmpty) return 0;
    double effective = 0;
    for (final e in state.employees) {
      final skillFactor = 0.65 + (e.skill / 100) * 0.35;
      final moodFactor = 0.75 + (e.satisfaction / 200);
      effective += skillFactor * moodFactor;
    }
    final required = math.max(0.1, visitors / content.balance.staffCapacityVisitors);
    return (effective / required).clamp(0.0, 1.3);
  }

  static int priceIndexBps(GameState state, GameContent content) {
    if (content.products.isEmpty) return 10000;
    double sum = 0;
    for (final p in content.products) {
      final ps = state.products[p.id]!;
      final ref = referencePrice(state, p);
      sum += ps.priceKurus / ref;
    }
    return ((sum / content.products.length) * 10000).round();
  }
}
