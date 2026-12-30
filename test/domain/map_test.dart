import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/map_commands.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';
import 'package:is_simulasyonu/domain/map/map_travel.dart';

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
    expect(transitOut.state.finance.accounts[Accounts.other], taxi.costKurus + transit.costKurus);
    expect(transitOut.state.worldMap.lat, MapCommands.storeLat);
    expect(transitOut.state.worldMap.currentBuildingId, 'store');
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
}
