/// OpenStreetMap binalarının oyun içi fiyat hesabı (deterministik, saf Dart).
///
/// Haritadaki her bina seçilebilir ve satın alınabilir; fiyat alan (m²) ve
/// bina türüne göre hesaplanır. Değerler kuruş cinsindendir.
abstract final class OsmBuildingMath {
  /// Konut türü binalarda metrekare başına taban fiyat (kuruş).
  static const int basePricePerM2Kurus = 6500;

  static int priceKurus({required int areaM2, required String kind}) {
    if (areaM2 <= 0) return 0;
    final raw = areaM2 * basePricePerM2Kurus * _multiplierBps(kind) ~/ 10000;
    // 1.000 kuruşa (10 TL) yuvarlanır.
    return ((raw + 500) ~/ 1000) * 1000;
  }

  static int _multiplierBps(String kind) {
    switch (kind) {
      case 'commercial':
      case 'retail':
      case 'office':
      case 'hotel':
      case 'shop':
      case 'mall':
        return 13500;
      case 'industrial':
      case 'warehouse':
      case 'transportation':
      case 'train_station':
      case 'hangar':
      case 'parking':
        return 8500;
      case 'school':
      case 'university':
      case 'college':
      case 'kindergarten':
      case 'hospital':
      case 'clinic':
      case 'mosque':
      case 'church':
      case 'synagogue':
      case 'public':
      case 'government':
      case 'dormitory':
      case 'civic':
      case 'fire_station':
      case 'police':
      case 'library':
      case 'museum':
      case 'theatre':
      case 'cinema':
        return 7000;
      case 'construction':
      case 'roof':
      case 'carport':
      case 'shed':
      case 'abandoned':
      case 'kiosk':
        return 5000;
      default:
        return 10000;
    }
  }
}
