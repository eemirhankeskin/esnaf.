import 'dart:math' as math;

/// Harita mesafe, süre ve ulaşım ücreti hesapları (deterministik).
class TravelQuote {
  const TravelQuote({required this.mode, required this.minutes, required this.costKurus, required this.distanceKm});
  final String mode;
  final int minutes;
  final int costKurus;
  final double distanceKm;
}

abstract final class MapTravelMath {
  static const int transitFareKurus = 2700;
  static const int taxiOpeningKurus = 8000;
  static const int taxiPerKmKurus = 3500;

  static double distanceKm(double lat1, double lon1, double lat2, double lon2) {
    final mid = ((lat1 + lat2) / 2) * math.pi / 180;
    final dy = (lat2 - lat1) * 111.0;
    final dx = (lon2 - lon1) * 111.0 * math.cos(mid);
    return math.sqrt(dx * dx + dy * dy);
  }

  static TravelQuote quote(String mode, double lat1, double lon1, double lat2, double lon2) {
    final km = distanceKm(lat1, lon1, lat2, lon2);
    switch (mode) {
      case 'transit':
        return TravelQuote(
          mode: mode,
          minutes: math.max(8, (km / 20 * 60).round() + 8),
          costKurus: transitFareKurus,
          distanceKm: km,
        );
      case 'taxi':
        return TravelQuote(
          mode: mode,
          minutes: math.max(5, (km / 30 * 60).round() + 3),
          costKurus: taxiOpeningKurus + (km * taxiPerKmKurus).round(),
          distanceKm: km,
        );
      default:
        return TravelQuote(
          mode: 'walk',
          minutes: math.max(2, (km / 5 * 60).round()),
          costKurus: 0,
          distanceKm: km,
        );
    }
  }
}
