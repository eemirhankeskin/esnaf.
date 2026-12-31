import '../../core/game_exception.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../entities/world_map.dart';
import '../finance/ledger.dart';
import '../map/map_travel.dart';
import '../map/osm_building.dart';
import 'card_commands.dart';
import 'command_outcome.dart';

/// Harita komutları: bina satın alma, seyahat, taksi/İstanbulkart ödemeleri.
abstract final class MapCommands {
  static const double storeLat = 40.9900;
  static const double storeLon = 29.0300;

  static const String payCash = 'cash';
  static const String payBankCard = 'bank_card';
  static const String payTransitCard = 'transit_card';
  static const String payAbonman = 'abonman';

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

  /// Haritadaki herhangi bir OSM binasını (alan ve türüne göre hesaplanan
  /// fiyatla) satın alır. Bina kimliği harita verisinden gelir (`osm_<id>`).
  static CommandOutcome buyOsmBuilding({
    required GameState base,
    required GameContent content,
    required String buildingId,
    required String name,
    required int areaM2,
    required String kind,
  }) {
    if (!buildingId.startsWith('osm_') || buildingId.length < 5) {
      throw const GameException('Bina bulunamadı.');
    }
    if (areaM2 <= 0 || areaM2 > 1000000) {
      throw const GameException('Bina alanı geçersiz.');
    }
    if (base.worldMap.owns(buildingId)) throw const GameException('Bu bina zaten senin.');
    final priceKurus = OsmBuildingMath.priceKurus(areaM2: areaM2, kind: kind);
    if (priceKurus <= 0) throw const GameException('Bina fiyatı geçersiz.');
    final state = nextRevisionState(base);
    final ledger = LedgerWriter(
      state,
      txDay: state.currentDayNumber,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );
    final label = name.trim().isEmpty ? 'Bina' : name.trim();
    if (!ledger.canAfford(priceKurus)) {
      throw GameException('Yeterli likit yok. Gereken: ${formatMoney(priceKurus, whole: true)}.');
    }
    ledger.post('building_purchase', '$label satın alındı', (tx) {
      tx.debit(Accounts.property, priceKurus);
      tx.credit(Accounts.cash, priceKurus);
    }, relatedId: buildingId);
    state.worldMap.ownedBuildingIds.add(buildingId);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '$label satın alındı (${formatMoney(priceKurus, whole: true)}).',
    );
  }

  /// İstanbulkart bakiyesi yükler (nakit/kasadan düşer).
  static CommandOutcome topUpTransitCard({
    required GameState base,
    required GameContent content,
    required int amountKurus,
  }) {
    if (amountKurus <= 0) throw const GameException('Yükleme tutarı sıfırdan büyük olmalı.');
    final state = nextRevisionState(base);
    final ledger = LedgerWriter(
      state,
      txDay: state.currentDayNumber,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );
    if (!ledger.canAfford(amountKurus)) {
      throw GameException('Yeterli likit yok. Gereken: ${formatMoney(amountKurus, whole: true)}.');
    }
    ledger.post('transit_topup', 'İstanbulkart yükleme', (tx) {
      tx.debit(Accounts.other, amountKurus);
      tx.credit(Accounts.cash, amountKurus);
    });
    state.worldMap.istanbulKartKurus += amountKurus;
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: 'İstanbulkart’a ${formatMoney(amountKurus, whole: true)} yüklendi. Bakiye: ${formatMoney(state.worldMap.istanbulKartKurus, whole: true)}.',
    );
  }

  /// İstanbulkart abonmanı satın alır (30 gün boyunca toplu taşıma ücretsiz).
  static CommandOutcome buyAbonman({
    required GameState base,
    required GameContent content,
  }) {
    const price = MapTravelMath.abonmanPriceKurus;
    final state = nextRevisionState(base);
    final ledger = LedgerWriter(
      state,
      txDay: state.currentDayNumber,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );
    if (!ledger.canAfford(price)) {
      throw GameException('Yeterli likit yok. Gereken: ${formatMoney(price, whole: true)}.');
    }
    final today = state.currentDayNumber;
    final wm = state.worldMap;
    final startDay = wm.hasAbonmanOn(today) ? wm.abonmanUntilDay + 1 : today;
    ledger.post('abonman_purchase', 'İstanbulkart abonman', (tx) {
      tx.debit(Accounts.other, price);
      tx.credit(Accounts.cash, price);
    });
    wm.abonmanUntilDay = startDay + MapTravelMath.abonmanDays - 1;
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: 'İstanbulkart abonmanı alındı · ${wm.abonmanUntilDay - today + 1} gün geçerli (${formatMoney(price, whole: true)}).',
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
    String paymentMethod = payCash,
    String? cardId,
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
      paymentMethod: paymentMethod,
      cardId: cardId,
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
    String paymentMethod = payCash,
    String? cardId,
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
      paymentMethod: paymentMethod,
      cardId: cardId,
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
    required String paymentMethod,
    required String? cardId,
  }) {
    _validateMode(mode);
    final q = MapTravelMath.quote(mode, base.worldMap.lat, base.worldMap.lon, tLat, tLon);
    final cost = q.costForPayment(paymentMethod);
    GameState state;
    List<LedgerTx> journal = const [];

    if (mode == 'taxi' && paymentMethod == payBankCard && cost > 0) {
      final active = base.banking.cards.where((c) => c.isActive).toList();
      final chosenId = cardId ?? (active.isEmpty ? null : active.first.id);
      if (chosenId == null) throw const GameException('Aktif banka kartın yok.');
      final cardOutcome = CardCommands.spendWithCard(
        base: base,
        content: content,
        cardId: chosenId,
        amountKurus: cost,
        description: 'Taksi ücreti',
        debitAccount: Accounts.other,
      );
      state = cardOutcome.state;
      journal = cardOutcome.journal;
    } else {
      state = nextRevisionState(base);
      if (mode == 'transit' && paymentMethod == payAbonman) {
        if (!base.worldMap.hasAbonmanOn(state.currentDayNumber)) {
          throw const GameException('Aktif İstanbulkart abonmanın yok. Abonman alabilir veya bakiye yükleyebilirsin.');
        }
      } else if (mode == 'transit' && paymentMethod == payTransitCard) {
        if (state.worldMap.istanbulKartKurus < cost) {
          throw GameException(
            'İstanbulkart bakiyesi yetersiz. Gereken: ${formatMoney(cost, whole: true)}, bakiye: ${formatMoney(state.worldMap.istanbulKartKurus, whole: true)}.',
          );
        }
        state.worldMap.istanbulKartKurus -= cost;
      } else if (cost > 0) {
        final ledger = LedgerWriter(
          state,
          txDay: state.currentDayNumber,
          maxRecentTransactions: content.balance.maxRecentTransactions,
        );
        if (!ledger.canAfford(cost)) {
          throw GameException('Yol ücreti için yeterli likit yok. Gereken: ${formatMoney(cost, whole: true)}.');
        }
        final label = mode == 'taxi'
            ? 'Taksi ücreti'
            : paymentMethod == payCash
                ? 'Toplu taşıma (tek biniş)'
                : 'Toplu taşıma ücreti';
        ledger.post('travel_fare', label, (tx) {
          tx.debit(Accounts.other, cost);
          tx.credit(Accounts.cash, cost);
        });
        journal = List.unmodifiable(ledger.journal);
      }
    }

    final wm = state.worldMap;
    final fromLat = base.worldMap.lat;
    final fromLon = base.worldMap.lon;
    final startMinute = state.time.absoluteGameMinutes;
    if (actionLabel != null) {
      state.time.beginAction(
        id: 'travel:$mode:$targetId',
        label: actionLabel,
        durationGameSeconds: q.minutes * 60 < 1 ? 1 : q.minutes * 60,
      );
    }
    wm.activeRoute = actionLabel == null
        ? null
        : MapRouteState(
            targetId: targetId,
            targetName: targetName,
            mode: mode,
            startGameMinutes: startMinute,
            arrivalGameMinutes: startMinute + q.minutes,
            distanceMeters: (q.distanceKm * 1000).round(),
            fromLat: fromLat,
            fromLon: fromLon,
            targetLat: tLat,
            targetLon: tLon,
            isPoi: isPoi,
          );
    if (actionLabel == null) {
      // Anında varış (eylemsiz doğrudan yolculuk).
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
    }
    LedgerMath.assertBalanced(state);
    final String message;
    if (mode == 'walk') {
      message = 'Yürüyerek ${q.minutes} dakikada varıldı.';
    } else if (paymentMethod == payAbonman) {
      final transferNote = q.transfers > 0 ? ' (${q.transfers} aktarma)' : '';
      message = 'Abonman ile toplu taşımayla$transferNote ${q.minutes} dakikada varıldı.';
    } else {
      final prefix = mode == 'taxi'
          ? (paymentMethod == payBankCard ? 'Kartla taksiyle' : 'Taksiyle')
          : paymentMethod == payTransitCard
              ? 'İstanbulkart ile toplu taşımayla'
              : 'Toplu taşımayla';
      final transferNote = mode == 'transit' && q.transfers > 0 ? ' (${q.transfers} aktarma)' : '';
      message = '$prefix${mode == 'taxi' ? ' (${q.waitMinutes} dk bekleme)' : transferNote} ${q.minutes} dakikada varıldı (${formatMoney(cost, whole: true)}).';
    }
    return CommandOutcome(state: state, journal: journal, message: message);
  }
}
