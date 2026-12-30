import 'dart:math' as math;

import '../content/content_models.dart';
import '../entities/game_state.dart';
import '../entities/investments.dart';

/// Borsa uygulamasındaki hisse fiyatları: taban fiyat; ekonomi göstergeleri
/// (tüketici güveni, büyüme) ve günlük deterministik dalgalanma (±%3) ile değişir.
abstract final class StockMath {
  static int price(GameState state, StockDef stock) => _priceAt(state, stock, state.day);

  static int previousPrice(GameState state, StockDef stock) => _priceAt(state, stock, math.max(0, state.day - 1));

  /// Günlük değişim (baz puan); pozitifse yükseliş.
  static int dailyChangeBps(GameState state, StockDef stock) {
    final prev = previousPrice(state, stock);
    if (prev <= 0) return 0;
    return ((price(state, stock) - prev) * 10000 / prev).round();
  }

  static int _priceAt(GameState state, StockDef stock, int day) {
    final e = state.economy;
    final macro = (e.consumerConfidence - 50) / 500 + (e.gdpGrowthBps - 350) / 6000;
    final waveBps = (_hash('${stock.symbol}:${day ~/ 2}') % 601) - 300;
    final factor = (1 + macro + waveBps / 10000).clamp(0.25, 3.0);
    final raw = stock.basePriceKurus * factor;
    return math.max(1, (raw / 10).round() * 10);
  }

  static int holdingValue(GameState state, GameContent content, StockHolding holding) {
    final stock = content.stocksBySymbol[holding.symbol];
    if (stock == null) return holding.totalCostKurus;
    return price(state, stock) * holding.quantity;
  }

  static int portfolioValue(GameState state, GameContent content) {
    return state.portfolio.holdings.values.fold<int>(0, (sum, h) => sum + holdingValue(state, content, h));
  }

  static int portfolioCost(GameState state) {
    return state.portfolio.holdings.values.fold<int>(0, (sum, h) => sum + h.totalCostKurus);
  }

  static int _hash(String input) {
    var h = 0;
    for (final c in input.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return h;
  }
}
