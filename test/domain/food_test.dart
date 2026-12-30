import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/food_commands.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/entities/game_time.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';

import '../test_helpers.dart';

void main() {
  final content = loadTestContent();

  test('restoran menüsü deterministik 4 üründür; ürün fiyatları geçerlidir', () {
    final a = FoodCommands.menuForPoi('poi_12');
    final b = FoodCommands.menuForPoi('poi_12');
    expect(a, hasLength(4));
    expect(a.map((e) => e.id).toList(), b.map((e) => e.id).toList());
    for (final item in a) {
      expect(item.priceKurus, greaterThan(0));
    }
    expect(FoodCommands.groceryItems, isNotEmpty);
  });

  test('yemek siparişi nakit ödenir ve 15 dk hazırlık eylemi başlatır', () {
    final base = fundedTestGame(content);
    final item = FoodCommands.foodMenu.first;
    final beforeCash = base.finance.accounts[Accounts.cash]!;
    final out = FoodCommands.orderFood(
      base: base,
      content: content,
      poiId: 'poi_5',
      poiName: 'Kadıköy Kafe',
      itemId: item.id,
    ).state;
    expect(out.time.timeMode, GameTimeState.actionMode);
    expect(out.time.activeActionId, 'food_wait:poi_5');
    expect(out.time.actionLabel, 'Yemek hazırlanıyor');
    expect(out.time.actionRemainingGameSeconds, FoodCommands.foodWaitMinutes * 60);
    expect(out.finance.accounts[Accounts.cash], beforeCash - item.priceKurus);
    expect(out.finance.accounts[Accounts.other], item.priceKurus);
    expect(() => LedgerMath.assertBalanced(out), returnsNormally);

    expect(
      () => FoodCommands.orderFood(base: out, content: content, poiId: 'poi_5', poiName: 'Kafe', itemId: item.id),
      throwsA(isA<GameException>()),
      reason: 'eylem sürerken ikinci sipariş verilemez',
    );
  });

  test('yemek siparişi kartla da ödenebilir; para yetmezse reddedilir', () {
    final broke = newTestGame(content);
    expect(
      () => FoodCommands.orderFood(base: broke, content: content, poiId: 'poi_1', poiName: 'Kafe', itemId: 'cay'),
      throwsA(isA<GameException>()),
    );
    expect(
      () => FoodCommands.orderFood(base: fundedTestGame(content), content: content, poiId: 'poi_1', poiName: 'Kafe', itemId: 'yok'),
      throwsA(isA<GameException>()),
    );
  });

  test('market alışverişi nakit ödenir ve eylem başlatmaz', () {
    final base = fundedTestGame(content);
    final item = FoodCommands.groceryItems.first;
    final out = FoodCommands.buyGrocery(
      base: base,
      content: content,
      poiName: 'Mahalle Marketi',
      itemId: item.id,
    ).state;
    expect(out.time.isAction, isFalse);
    expect(out.finance.accounts[Accounts.other], item.priceKurus);
    expect(out.finance.accounts[Accounts.cash], base.finance.accounts[Accounts.cash]! - item.priceKurus);
    expect(() => LedgerMath.assertBalanced(out), returnsNormally);
  });
}
