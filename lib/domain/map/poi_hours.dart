/// POI türlerine göre açık/kapalı saatleri (deterministik).
/// [weekDay] 0 = Pazartesi ... 6 = Pazar; [minuteOfDay] 0–1439.
abstract final class PoiHours {
  static bool isOpen({
    required String category,
    required int weekDay,
    required int minuteOfDay,
  }) {
    bool between(int start, int end) => minuteOfDay >= start && minuteOfDay < end;
    switch (category) {
      case 'bank':
        if (weekDay <= 4) return between(9 * 60, 17 * 60);
        if (weekDay == 5) return between(9 * 60, 13 * 60);
        return false;
      case 'market':
      case 'shop':
      case 'avm':
        return between(8 * 60, 22 * 60);
      case 'food':
        return between(8 * 60, 23 * 60);
      case 'pharmacy':
        return between(8 * 60, 20 * 60);
      case 'industry':
        return weekDay <= 5 && between(8 * 60, 18 * 60);
      case 'metro':
      case 'bus':
      case 'ferry':
        return between(6 * 60, 24 * 60);
      case 'fuel':
      case 'taxi':
      case 'park':
        return true;
      default:
        return between(9 * 60, 21 * 60);
    }
  }

  static String hoursLabel(String category) {
    switch (category) {
      case 'bank':
        return 'Pzt–Cum 09:00–17:00 · Cmt 09:00–13:00';
      case 'market':
      case 'shop':
      case 'avm':
        return 'Her gün 08:00–22:00';
      case 'food':
        return 'Her gün 08:00–23:00';
      case 'pharmacy':
        return 'Her gün 08:00–20:00';
      case 'industry':
        return 'Pzt–Cmt 08:00–18:00';
      case 'metro':
      case 'bus':
      case 'ferry':
        return 'Her gün 06:00–24:00';
      case 'fuel':
      case 'taxi':
        return '24 saat açık';
      case 'park':
        return 'Her zaman açık';
      default:
        return 'Her gün 09:00–21:00';
    }
  }
}
