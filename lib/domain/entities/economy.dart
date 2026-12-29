class EconomyState {
  EconomyState({
    required this.cpiIndexMicros,
    required this.monthlyInflationBps,
    required this.policyRateBps,
    required this.consumerConfidence,
    required this.unemploymentBps,
    required this.gdpGrowthBps,
    required this.fxMicros,
    required this.supplierCostIndexMicros,
    required this.wageIndexMicros,
    required this.demandIndexMicros,
  });

  /// Tüketici fiyat endeksi; 1.000.000 = 1.00.
  int cpiIndexMicros;
  int monthlyInflationBps;
  int policyRateBps;
  int consumerConfidence;
  int unemploymentBps;
  int gdpGrowthBps;
  int fxMicros;
  int supplierCostIndexMicros;
  int wageIndexMicros;
  int demandIndexMicros;

  Map<String, dynamic> toJson() => {
        'cpiIndexMicros': cpiIndexMicros,
        'monthlyInflationBps': monthlyInflationBps,
        'policyRateBps': policyRateBps,
        'consumerConfidence': consumerConfidence,
        'unemploymentBps': unemploymentBps,
        'gdpGrowthBps': gdpGrowthBps,
        'fxMicros': fxMicros,
        'supplierCostIndexMicros': supplierCostIndexMicros,
        'wageIndexMicros': wageIndexMicros,
        'demandIndexMicros': demandIndexMicros,
      };

  factory EconomyState.fromJson(Map<String, dynamic> j) {
    int i(String k) => (j[k] as num).round();
    return EconomyState(
      cpiIndexMicros: i('cpiIndexMicros'),
      monthlyInflationBps: i('monthlyInflationBps'),
      policyRateBps: i('policyRateBps'),
      consumerConfidence: i('consumerConfidence'),
      unemploymentBps: i('unemploymentBps'),
      gdpGrowthBps: i('gdpGrowthBps'),
      fxMicros: i('fxMicros'),
      supplierCostIndexMicros: i('supplierCostIndexMicros'),
      wageIndexMicros: i('wageIndexMicros'),
      demandIndexMicros: i('demandIndexMicros'),
    );
  }
}

class MarketState {
  MarketState({required this.competitorPriceIndexMicros});

  /// Rakiplerin referans fiyat düzeyi (1.000.000 = 1.00). CPI ile çarpılarak kullanılır.
  int competitorPriceIndexMicros;

  Map<String, dynamic> toJson() => {'competitorPriceIndexMicros': competitorPriceIndexMicros};

  factory MarketState.fromJson(Map<String, dynamic> j) =>
      MarketState(competitorPriceIndexMicros: (j['competitorPriceIndexMicros'] as num).round());
}
