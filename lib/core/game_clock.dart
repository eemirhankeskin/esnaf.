/// Oyun takvimi. Gün 1 başlangıç tarihidir; 0 "henüz gün işlenmedi" demektir.
class GameClock {
  const GameClock({required this.startYear, required this.startMonth, required this.startDay});

  final int startYear;
  final int startMonth;
  final int startDay;

  static const monthNames = [
    'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
    'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
  ];
  static const weekdayNames = [
    'Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar',
  ];
  static const weekdayShort = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];

  DateTime _startUtc() => DateTime.utc(startYear, startMonth, startDay);

  /// 1 tabanlı oyun gününün takvim tarihi.
  DateTime dateForDayNumber(int dayNumber) {
    final safe = dayNumber < 1 ? 1 : dayNumber;
    return _startUtc().add(Duration(days: safe - 1));
  }

  /// Henüz işlenmemiş sıradaki günün tarihi (state.day işlenmiş gün sayısıdır).
  DateTime dateForUpcoming(int processedDays) => _startUtc().add(Duration(days: processedDays));

  int weekdayIndex(DateTime date) => date.weekday - 1;

  int daysInMonth(DateTime date) => DateTime.utc(date.year, date.month + 1, 0).day;

  String longDate(DateTime date) => '${date.day} ${monthNames[date.month - 1]} ${date.year}';

  String shortDate(DateTime date) => '${date.day} ${monthNames[date.month - 1]}';

  String dayWithWeekday(DateTime date) => '${weekdayNames[date.weekday - 1]}, ${date.day} ${monthNames[date.month - 1]}';

  String monthLabel(DateTime date) => '${monthNames[date.month - 1]} ${date.year}';

  /// 1 tabanlı oyun gününün kısa tarihi (ör. "7 Ocak").
  String shortDateForDayNumber(int dayNumber) => shortDate(dateForDayNumber(dayNumber));

  /// 1 tabanlı oyun gününün uzun tarihi (ör. "7 Ocak 2026").
  String longDateForDayNumber(int dayNumber) => longDate(dateForDayNumber(dayNumber));

  /// Henüz işlenmemiş sıradaki günün kısa tarihi (state.day işlenmiş gün sayısıdır).
  String upcomingShortDate(int processedDays) => shortDate(dateForUpcoming(processedDays));

  /// Gün numarasına (1 tabanlı) göre haftalık rapor dönemi: 1-7, 8-14...
  static int weekNumber(int dayNumber) => ((dayNumber - 1) ~/ 7) + 1;

  static String weekRangeLabel(int weekNumber) {
    final first = (weekNumber - 1) * 7 + 1;
    return 'Gün $first–${first + 6}';
  }

  /// Gün içi zaman bloklarına (4 blok = 09:00 → 21:00) karşılık gelen
  /// deterministik oyun saati. Harcanan her blok 3 saat ilerletir.
  static const List<String> _slotTimes = ['09:00', '12:00', '15:00', '18:00', '21:00'];

  /// Yeni günün başlangıç saati (09:00) saniye/dakika cinsinden.
  static const int dayStartMinutes = 9 * 60;
  static const int dayStartSeconds = 9 * 3600;

  static const int secondsPerMinute = 60;
  static const int secondsPerHour = 3600;
  static const int minutesPerDay = 24 * 60;

  /// Dakika cinsinden gün içi saati "SS:DD" biçimine çevirir (0–1439).
  static String formatMinuteOfDay(int minuteOfDay) {
    final safe = minuteOfDay % minutesPerDay;
    final hour = safe ~/ 60;
    final minute = safe % 60;
    return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  /// Saniye cinsinden gün içi saati "SS:DD" biçimine çevirir.
  static String formatSecondOfDay(int secondOfDay) {
    final safe = secondOfDay.clamp(0, 24 * 3600 - 1);
    final hour = safe ~/ secondsPerHour;
    final minute = (safe % secondsPerHour) ~/ secondsPerMinute;
    return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  /// Kalan zaman bloğu sayısına karşılık gelen saat (saniye).
  static int secondsForSlots(int timeSlotsLeft) {
    final used = (4 - timeSlotsLeft).clamp(0, 4);
    return dayStartSeconds + used * 3 * secondsPerHour;
  }

  /// Verilen saate göre gün içinde kalan zaman bloğu sayısı.
  /// 09:00–12:00 arası 4, 12:00–15:00 arası 3 ... 21:00 sonrası 0.
  static int slotsForSeconds(int secondOfDay) {
    var slots = 4;
    for (var used = 1; used <= 4; used++) {
      if (secondOfDay >= dayStartSeconds + used * 3 * secondsPerHour) slots = 4 - used;
    }
    return slots;
  }

  String timeLabelForSeconds(int secondOfDay) => formatSecondOfDay(secondOfDay);

  String timeLabelForSlots(int timeSlotsLeft) {
    final used = (4 - timeSlotsLeft).clamp(0, 4);
    return _slotTimes[used];
  }
}
