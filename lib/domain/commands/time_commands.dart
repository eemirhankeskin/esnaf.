import '../../core/game_exception.dart';
import '../content/content_models.dart';
import '../entities/game_state.dart';
import '../entities/game_time.dart';
import 'command_outcome.dart';
import 'map_commands.dart';

/// Sürekli zaman hızı ve uyku eylemi yardımcıları. Deterministik ve yalnızca
/// verilen gerçek süreye göre oyun saniyesi hesaplar; duvar saati kullanmaz.
abstract final class TimeCommands {
  /// Hiçbir şey yapılmazken 1:1.
  static const int normalSpeed = 1;

  /// Eylem (yolculuk, uyku, vardiya, bekleme) sırasında 60×:
  /// 1 gerçek saniye = 1 oyun dakikası.
  static const int actionSpeed = 60;

  /// Sabah uyanma saati (07:00) dakika cinsinden.
  static const int wakeMinute = 7 * 60;

  static int speedForMode(String timeMode) =>
      timeMode == GameTimeState.normalMode ? normalSpeed : actionSpeed;

  /// [realElapsed] gerçek süre içinde ilerleyecek oyun saniyesi.
  static int gameSecondsFor(
    Duration realElapsed, {
    required String timeMode,
    int speedMultiplier = 1,
  }) {
    if (realElapsed <= Duration.zero) return 0;
    final multiplier = speedMultiplier < 1 ? 1 : speedMultiplier;
    return realElapsed.inMilliseconds * speedForMode(timeMode) * multiplier ~/ 1000;
  }

  /// Sabaha (07:00) kadar uyku eylemi başlatır. Gece yarısını aşarsa gün
  /// dönümü otomatik olarak çalışır.
  static CommandOutcome sleep({required GameState base}) {
    if (base.time.isAction) {
      throw const GameException('Zaten bir eylem sürüyor.');
    }
    final now = base.time.minuteOfDay;
    var durationMinutes = wakeMinute > now ? wakeMinute - now : 24 * 60 - now + wakeMinute;
    if (durationMinutes <= 0) durationMinutes = 24 * 60;
    final state = nextRevisionState(base);
    // Uyku evde geçer: sabah evden (dükkân/başlangıç konumu) uyanılır.
    state.worldMap.lat = MapCommands.storeLat;
    state.worldMap.lon = MapCommands.storeLon;
    state.worldMap.currentBuildingId = 'store';
    state.worldMap.currentPoiId = null;
    state.worldMap.activeRoute = null;
    state.social.player.lastSleepMinutes = durationMinutes;
    state.time.beginAction(
      id: 'sleep',
      label: 'Uyuyorsun',
      durationGameSeconds: durationMinutes * 60,
      mode: GameTimeState.sleepMode,
    );
    return CommandOutcome(
      state: state,
      journal: const [],
      message: 'Eve dönüp uyumaya başladın; 07:00’da uyanacaksın.',
    );
  }

  /// Uyku eylemini anında tamamlar (uyandırma / atlama).
  static CommandOutcome wakeUp({required GameState base, required GameContent content}) {
    final state = nextRevisionState(base);
    state.time.endAction();
    return CommandOutcome(state: state, journal: const [], message: 'Uyandın.');
  }
}
