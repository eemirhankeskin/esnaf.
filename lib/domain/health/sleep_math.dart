/// Uyku süresi ve iş verimliliği hesabı (deterministik, saf Dart).
abstract final class SleepMath {
  /// Tam verim için gereken uyku (dakika): 7 saat.
  static const int fullSleepMinutes = 420;

  /// Çok az uykuda bile verim en fazla bu kadar düşer (baz puan).
  static const int minEfficiencyBps = 4000;

  /// [lastSleepMinutes] süresine göre iş verimliliği (baz puan; 10000 = %100).
  static int efficiencyBpsFor(int lastSleepMinutes) {
    if (lastSleepMinutes >= fullSleepMinutes) return 10000;
    final safe = lastSleepMinutes < 0 ? 0 : lastSleepMinutes;
    return ((safe * 10000) ~/ fullSleepMinutes).clamp(minEfficiencyBps, 10000);
  }

  static bool isRested(int lastSleepMinutes) => lastSleepMinutes >= fullSleepMinutes;

  static String durationLabel(int minutes) {
    final safe = minutes < 0 ? 0 : minutes;
    final hours = safe ~/ 60;
    final mins = safe % 60;
    if (hours <= 0) return '$mins dk';
    return '$hours sa $mins dk';
  }
}
