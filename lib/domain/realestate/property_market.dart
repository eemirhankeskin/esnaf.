import '../content/content_models.dart';
import '../entities/game_state.dart';

/// Sahibi.com ilanlarının dinamik piyasa fiyatları: enflasyon (CPI) ve bölgeye
/// göre deterministik dönemsel dalgalanma (±%3 kira, ±%2,5 satış).
/// Oyunun ilk gününde (day == 0) ilan fiyatı JSON'daki taban değere eşittir.
abstract final class PropertyMarket {
  static int currentRent(GameState state, PropertyDef property) {
    final base = property.monthlyRentKurus;
    if (base <= 0 || state.day <= 0) return base;
    final cpi = state.economy.cpiIndexMicros / 1000000;
    final wave = _wavePercent('${property.id}:rent:${state.day ~/ 5}') / 100;
    final value = (base * cpi * (1 + wave)).round();
    return _roundTo(value, 100);
  }

  static int currentSalePrice(GameState state, PropertyDef property) {
    if (!property.isForSale) return 0;
    if (state.day <= 0) return property.salePriceKurus;
    final cpi = state.economy.cpiIndexMicros / 1000000;
    final wave = _wavePercent('${property.id}:sale:${state.day ~/ 7}') / 100;
    final value = (property.salePriceKurus * cpi * (1 + wave)).round();
    return _roundTo(value, 500);
  }

  /// İlan fiyatı taban değerden farklılaştıysa (piyasa güncellediyse) true.
  static bool rentUpdated(GameState state, PropertyDef property) =>
      state.day > 0 && currentRent(state, property) != property.monthlyRentKurus;

  /// -3..+3 arası deterministik dalgalanma yüzdesi.
  static int _wavePercent(String key) {
    var h = 0;
    for (final c in key.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return (h % 7) - 3;
  }

  static int _roundTo(int value, int step) => (value / step).round() * step;
}
