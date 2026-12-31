import 'dart:math' as math;

/// Harita mesafe, süre ve ulaşım ücreti hesapları (deterministik).
class TravelQuote {
  const TravelQuote({
    required this.mode,
    required this.minutes,
    required this.costKurus,
    required this.distanceKm,
    this.transfers = 0,
    this.waitMinutes = 0,
  });

  final String mode;

  /// Toplam süre (dakika): bekleme, yol ve aktarma dahil.
  final int minutes;

  /// İstanbulkart ile ücret (transit) veya taksi ücreti.
  final int costKurus;
  final double distanceKm;

  /// Toplu taşımada aktarma sayısı.
  final int transfers;

  /// Taksi geliş bekleme süresi (dakika).
  final int waitMinutes;

  /// Seçilen ödeme yöntemine göre ücret.
  int costForPayment(String paymentMethod) {
    if (mode == 'transit' && paymentMethod == 'abonman') return 0;
    if (mode == 'transit' && paymentMethod == 'cash') {
      return MapTravelMath.transitSingleFareKurus * (1 + transfers);
    }
    return costKurus;
  }
}

abstract final class MapTravelMath {
  static const int transitFareKurus = 2700;
  static const int transitTransferFareKurus = 1200;
  static const int transitSingleFareKurus = 4000;
  static const int abonmanPriceKurus = 120000;
  static const int abonmanDays = 30;
  /// Yürüme hızı (km/sa): araçlardan belirgin biçimde yavaştır.
  static const double walkSpeedKmh = 2.0;
  static const int taxiOpeningKurus = 8000;
  static const int taxiPerKmKurus = 3500;
  static const int taxiWaitMinutes = 4;
  static const int transitTransferPenaltyMinutes = 6;
  static const double transitTransferDistanceKm = 10;

  static double distanceKm(double lat1, double lon1, double lat2, double lon2) {
    final mid = ((lat1 + lat2) / 2) * math.pi / 180;
    final dy = (lat2 - lat1) * 111.0;
    final dx = (lon2 - lon1) * 111.0 * math.cos(mid);
    return math.sqrt(dx * dx + dy * dy);
  }

  /// Toplu taşıma aktarma sayısı: 10 km üstü 1, 25 km üstü 2 aktarma.
  static int transfersFor(double km) {
    if (km > 25) return 2;
    if (km > transitTransferDistanceKm) return 1;
    return 0;
  }

  static TravelQuote quote(String mode, double lat1, double lon1, double lat2, double lon2) {
    final km = distanceKm(lat1, lon1, lat2, lon2);
    switch (mode) {
      case 'transit':
        final transfers = transfersFor(km);
        return TravelQuote(
          mode: mode,
          minutes: math.max(8, (km / 20 * 60).round() + 8 + transfers * transitTransferPenaltyMinutes),
          costKurus: transitFareKurus + transfers * transitTransferFareKurus,
          distanceKm: km,
          transfers: transfers,
        );
      case 'taxi':
        return TravelQuote(
          mode: mode,
          minutes: math.max(5, taxiWaitMinutes + (km / 30 * 60).round() + 3),
          costKurus: taxiOpeningKurus + (km * taxiPerKmKurus).round(),
          distanceKm: km,
          waitMinutes: taxiWaitMinutes,
        );
      default:
        return TravelQuote(
          mode: 'walk',
          minutes: math.max(4, (km / walkSpeedKmh * 60).round()),
          costKurus: 0,
          distanceKm: km,
        );
    }
  }
}
