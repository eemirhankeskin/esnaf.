int _i(Map<String, dynamic> j, String k, [int fallback = 0]) => (j[k] as num?)?.round() ?? fallback;

/// Borsa uygulamasındaki bir hisse pozisyonu (adet + toplam maliyet).
class StockHolding {
  StockHolding({required this.symbol, required this.quantity, required this.totalCostKurus});

  final String symbol;
  int quantity;
  int totalCostKurus;

  int get averageCostKurus => quantity <= 0 ? 0 : (totalCostKurus / quantity).round();

  Map<String, dynamic> toJson() => {
        'symbol': symbol,
        'quantity': quantity,
        'totalCostKurus': totalCostKurus,
      };

  factory StockHolding.fromJson(Map<String, dynamic> j) => StockHolding(
        symbol: j['symbol'] as String,
        quantity: _i(j, 'quantity'),
        totalCostKurus: _i(j, 'totalCostKurus'),
      );
}

/// Oyuncunun hisse senedi portföyü.
class PortfolioState {
  PortfolioState({Map<String, StockHolding>? holdings}) : holdings = holdings ?? {};

  factory PortfolioState.empty() => PortfolioState();

  final Map<String, StockHolding> holdings;

  bool get isEmpty => holdings.values.every((h) => h.quantity <= 0);

  Map<String, dynamic> toJson() => {
        'holdings': {for (final e in holdings.entries) e.key: e.value.toJson()},
      };

  factory PortfolioState.fromJson(Map<String, dynamic>? j) {
    if (j == null) return PortfolioState.empty();
    final raw = (j['holdings'] as Map?) ?? const {};
    return PortfolioState(
      holdings: raw.map(
        (k, v) => MapEntry(k as String, StockHolding.fromJson(Map<String, dynamic>.from(v as Map))),
      ),
    );
  }
}
