import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/banking_commands.dart';
import 'package:is_simulasyonu/domain/commands/card_commands.dart';
import 'package:is_simulasyonu/domain/commands/map_commands.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';
import 'package:is_simulasyonu/domain/map/map_travel.dart';
import 'package:is_simulasyonu/domain/map/osm_building.dart';

import '../test_helpers.dart';

void main() {
  final content = loadTestContent();

  test('harita içeriği satılık binaları ve geçerli koordinatları içerir', () {
    expect(content.buildings.length, 72);
    expect(content.buildingsById['b_kadikoy_01'], isNotNull);
    for (final b in content.buildings) {
      expect(b.forSale, isTrue);
      expect(b.priceKurus, greaterThan(0));
      expect(b.areaM2, greaterThan(0));
      expect(b.lat, inInclusiveRange(40.9, 41.2));
      expect(b.lon, inInclusiveRange(28.8, 29.3));
    }
  });

  test('bina satın alınır: nakit düşer, bina sahipliğe eklenir, defter dengelenir', () {
    final base = fundedTestGame(content);
    final def = content.buildingsById['b_kadikoy_01']!;
    final beforeCash = base.finance.accounts[Accounts.cash]!;
    final out = MapCommands.buyBuilding(base: base, content: content, buildingId: def.id);
    final state = out.state;
    expect(state.worldMap.owns(def.id), isTrue);
    expect(state.finance.accounts[Accounts.cash], beforeCash - def.priceKurus);
    expect(state.finance.accounts[Accounts.property], greaterThanOrEqualTo(def.priceKurus));
    expect(state.revision, base.revision + 1);
    expect(base.worldMap.owns(def.id), isFalse, reason: 'orijinal durum değişmez');
    expect(() => LedgerMath.assertBalanced(state), returnsNormally);
  });

  test('aynı bina ikinci kez alınamaz, para yetmezse alınamaz', () {
    final base = fundedTestGame(content);
    final def = content.buildingsById['b_kadikoy_01']!;
    final bought = MapCommands.buyBuilding(base: base, content: content, buildingId: def.id).state;
    expect(
      () => MapCommands.buyBuilding(base: bought, content: content, buildingId: def.id),
      throwsA(isA<GameException>()),
    );
    final broke = newTestGame(content);
    expect(
      () => MapCommands.buyBuilding(base: broke, content: content, buildingId: def.id),
      throwsA(isA<GameException>()),
    );
    expect(
      () => MapCommands.buyBuilding(base: base, content: content, buildingId: 'yok'),
      throwsA(isA<GameException>()),
    );
  });

  test('yürüyerek seyahat ücretsizdir; konum ve hedef güncellenir', () {
    final base = fundedTestGame(content);
    final def = content.buildingsById['b_kadikoy_02']!;
    final quote = MapTravelMath.quote('walk', base.worldMap.lat, base.worldMap.lon, def.lat, def.lon);
    expect(quote.costKurus, 0);
    expect(quote.minutes, greaterThan(0));
    final beforeCash = base.finance.accounts[Accounts.cash]!;
    final out = MapCommands.travelTo(base: base, content: content, targetId: def.id, mode: 'walk');
    expect(out.state.worldMap.lat, def.lat);
    expect(out.state.worldMap.lon, def.lon);
    expect(out.state.worldMap.currentBuildingId, def.id);
    expect(out.state.finance.accounts[Accounts.cash], beforeCash);
    expect(out.journal, isEmpty);
    expect(() => LedgerMath.assertBalanced(out.state), returnsNormally);
  });

  test('toplu taşıma sabit ücret, taksi mesafeye göre ücretlendirilir', () {
    final base = fundedTestGame(content);
    final def = content.buildingsById['b_kadikoy_02']!;
    final transit = MapTravelMath.quote('transit', base.worldMap.lat, base.worldMap.lon, def.lat, def.lon);
    final taxi = MapTravelMath.quote('taxi', base.worldMap.lat, base.worldMap.lon, def.lat, def.lon);
    expect(transit.costKurus, MapTravelMath.transitFareKurus);
    expect(taxi.costKurus, greaterThanOrEqualTo(MapTravelMath.taxiOpeningKurus));
    expect(taxi.distanceKm, closeTo(transit.distanceKm, 0.0001));

    final beforeCash = base.finance.accounts[Accounts.cash]!;
    final taxiOut = MapCommands.travelTo(base: base, content: content, targetId: def.id, mode: 'taxi');
    expect(taxiOut.state.finance.accounts[Accounts.cash], beforeCash - taxi.costKurus);
    expect(taxiOut.state.finance.accounts[Accounts.other], taxi.costKurus);
    expect(taxiOut.state.worldMap.currentBuildingId, def.id);
    expect(() => LedgerMath.assertBalanced(taxiOut.state), returnsNormally);

    final transitOut = MapCommands.travelTo(base: taxiOut.state, content: content, targetId: 'store', mode: 'transit');
    expect(
      transitOut.state.finance.accounts[Accounts.other],
      taxi.costKurus + transit.costForPayment('cash'),
    );
    expect(transitOut.state.worldMap.lat, MapCommands.storeLat);
    expect(transitOut.state.worldMap.currentBuildingId, 'store');
  });

  test('yolculuk hedefi keşfedilir; eylemli yolculukta aktif rota kaydedilir', () {
    final base = fundedTestGame(content);
    final def = content.buildingsById['b_kadikoy_02']!;
    final quote = MapCommands.quoteFor(base: base, content: content, targetId: def.id, mode: 'walk');
    final out = MapCommands.travelTo(
      base: base,
      content: content,
      targetId: def.id,
      mode: 'walk',
      actionLabel: 'Yürüyerek yolda',
    ).state;
    expect(out.time.isAction, isTrue);
    expect(out.time.activeActionId, 'travel:walk:${def.id}');
    expect(out.worldMap.discoveredPlaceIds, isNot(contains(def.id)), reason: 'varışta keşfedilir');
    expect(out.worldMap.currentBuildingId, isNot(def.id), reason: 'konum varışta güncellenir');
    expect(out.worldMap.lat, base.worldMap.lat);
    expect(out.worldMap.activeRoute, isNotNull);
    expect(out.worldMap.activeRoute!.targetId, def.id);
    expect(out.worldMap.activeRoute!.targetName, def.name);
    expect(out.worldMap.activeRoute!.mode, 'walk');
    expect(out.worldMap.activeRoute!.startGameMinutes, out.time.absoluteGameMinutes);
    expect(out.worldMap.activeRoute!.arrivalGameMinutes, out.time.absoluteGameMinutes + quote.minutes);
    expect(out.worldMap.activeRoute!.distanceMeters, greaterThan(0));
    expect(out.worldMap.activeRoute!.fromLat, base.worldMap.lat);
    expect(out.worldMap.activeRoute!.targetLat, def.lat);
  });

  test('POI noktasına eylemli yolculuk varışta tamamlanır; eylemsiz yolculuk anındadır', () {
    final base = fundedTestGame(content);
    final action = MapCommands.travelToPoint(
      base: base,
      content: content,
      targetId: 'poi_42',
      targetName: 'Test Durağı',
      targetLat: 40.985,
      targetLon: 29.05,
      mode: 'walk',
      actionLabel: 'Yürüyerek yolda',
    ).state;
    expect(action.worldMap.activeRoute?.targetName, 'Test Durağı');
    expect(action.worldMap.activeRoute?.isPoi, isTrue);
    expect(action.worldMap.activeRoute?.targetLat, 40.985);
    expect(action.worldMap.currentPoiId, isNull);
    expect(action.worldMap.lat, base.worldMap.lat);
    expect(action.time.activeActionId, 'travel:walk:poi_42');
    expect(() => LedgerMath.assertBalanced(action), returnsNormally);

    final direct = MapCommands.travelToPoint(
      base: base,
      content: content,
      targetId: 'poi_42',
      targetName: 'Test Durağı',
      targetLat: 40.985,
      targetLon: 29.05,
      mode: 'walk',
    ).state;
    expect(direct.worldMap.currentPoiId, 'poi_42');
    expect(direct.worldMap.currentBuildingId, isNull);
    expect(direct.worldMap.discoveredPlaceIds, contains('poi_42'));
    expect(direct.worldMap.activeRoute, isNull);
    expect(direct.worldMap.lat, 40.985);
    expect(direct.worldMap.lon, 29.05);
  });

  test('toplu taşıma: aktarma, İstanbulkart bakiyesi ve tek biniş ücreti', () {
    final base = fundedTestGame(content);
    final far = MapTravelMath.quote('transit', 40.99, 29.03, 41.10, 29.00);
    expect(far.transfers, greaterThan(0));
    expect(far.minutes, greaterThan(8));
    expect(far.costKurus, MapTravelMath.transitFareKurus + far.transfers * MapTravelMath.transitTransferFareKurus);
    expect(far.costForPayment('cash'), MapTravelMath.transitSingleFareKurus * (1 + far.transfers));
    expect(far.costForPayment('transit_card'), far.costKurus);

    // Kart bakiyesi yetersizken kartla binilemez.
    expect(
      () => MapCommands.travelTo(base: base, content: content, targetId: 'b_kadikoy_02', mode: 'transit', paymentMethod: 'transit_card'),
      throwsA(isA<GameException>()),
    );
    // Yükleme kasadan düşer ve bakiyeye eklenir.
    final beforeCash = base.finance.accounts[Accounts.cash]!;
    final topped = MapCommands.topUpTransitCard(base: base, content: content, amountKurus: 5000).state;
    expect(topped.worldMap.istanbulKartKurus, 5000);
    expect(topped.finance.accounts[Accounts.cash], beforeCash - 5000);
    final quote = MapCommands.quoteFor(base: topped, content: content, targetId: 'b_kadikoy_02', mode: 'transit');
    final cardRide = MapCommands.travelTo(
      base: topped,
      content: content,
      targetId: 'b_kadikoy_02',
      mode: 'transit',
      actionLabel: 'Toplu taşımada',
      paymentMethod: 'transit_card',
    ).state;
    expect(cardRide.worldMap.istanbulKartKurus, 5000 - quote.costKurus);
    expect(cardRide.finance.accounts[Accounts.other], topped.finance.accounts[Accounts.other]);
    expect(() => LedgerMath.assertBalanced(cardRide), returnsNormally);

    // Tek biniş nakit ödenir.
    final cashQuote = MapCommands.quoteFor(base: base, content: content, targetId: 'b_kadikoy_02', mode: 'transit');
    final cashRide = MapCommands.travelTo(
      base: base,
      content: content,
      targetId: 'b_kadikoy_02',
      mode: 'transit',
      paymentMethod: 'cash',
    ).state;
    expect(cashRide.finance.accounts[Accounts.other], cashQuote.costForPayment('cash'));
    expect(() => LedgerMath.assertBalanced(cashRide), returnsNormally);
  });

  test('taksi: bekleme süresi ve nakit ödeme', () {
    final base = fundedTestGame(content);
    final quote = MapTravelMath.quote('taxi', base.worldMap.lat, base.worldMap.lon, 40.98401, 29.0715);
    expect(quote.waitMinutes, MapTravelMath.taxiWaitMinutes);
    expect(quote.minutes, greaterThanOrEqualTo(quote.waitMinutes + 3));
    final beforeCash = base.finance.accounts[Accounts.cash]!;
    final out = MapCommands.travelTo(
      base: base,
      content: content,
      targetId: 'b_kadikoy_02',
      mode: 'taxi',
      actionLabel: 'Taksiyle yolda',
      paymentMethod: 'cash',
    );
    expect(out.message, contains('bekleme'));
    expect(out.state.finance.accounts[Accounts.cash], beforeCash - quote.costKurus);
    expect(out.state.time.activeActionId, 'travel:taxi:b_kadikoy_02');
    expect(out.state.worldMap.activeRoute?.mode, 'taxi');
    expect(() => LedgerMath.assertBalanced(out.state), returnsNormally);
  });

  test('taksi banka kartıyla ödenebilir; kart yoksa reddedilir', () {
    var state = fundedTestGame(content);
    expect(
      () => MapCommands.travelTo(base: state, content: content, targetId: 'b_kadikoy_02', mode: 'taxi', paymentMethod: 'bank_card'),
      throwsA(isA<GameException>()),
    );
    state = BankingCommands.openDemandAccount(base: state, content: content, bankId: 'bank_tarim').state;
    state = BankingCommands.depositToDemand(base: state, content: content, bankId: 'bank_tarim', amountKurus: 5000000).state;
    state = CardCommands.applyDebitCard(base: state, content: content, bankId: 'bank_tarim').state;
    final cardId = state.banking.cards.single.id;
    final quote = MapCommands.quoteFor(base: state, content: content, targetId: 'b_kadikoy_02', mode: 'taxi');
    final demandBefore = state.banking.demandOf('bank_tarim');
    final otherBefore = state.finance.accounts[Accounts.other]!;
    final out = MapCommands.travelTo(
      base: state,
      content: content,
      targetId: 'b_kadikoy_02',
      mode: 'taxi',
      paymentMethod: 'bank_card',
      cardId: cardId,
    );
    expect(out.message, contains('Kartla'));
    expect(out.state.banking.demandOf('bank_tarim'), demandBefore - quote.costKurus);
    expect(out.state.finance.accounts[Accounts.other], otherBefore + quote.costKurus);
    expect(out.state.worldMap.currentBuildingId, 'b_kadikoy_02');
    expect(out.state.worldMap.discoveredPlaceIds, contains('b_kadikoy_02'));
    expect(() => LedgerMath.assertBalanced(out.state), returnsNormally);
  });

  test('OSM bina fiyatı alan ve türe göre deterministik hesaplanır', () {
    expect(OsmBuildingMath.priceKurus(areaM2: 100, kind: 'apartments'), 650000);
    expect(OsmBuildingMath.priceKurus(areaM2: 100, kind: 'yes'), 650000);
    expect(OsmBuildingMath.priceKurus(areaM2: 100, kind: 'commercial'), 878000);
    expect(OsmBuildingMath.priceKurus(areaM2: 100, kind: 'hospital'), 455000);
    expect(OsmBuildingMath.priceKurus(areaM2: 100, kind: 'construction'), 325000);
    expect(OsmBuildingMath.priceKurus(areaM2: 0, kind: 'apartments'), 0);
    expect(OsmBuildingMath.priceKurus(areaM2: 128, kind: 'yes'), 832000);
  });

  test('haritadaki OSM binası satın alınır; sahiplik ve defter güncellenir', () {
    final base = fundedTestGame(content);
    final beforeCash = base.finance.accounts[Accounts.cash]!;
    final beforeProperty = base.finance.accounts[Accounts.property]!;
    final price = OsmBuildingMath.priceKurus(areaM2: 128, kind: 'yes');
    final out = MapCommands.buyOsmBuilding(
      base: base,
      content: content,
      buildingId: 'osm_874170009',
      name: '11 No’lu Acil Sağlık Hizmetleri İstasyonu',
      areaM2: 128,
      kind: 'yes',
    );
    final state = out.state;
    expect(state.worldMap.owns('osm_874170009'), isTrue);
    expect(state.finance.accounts[Accounts.cash], beforeCash - price);
    expect(state.finance.accounts[Accounts.property], beforeProperty + price);
    expect(state.revision, base.revision + 1);
    expect(base.worldMap.owns('osm_874170009'), isFalse);
    expect(out.message, contains('satın alındı'));
    expect(() => LedgerMath.assertBalanced(state), returnsNormally);
    expect(
      () => MapCommands.buyOsmBuilding(
        base: state,
        content: content,
        buildingId: 'osm_874170009',
        name: 'Aynı bina',
        areaM2: 128,
        kind: 'yes',
      ),
      throwsA(isA<GameException>()),
    );
    final broke = newTestGame(content);
    expect(
      () => MapCommands.buyOsmBuilding(
        base: broke,
        content: content,
        buildingId: 'osm_2',
        name: 'Küçük bina',
        areaM2: 50,
        kind: 'yes',
      ),
      throwsA(isA<GameException>()),
    );
    expect(
      () => MapCommands.buyOsmBuilding(
        base: base,
        content: content,
        buildingId: 'b_kadikoy_01',
        name: 'Özel bina',
        areaM2: 100,
        kind: 'yes',
      ),
      throwsA(isA<GameException>()),
    );
    expect(
      () => MapCommands.buyOsmBuilding(
        base: base,
        content: content,
        buildingId: 'osm_3',
        name: 'Alan sıfır',
        areaM2: 0,
        kind: 'yes',
      ),
      throwsA(isA<GameException>()),
    );
  });

  test('nakit yoksa ücretli ulaşım reddedilir; geçersiz mod ve hedef reddedilir', () {
    final broke = newTestGame(content);
    final def = content.buildingsById['b_kadikoy_02']!;
    expect(
      () => MapCommands.travelTo(base: broke, content: content, targetId: def.id, mode: 'taxi'),
      throwsA(isA<GameException>()),
    );
    expect(
      () => MapCommands.travelTo(base: broke, content: content, targetId: 'store', mode: 'walk'),
      returnsNormally,
    );
    expect(
      () => MapCommands.travelTo(base: broke, content: content, targetId: def.id, mode: 'ucan'),
      throwsA(isA<GameException>()),
    );
    expect(
      () => MapCommands.travelTo(base: broke, content: content, targetId: 'yok', mode: 'walk'),
      throwsA(isA<GameException>()),
    );
  });

  test('İstanbulkart abonmanı alınır, 30 gün geçerlidir ve toplu taşıma ücretsizdir', () {
    final base = fundedTestGame(content);
    expect(base.worldMap.hasAbonmanOn(base.currentDayNumber), isFalse);
    expect(
      () => MapCommands.travelTo(base: base, content: content, targetId: 'b_kadikoy_02', mode: 'transit', paymentMethod: 'abonman'),
      throwsA(isA<GameException>()),
    );
    final beforeCash = base.finance.accounts[Accounts.cash]!;
    final bought = MapCommands.buyAbonman(base: base, content: content).state;
    expect(bought.worldMap.istanbulKartKurus, 0);
    expect(bought.worldMap.hasAbonmanOn(bought.currentDayNumber), isTrue);
    expect(bought.worldMap.abonmanRemainingDays(bought.currentDayNumber), MapTravelMath.abonmanDays);
    expect(bought.worldMap.abonmanUntilDay, bought.currentDayNumber + MapTravelMath.abonmanDays - 1);
    expect(bought.finance.accounts[Accounts.cash], beforeCash - MapTravelMath.abonmanPriceKurus);
    expect(bought.finance.accounts[Accounts.other], MapTravelMath.abonmanPriceKurus);
    expect(() => LedgerMath.assertBalanced(bought), returnsNormally);

    final quote = MapCommands.quoteFor(base: bought, content: content, targetId: 'b_kadikoy_02', mode: 'transit');
    expect(quote.costForPayment('abonman'), 0);
    final ride = MapCommands.travelTo(
      base: bought,
      content: content,
      targetId: 'b_kadikoy_02',
      mode: 'transit',
      actionLabel: 'Toplu taşımada',
      paymentMethod: 'abonman',
    );
    expect(ride.message, contains('Abonman'));
    expect(ride.state.finance.accounts[Accounts.cash], bought.finance.accounts[Accounts.cash]);
    expect(ride.state.worldMap.istanbulKartKurus, 0);
    expect(ride.state.time.activeActionId, 'travel:transit:b_kadikoy_02');
    expect(() => LedgerMath.assertBalanced(ride.state), returnsNormally);

    // Süresi bitince abonman kullanılamaz.
    final expired = bought.deepCopy();
    expired.day = expired.worldMap.abonmanUntilDay + 1;
    expect(expired.worldMap.hasAbonmanOn(expired.currentDayNumber), isFalse);
    expect(
      () => MapCommands.travelTo(base: expired, content: content, targetId: 'b_kadikoy_02', mode: 'transit', paymentMethod: 'abonman'),
      throwsA(isA<GameException>()),
    );
  });

  test('taksi toplu taşımadan daha hızlı ama km başına daha pahalıdır; yürüme ekstra yavaştır', () {
    final base = fundedTestGame(content);
    final transit = MapCommands.quoteFor(base: base, content: content, targetId: 'b_kadikoy_02', mode: 'transit');
    final taxi = MapCommands.quoteFor(base: base, content: content, targetId: 'b_kadikoy_02', mode: 'taxi');
    final walk = MapCommands.quoteFor(base: base, content: content, targetId: 'b_kadikoy_02', mode: 'walk');
    expect(MapTravelMath.walkSpeedKmh, 2.0);
    expect(walk.minutes, greaterThan(taxi.minutes));
    expect(walk.minutes, greaterThan(transit.minutes));
    expect(taxi.minutes, lessThan(transit.minutes));
    expect(taxi.costKurus, greaterThan(transit.costKurus));
    // Uzun mesafede taksi farkı daha da açılır.
    final longTaxi = MapTravelMath.quote('taxi', 40.99, 29.03, 41.08, 29.08);
    final longTransit = MapTravelMath.quote('transit', 40.99, 29.03, 41.08, 29.08);
    final longWalk = MapTravelMath.quote('walk', 40.99, 29.03, 41.08, 29.08);
    expect(longWalk.minutes, greaterThan(longTaxi.minutes));
    expect(longWalk.minutes, greaterThan(longTransit.minutes));
    expect(longTaxi.minutes, lessThan(longTransit.minutes));
    expect(longTaxi.costKurus, greaterThan(longTransit.costKurus));
  });

  test('İstanbulkart yükleme ve abonman kartla ödenir; kart yoksa veya limit yetmezse reddedilir', () {
    var state = fundedTestGame(content);
    state = BankingCommands.openDemandAccount(base: state, content: content, bankId: 'bank_tarim').state;
    state = BankingCommands.depositToDemand(base: state, content: content, bankId: 'bank_tarim', amountKurus: 5000000).state;
    state = CardCommands.applyDebitCard(base: state, content: content, bankId: 'bank_tarim').state;
    state = CardCommands.applyCreditCard(base: state, content: content, bankId: 'bank_tarim').state;
    final debit = state.banking.cards.firstWhere((c) => c.isDebit);
    final credit = state.banking.cards.firstWhere((c) => c.isCredit);

    // Banka kartıyla yükleme: vadesiz hesaptan düşer, kart borcu oluşmaz.
    final demandBefore = state.banking.demandOf('bank_tarim');
    final topped = MapCommands.topUpTransitCard(base: state, content: content, amountKurus: 10000, cardId: debit.id);
    expect(topped.message, contains('kartla'));
    expect(topped.state.worldMap.istanbulKartKurus, 10000);
    expect(topped.state.banking.demandOf('bank_tarim'), demandBefore - 10000);
    expect(topped.state.finance.balance(Accounts.creditCard), 0);
    expect(() => LedgerMath.assertBalanced(topped.state), returnsNormally);

    // Kredi kartıyla abonman: borç artar, limit düşer, nakit değişmez.
    final cashBefore = topped.state.finance.accounts[Accounts.cash]!;
    final abonman = MapCommands.buyAbonman(base: topped.state, content: content, cardId: credit.id);
    final usedCredit = abonman.state.banking.cards.firstWhere((c) => c.id == credit.id);
    expect(usedCredit.debtKurus, MapTravelMath.abonmanPriceKurus);
    expect(usedCredit.availableLimitKurus, credit.availableLimitKurus - MapTravelMath.abonmanPriceKurus);
    expect(abonman.state.worldMap.hasAbonmanOn(abonman.state.currentDayNumber), isTrue);
    expect(abonman.state.finance.accounts[Accounts.cash], cashBefore);
    expect(() => LedgerMath.assertBalanced(abonman.state), returnsNormally);

    // Bilinmeyen/dondurulmuş kart reddedilir.
    final frozen = CardCommands.toggleFreeze(base: state, content: content, cardId: debit.id).state;
    expect(
      () => MapCommands.topUpTransitCard(base: frozen, content: content, amountKurus: 5000, cardId: debit.id),
      throwsA(isA<GameException>()),
    );
    expect(
      () => MapCommands.topUpTransitCard(base: state, content: content, amountKurus: 5000, cardId: 'card_yok'),
      throwsA(isA<GameException>()),
    );
    // Limitin üstündeki harcama reddedilir.
    expect(
      () => MapCommands.buyAbonman(base: state.deepCopy()..banking.cards.firstWhere((c) => c.id == credit.id).availableLimitKurus = 10, content: content, cardId: credit.id),
      throwsA(isA<GameException>()),
    );
  });

  test('ev kirala veya satın al: ev atanır, kira/peşin bedel kasadan düşer, defter dengelenir', () {
    final base = fundedTestGame(content);
    final home = content.buildingsById['b_kadikoy_05']!;
    expect(home.kind, 'daire');
    expect(base.worldMap.homeBuildingId, isNull);
    final beforeCash = base.finance.accounts[Accounts.cash]!;
    final rented = MapCommands.rentHome(base: base, content: content, buildingId: home.id);
    expect(rented.state.worldMap.homeBuildingId, home.id);
    expect(rented.state.worldMap.owns(home.id), isFalse);
    expect(rented.state.finance.accounts[Accounts.cash], beforeCash - home.effectiveMonthlyRentKurus);
    expect(rented.state.finance.accounts[Accounts.rent], home.effectiveMonthlyRentKurus);
    expect(rented.message, contains('kiralandı'));
    expect(() => LedgerMath.assertBalanced(rented.state), returnsNormally);
    expect(
      () => MapCommands.rentHome(base: rented.state, content: content, buildingId: home.id),
      throwsA(isA<GameException>()),
    );
    // Dükkân ev olarak kiralanamaz.
    expect(
      () => MapCommands.rentHome(base: base, content: content, buildingId: 'prop_merkez'),
      throwsA(isA<GameException>()),
    );
    // Ev satın alınınca da ev olarak atanır.
    final rich = base.deepCopy();
    rich.finance.accounts[Accounts.cash] = 90000000;
    rich.finance.accounts[Accounts.capital] = -90000000;
    final boughtState = MapCommands.buyBuilding(base: rich, content: content, buildingId: 'b_kadikoy_01').state;
    expect(boughtState.worldMap.homeBuildingId, 'b_kadikoy_01');
    expect(boughtState.worldMap.owns('b_kadikoy_01'), isTrue);
    expect(() => LedgerMath.assertBalanced(boughtState), returnsNormally);
  });
}
