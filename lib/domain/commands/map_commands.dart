import '../../core/game_exception.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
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

  /// Hedefe seçilen ulaşım türüyle yolculuk teklifi (mesafe, süre, ücret).
  static TravelQuote quoteFor({
    required GameState base,
    required GameContent content,
    required String targetId,
    required String mode,
  }) {
    if (!const ['walk', 'transit', 'taxi'].contains(mode)) throw const GameException('Geçersiz ulaşım türü.');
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
    final q = quoteFor(base: base, content: content, targetId: targetId, mode: mode);
    final (tLat, tLon) = _target(content, targetId);
    final state = nextRevisionState(base);
    if (actionLabel != null) {
      state.time.beginAction(
        id: 'travel:$mode:$targetId',
        label: actionLabel,
        durationGameSeconds: q.minutes * 60 < 1 ? 1 : q.minutes * 60,
      );
    }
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
      state.worldMap.lat = tLat;
      state.worldMap.lon = tLon;
      state.worldMap.currentBuildingId = targetId;
      LedgerMath.assertBalanced(state);
      return CommandOutcome(
        state: state,
        journal: List.unmodifiable(ledger.journal),
        message: '${mode == 'taxi' ? 'Taksiyle' : 'Toplu taşımayla'} ${q.minutes} dakikada varıldı (${formatMoney(q.costKurus, whole: true)}).',
      );
    }
    state.worldMap.lat = tLat;
    state.worldMap.lon = tLon;
    state.worldMap.currentBuildingId = targetId;
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: 'Yürüyerek ${q.minutes} dakikada varıldı.',
    );
  }
}
