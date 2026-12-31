import 'dart:math' as math;

import '../../core/game_clock.dart';
import '../../core/game_exception.dart';
import '../../core/game_random.dart';
import '../content/content_models.dart';
import '../entities/game_state.dart';
import '../entities/game_time.dart';
import '../map/map_travel.dart';
import 'command_outcome.dart';

/// Sürekli zaman hızı ve uyku eylemi yardımcıları. Deterministik ve yalnızca
/// verilen gerçek süreye göre oyun saniyesi hesaplar; duvar saati kullanmaz.
abstract final class TimeCommands {
  /// Hiçbir şey yapılmazken 1:1 (timeSpeedProvider çarpanıyla çarpılır).
  static const int normalSpeed = 1;

  /// Eylem (uyku, vardiya, bekleme) sırasında 60×:
  /// 1 gerçek saniye = 1 oyun dakikası.
  static const int actionSpeed = 60;

  /// Yolculukta zaman akışı: bilgi 10 oyun dakikası gösteriyorsa gerçekte
  /// 1 dakika sürer (1 gerçek saniye = 10 oyun saniyesi).
  static const int travelSpeed = 10;

  /// Sabah uyanma penceresi: 06:05 – 06:40 arasında değişir.
  static const int wakeEarliestMinute = 6 * 60 + 5;
  static const int wakeLatestMinute = 6 * 60 + 40;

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

  static bool isHomeKind(BuildingDef? def) => def != null && (def.kind == 'ev' || def.kind == 'daire');

  /// Oyuncunun evi: kiraladığı/satın aldığı bina; yoksa sahip olduğu ilk
  /// ev/daire (eski kayıt uyumu).
  static BuildingDef? homeFor(GameState state, GameContent content) {
    final id = state.worldMap.homeBuildingId;
    if (id != null) {
      final def = content.buildingsById[id];
      if (isHomeKind(def)) return def;
    }
    for (final ownedId in state.worldMap.ownedBuildingIds) {
      final def = content.buildingsById[ownedId];
      if (isHomeKind(def)) return def;
    }
    return null;
  }

  /// Uyanma dakikası (gün içi). Aynı gün için deterministiktir; gün/seed
  /// değiştikçe 06:05–06:40 arasında değişir.
  static int wakeMinuteFor(GameState state, {int? wakeDayIndex}) {
    final nowAbs = state.time.absoluteGameMinutes;
    final nowMin = nowAbs % GameTimeState.minutesPerDay;
    final today = nowAbs ~/ GameTimeState.minutesPerDay;
    final day = wakeDayIndex ?? (nowMin < 6 * 60 ? today : today + 1);
    final rng = GameRandom(deriveSeed(state.seed, day, RngStreams.sleep));
    final span = wakeLatestMinute - wakeEarliestMinute + 1;
    return wakeEarliestMinute + rng.nextUint32() % span;
  }

  /// Sabaha (06:05–06:40 arası değişken saat) kadar uyku eylemi başlatır.
  /// Ev yoksa reddedilir; oyuncu dışarıdaysa eve yürüyerek döner ve mesafeye
  /// göre yol süresi de eyleme eklenir.
  static CommandOutcome sleep({required GameState base, required GameContent content}) {
    if (base.time.isAction) {
      throw const GameException('Zaten bir eylem sürüyor.');
    }
    final home = homeFor(base, content);
    if (home == null) {
      throw const GameException('Uyumak için bir evin olmalı. Haritadan bir ev kirala ya da satın al.');
    }
    final nowAbs = base.time.absoluteGameMinutes;
    final nowMin = nowAbs % GameTimeState.minutesPerDay;
    final today = nowAbs ~/ GameTimeState.minutesPerDay;
    final wakeDay = nowMin < 6 * 60 ? today : today + 1;
    final wakeMinute = wakeMinuteFor(base, wakeDayIndex: wakeDay);
    final wakeAbs = wakeDay * GameTimeState.minutesPerDay + wakeMinute;
    final wm = base.worldMap;
    final distanceKm = MapTravelMath.distanceKm(wm.lat, wm.lon, home.lat, home.lon);
    final atHome = distanceKm <= 0.05;
    final travelMinutes = atHome
        ? 0
        : math.max(1, MapTravelMath.quote('walk', wm.lat, wm.lon, home.lat, home.lon).minutes);
    var totalMinutes = wakeAbs - nowAbs;
    if (totalMinutes < travelMinutes + 30) totalMinutes = travelMinutes + 30;
    final sleepMinutes = totalMinutes - travelMinutes;
    final state = nextRevisionState(base);
    // Uyku evde geçer: yolculuk süresi de eyleme dahildir, uyanınca evde olur.
    state.worldMap.homeBuildingId = home.id;
    state.worldMap.lat = home.lat;
    state.worldMap.lon = home.lon;
    state.worldMap.currentBuildingId = home.id;
    state.worldMap.currentPoiId = null;
    state.worldMap.activeRoute = null;
    state.social.player.lastSleepMinutes = sleepMinutes;
    state.time.beginAction(
      id: 'sleep',
      label: travelMinutes > 0 ? 'Eve gidip uyuyorsun' : 'Uyuyorsun',
      durationGameSeconds: totalMinutes * 60,
      mode: GameTimeState.sleepMode,
    );
    final wakeLabel = GameClock.formatMinuteOfDay((nowAbs + totalMinutes) % GameTimeState.minutesPerDay);
    final via = travelMinutes > 0 ? '${home.name} evine ${formatGameMinutes(travelMinutes)} yürüyüp ' : '';
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${via}uyumaya başladın; ~$wakeLabel sularında uyanacaksın (uyku ${formatGameMinutes(sleepMinutes)}).',
    );
  }

  /// Uyku eylemini anında tamamlar (uyandırma / atlama).
  static CommandOutcome wakeUp({required GameState base, required GameContent content}) {
    final state = nextRevisionState(base);
    state.time.endAction();
    return CommandOutcome(state: state, journal: const [], message: 'Uyandın.');
  }
}
