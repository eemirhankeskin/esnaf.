import '../../core/game_exception.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../entities/world_map.dart';
import '../finance/ledger.dart';
import '../map/map_travel.dart';
import 'command_outcome.dart';

/// Harita komutları: bina satın alma ve haritada seyahat.
abstract final class MapCommands {
  static const double storeLat = 40.9900;
  static const double storeLon = 29.0300;

  static CommandOutcome buyBuilding({
    required GameState base,
    required GameContent content,
    required String buildingId,
  }) {
    final def = content.buildingsById[buildingId];
    if (def == null) throw const GameException('Bina bulunamadı.');
    if (!def.forSale) throw const GameException('Bu bina satılık değil.');
    if (base.worldMap.owns(buildingId)) throw const GameException('Bu bina zaten senin.');
    if (def.priceKurus <= 0) throw const GameException('Bina fiyatı geçersiz.');
    final state = nextRevisionState(base);
    final ledger = LedgerWriter(
      state,
      txDay: state.currentDayNumber,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );
    if (!ledger.canAfford(def.priceKurus)) {
      throw GameException('Yeterli likit yok. Gereken: ${formatMoney(def.priceKurus, whole: true)}.');
    }
    ledger.post('building_purchase', '${def.name} satın alındı', (tx) {
      tx.debit(Accounts.property, def.priceKurus);
      tx.credit(Accounts.cash, def.priceKurus);
    }, relatedId: buildingId);
    state.worldMap.ownedBuildingIds.add(buildingId);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${def.name} satın alındı (${formatMoney(def.priceKurus, whole: true)}).',
    );
  }

  static (double, double) _target(GameContent content, String targetId) {
    if (targetId == 'store') return (storeLat, storeLon);
    final def = content.buildingsById[targetId];
    if (def == null) throw const GameException('Hedef bulunamadı.');
    return (def.lat, def.lon);
  }

  static void _validateMode(String mode) {
    if (!const ['walk', 'transit', 'taxi'].contains(mode)) {
      throw const GameException('Geçersiz ulaşım türü.');
    }
  }

  /// Bir koordinata seçilen ulaşım türüyle yolculuk teklifi.
  static TravelQuote quoteForPoint({
    required GameState base,
    required double lat,
    required double lon,
    required String mode,
  }) {
    _validateMode(mode);
    return MapTravelMath.quote(mode, base.worldMap.lat, base.worldMap.lon, lat, lon);
  }

  /// Hedefe seçilen ulaşım türüyle yolculuk teklifi (mesafe, süre, ücret).
  static TravelQuote quoteFor({
    required GameState base,
    required GameContent content,
    required String targetId,
    required String mode,
  }) {
    _validateMode(mode);
    final (tLat, tLon) = _target(content, targetId);
    return MapTravelMath.quote(mode, base.worldMap.lat, base.worldMap.lon, tLat, tLon);
  }

  static CommandOutcome travelTo({
    required GameState base,
    required GameContent content,
    required String targetId,
    required String mode,
    String? actionLabel,
  }) {
    final (tLat, tLon) = _target(content, targetId);
    final name = targetId == 'store' ? base.store.name : content.buildingsById[targetId]!.name;
    return _travel(
      base: base,
      content: content,
      targetId: targetId,
      targetName: name,
      tLat: tLat,
      tLon: tLon,
      mode: mode,
      actionLabel: actionLabel,
      isPoi: false,
    );
  }

  /// Haritadaki bir POI koordinatına yolculuk (bina kaydı gerektirmez).
  static CommandOutcome travelToPoint({
    required GameState base,
    required GameContent content,
    required String targetId,
    required String targetName,
    required double targetLat,
    required double targetLon,
    required String mode,
    String? actionLabel,
  }) {
    return _travel(
      base: base,
      content: content,
      targetId: targetId,
      targetName: targetName,
      tLat: targetLat,
      tLon: targetLon,
      mode: mode,
      actionLabel: actionLabel,
      isPoi: true,
    );
  }

  static CommandOutcome _travel({
    required GameState base,
    required GameContent content,
    required String targetId,
    required String targetName,
    required double tLat,
    required double tLon,
    required String mode,
    required String? actionLabel,
    required bool isPoi,
  }) {
    _validateMode(mode);
    final q = MapTravelMath.quote(mode, base.worldMap.lat, base.worldMap.lon, tLat, tLon);
    final state = nextRevisionState(base);
    if (actionLabel != null) {
      state.time.beginAction(
        id: 'travel:$mode:$targetId',
        label: actionLabel,
        durationGameSeconds: q.minutes * 60 < 1 ? 1 : q.minutes * 60,
      );
    }
    List<LedgerTx> journal = const [];
    if (q.costKurus > 0) {
      final ledger = LedgerWriter(
        state,
        txDay: state.currentDayNumber,
        maxRecentTransactions: content.balance.maxRecentTransactions,
      );
      if (!ledger.canAfford(q.costKurus)) {
        throw GameException('Yol ücreti için yeterli likit yok. Gereken: ${formatMoney(q.costKurus, whole: true)}.');
      }
      final label = mode == 'taxi' ? 'Taksi ücreti' : 'Toplu taşıma ücreti';
      ledger.post('travel_fare', label, (tx) {
        tx.debit(Accounts.other, q.costKurus);
        tx.credit(Accounts.cash, q.costKurus);
      });
      journal = List.unmodifiable(ledger.journal);
    }
    final wm = state.worldMap;
    wm.lat = tLat;
    wm.lon = tLon;
    if (isPoi) {
      wm.currentPoiId = targetId;
      wm.currentBuildingId = null;
    } else {
      wm.currentBuildingId = targetId;
      wm.currentPoiId = null;
    }
    wm.discover(targetId);
    wm.activeRoute = actionLabel == null
        ? null
        : MapRouteState(
            targetId: targetId,
            targetName: targetName,
            mode: mode,
            arrivalGameMinutes: state.time.absoluteGameMinutes + q.minutes,
            distanceMeters: (q.distanceKm * 1000).round(),
          );
    LedgerMath.assertBalanced(state);
    final message = q.costKurus > 0
        ? '${mode == 'taxi' ? 'Taksiyle' : 'Toplu taşımayla'} ${q.minutes} dakikada varıldı (${formatMoney(q.costKurus, whole: true)}).'
        : 'Yürüyerek ${q.minutes} dakikada varıldı.';
    return CommandOutcome(state: state, journal: journal, message: message);
  }
}
