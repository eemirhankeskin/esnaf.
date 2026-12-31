import '../../core/game_clock.dart';

/// Dakika cinsinden süreyi "3 saat 34 dakika" biçiminde yazar.
String formatGameMinutes(int totalMinutes) {
  if (totalMinutes <= 0) return '0 dakika';
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours == 0) return '$minutes dakika';
  if (minutes == 0) return '$hours saat';
  return '$hours saat $minutes dakika';
}

/// Sürekli oyun zamanı. Gün dönümü 00:00'dır; [absoluteGameMinutes] oyun
/// başlangıcından (1. gün 00:00) itibaren toplam oyun dakikasıdır.
class GameTimeState {
  GameTimeState({
    this.absoluteGameMinutes = GameClock.dayStartMinutes,
    this.lastRealSyncMillis = 0,
    this.timeMode = normalMode,
    this.activeActionId,
    this.actionLabel,
    this.actionRemainingGameSeconds = 0,
  });

  factory GameTimeState.initial() => GameTimeState();

  static const String normalMode = 'normal';
  static const String actionMode = 'action';
  static const String sleepMode = 'sleep';

  static const int minutesPerDay = GameClock.minutesPerDay;

  /// 1. gün 00:00'dan itibaren toplam oyun dakikası (başlangıç: 09:00 = 540).
  int absoluteGameMinutes;

  /// En son gerçek zaman senkronunun duvar saati damgası (uygulama katmanı yazar).
  int lastRealSyncMillis;

  /// `normal` | `action` | `sleep`
  String timeMode;

  /// Sürüyorsa eylem kimliği (örn. `travel:taxi:b_kadikoy_02`).
  String? activeActionId;

  /// Eylem sırasında gösterilen etiket (örn. "Taksiyle yolda").
  String? actionLabel;

  /// Aktif eylemin kalan süresi (oyun saniyesi).
  int actionRemainingGameSeconds;

  bool get isAction => timeMode != normalMode && activeActionId != null;

  /// 0 tabanlı gün indeksi (0 = 1. gün).
  int get dayIndex => absoluteGameMinutes ~/ minutesPerDay;

  /// Gün içi dakika (0–1439).
  int get minuteOfDay => absoluteGameMinutes % minutesPerDay;

  /// Gün içi saniye (0–86340); eski saat alanlarıyla uyumluluk için.
  int get secondOfDay => minuteOfDay * 60;

  /// "SS:DD" biçiminde saat.
  String get label => GameClock.formatMinuteOfDay(minuteOfDay);

  int get remainingActionMinutes => (actionRemainingGameSeconds + 59) ~/ 60;

  /// Kalan eylem süresinin okunaklı etiketi (ör. "3 saat 34 dakika").
  String get remainingActionLabel => formatGameMinutes(remainingActionMinutes);

  void advanceMinutes(int minutes) {
    if (minutes <= 0) return;
    absoluteGameMinutes += minutes;
  }

  /// Süreli bir eylem başlatır (uyku için [mode] = [sleepMode]).
  void beginAction({
    required String id,
    required String label,
    required int durationGameSeconds,
    String mode = actionMode,
  }) {
    timeMode = mode;
    activeActionId = id;
    actionLabel = label;
    actionRemainingGameSeconds = durationGameSeconds < 1 ? 1 : durationGameSeconds;
  }

  /// Aktif eylemi bitirir ve normal 1× akışa döner.
  void endAction() {
    timeMode = normalMode;
    activeActionId = null;
    actionLabel = null;
    actionRemainingGameSeconds = 0;
  }

  Map<String, dynamic> toJson() => {
        'absoluteGameMinutes': absoluteGameMinutes,
        'lastRealSyncMillis': lastRealSyncMillis,
        'timeMode': timeMode,
        'activeActionId': activeActionId,
        'actionLabel': actionLabel,
        'actionRemainingGameSeconds': actionRemainingGameSeconds,
      };

  factory GameTimeState.fromJson(Map<String, dynamic>? j, {int? legacySecondOfDay, int legacyDay = 0}) {
    if (j == null) {
      final base = legacyDay * minutesPerDay + ((legacySecondOfDay ?? 9 * 3600) ~/ 60);
      return GameTimeState(absoluteGameMinutes: base < 0 ? GameClock.dayStartMinutes : base);
    }
    final mode = j['timeMode'] as String? ?? normalMode;
    final actionId = j['activeActionId'] as String?;
    final raw = {
      GameTimeState.normalMode,
      GameTimeState.actionMode,
      GameTimeState.sleepMode,
    }.contains(mode)
        ? mode
        : normalMode;
    final validMode = raw == normalMode ? normalMode : (actionId == null ? normalMode : raw);
    return GameTimeState(
      absoluteGameMinutes: (j['absoluteGameMinutes'] as num?)?.round() ?? GameClock.dayStartMinutes,
      lastRealSyncMillis: (j['lastRealSyncMillis'] as num?)?.round() ?? 0,
      timeMode: validMode,
      activeActionId: validMode == normalMode ? null : actionId,
      actionLabel: j['actionLabel'] as String?,
      actionRemainingGameSeconds: (j['actionRemainingGameSeconds'] as num?)?.round() ?? 0,
    );
  }
}
