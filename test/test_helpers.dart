import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/domain/commands/bank_commands.dart';
import 'package:is_simulasyonu/domain/commands/contract_commands.dart';
import 'package:is_simulasyonu/data/content/npc_excel_parser.dart';
import 'package:is_simulasyonu/domain/commands/market_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/engine/daily_simulation.dart';
import 'package:is_simulasyonu/domain/engine/new_game_factory.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/entities/game_state.dart';
import 'package:is_simulasyonu/domain/realestate/property_market.dart';

List<NpcDef>? _testUniverseCache;

List<NpcDef> _loadTestUniverse() {
  final cached = _testUniverseCache;
  if (cached != null) return cached;
  final file = File('assets/data/npc_universe.xlsx');
  if (!file.existsSync()) return _testUniverseCache = const [];
  return _testUniverseCache = parseNpcUniverseXlsx(file.readAsBytesSync());
}

/// Testlerde gerçek JSON içerik dosyalarını doğrudan diskten okur.
GameContent loadTestContent() {
  Map<String, dynamic> read(String name) {
    final raw = File('assets/data/$name.json').readAsStringSync();
    return Map<String, dynamic>.from(jsonDecode(raw) as Map);
  }

  return GameContent.fromMaps(
    universeNpcs: _loadTestUniverse(),
    balance: read('balance'),
    categories: read('categories'),
    products: read('products'),
    brands: read('brands'),
    suppliers: read('suppliers'),
    offerGroups: read('supplier_offers'),
    segments: read('segments'),
    locations: read('locations'),
    properties: read('properties'),
    bakery: read('bakery'),
    competitors: read('competitors'),
    banks: read('banks'),
    events: read('events'),
    names: read('names'),
    newGame: read('new_game'),
    npcs: read('npcs'),
    stocks: read('stocks'),
    cars: read('cars'),
    jobs: read('jobs'),
    buildings: read('buildings'),
  );
}

GameState newTestGame(GameContent content, {int seed = 42}) =>
    NewGameFactory.create(content: content, seed: seed, legacyAllApps: true);

/// Eski senaryolar için 150.000 TL özkaynakla başlayan test oyunu.
/// Gerçek oyun sıfır sermayeyle başlar ([newTestGame]); sermaye gerektiren
/// kredi, mevduat ve sipariş testleri bu yardımcıyı kullanır.
GameState fundedTestGame(GameContent content, {int seed = 42}) {
  final state = newTestGame(content, seed: seed);
  state.finance.accounts[Accounts.cash] = 15000000;
  state.finance.accounts[Accounts.capital] = -15000000;
  return state;
}

/// Mevcut dükkânı satın almış (sahibi olan) test oyunu. Kira sözleşmesi
/// tamamlanmış, `asset.property` dolu ve kasa 150.000 TL'dir.
GameState ownedStoreGame(GameContent content, {int seed = 42}) {
  final base = fundedTestGame(content, seed: seed);
  final property = content.propertiesById[base.store.propertyId]!;
  final purchase = PropertyMarket.currentSalePrice(base, property);
  base.finance.accounts[Accounts.cash] = base.finance.accounts[Accounts.cash]! + purchase;
  base.finance.accounts[Accounts.capital] = base.finance.accounts[Accounts.capital]! - purchase;
  return ContractCommands.buyCurrentProperty(base: base, content: content).state;
}

/// Hazır stokla başlayan test oyunu (hızlı sipariş komutuyla).
GameState stockedTestGame(GameContent content, {int seed = 42}) {
  final start = fundedTestGame(content, seed: seed);
  return MarketCommands.quickOrder(base: start, content: content).state;
}

SimulationOutcome runDays(GameContent content, GameState start, int days) {
  var state = start;
  for (var i = 0; i < days; i++) {
    final out = DailySimulation.advance(base: state, content: content, newRevision: state.revision + 1);
    state = out.state;
  }
  return SimulationOutcome(state: state, journal: const []);
}

/// Testlerde stok tükenmesini önlemek için kapasiteyi ve stoğu büyütür.
GameState deepStockGame(GameContent content, GameState start, {int unitsPerProduct = 200}) {
  final state = start.deepCopy();
  state.store.capacityUnits = 100000;
  state.orders.clear();
  for (final p in content.products) {
    final ps = state.products[p.id]!;
    if (p.id == content.bakery.productId) {
      ps.stockUnits = unitsPerProduct;
      ps.totalCostKurus = content.bakery.unitPriceKurus * unitsPerProduct;
      continue;
    }
    final offer = content.offersByProduct[p.id]!.first;
    final unitCost = (offer.baseUnitPriceKurus * state.economy.supplierCostIndexMicros / 1000000).round();
    ps.stockUnits = unitsPerProduct;
    ps.totalCostKurus = unitCost * unitsPerProduct;
  }
  return state;
}

/// Belirli bir komutun başarılı olduğu durumu döndürür.
GameState takeLoanForTest(GameContent content, GameState state, {int amount = 3000000}) {
  final out = BankCommands.takeLoan(
    base: state,
    content: content,
    bankId: 'bank_tarim',
    amountKurus: amount,
    termMonths: 12,
  );
  return out.state;
}

String pretty(GameState s) => const JsonEncoder.withIndent('  ').convert(s.toJson());

/// Test için ev verir: [owned] true ise sahip olunan ev, değilse kiralık ev.
GameState giveHome(GameState state, {String buildingId = 'b_kadikoy_02', bool owned = true}) {
  state.worldMap.homeBuildingId = buildingId;
  if (owned && !state.worldMap.ownedBuildingIds.contains(buildingId)) {
    state.worldMap.ownedBuildingIds.add(buildingId);
  }
  return state;
}

/// Yeni oyun kimlik formunu doldurup gönderir (test yardımcısı).
Future<void> completeStartProfile(
  WidgetTester tester, {
  String firstName = 'Deniz',
  String lastName = 'Yılmaz',
  String birthDate = '15.03.1992',
}) async {
  await tester.enterText(find.byKey(const Key('start_first_name')), firstName);
  await tester.enterText(find.byKey(const Key('start_last_name')), lastName);
  await tester.enterText(find.byKey(const Key('start_birth_date')), birthDate);
  await tester.pumpAndSettle();
  final submit = find.byKey(const Key('start_submit'));
  await tester.ensureVisible(submit);
  await tester.pumpAndSettle();
  await tester.tap(submit);
  await tester.pumpAndSettle();
}
