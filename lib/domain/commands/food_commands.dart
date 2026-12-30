import '../../core/game_exception.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import 'card_commands.dart';
import 'command_outcome.dart';

class FoodMenuItem {
  const FoodMenuItem(this.id, this.name, this.priceKurus);
  final String id;
  final String name;
  final int priceKurus;
}

/// Restoran menüsü, market alışverişi ve yemek siparişi bekleme eylemi.
abstract final class FoodCommands {
  static const String payCash = 'cash';
  static const String payBankCard = 'bank_card';
  static const int foodWaitMinutes = 15;

  static const List<FoodMenuItem> foodMenu = [
    FoodMenuItem('cay', 'Çay', 2500),
    FoodMenuItem('kahve', 'Türk kahvesi', 6000),
    FoodMenuItem('simit', 'Simit', 2000),
    FoodMenuItem('sandvic', 'Sandviç', 8500),
    FoodMenuItem('pide', 'Pide', 12000),
    FoodMenuItem('baklava', 'Baklava', 9000),
  ];

  static const List<FoodMenuItem> groceryItems = [
    FoodMenuItem('sut', 'Süt', 4200),
    FoodMenuItem('ekmek', 'Ekmek', 1500),
    FoodMenuItem('yumurta', 'Yumurta', 9500),
    FoodMenuItem('makarna', 'Makarna', 2800),
    FoodMenuItem('su', 'Su', 1200),
  ];

  static int _poiSeed(String poiId) {
    var sum = 0;
    for (final unit in poiId.codeUnits) {
      sum += unit;
    }
    return sum;
  }

  /// Restorana göre dönerli 4 ürünlük menü (deterministik).
  static List<FoodMenuItem> menuForPoi(String poiId) {
    final start = _poiSeed(poiId) % foodMenu.length;
    return [for (var i = 0; i < 4; i++) foodMenu[(start + i) % foodMenu.length]];
  }

  static FoodMenuItem? itemById(List<FoodMenuItem> items, String itemId) {
    for (final item in items) {
      if (item.id == itemId) return item;
    }
    return null;
  }

  static CommandOutcome orderFood({
    required GameState base,
    required GameContent content,
    required String poiId,
    required String poiName,
    required String itemId,
    String paymentMethod = payCash,
    String? cardId,
  }) {
    if (base.time.isAction) throw const GameException('Zaten bir eylem sürüyor.');
    final item = itemById(foodMenu, itemId);
    if (item == null) throw const GameException('Menüde böyle bir ürün yok.');
    final (state, journal) = _charge(
      base: base,
      content: content,
      priceKurus: item.priceKurus,
      paymentMethod: paymentMethod,
      cardId: cardId,
      txKind: 'food_order',
      description: '$poiName: ${item.name}',
    );
    state.time.beginAction(
      id: 'food_wait:$poiId',
      label: 'Yemek hazırlanıyor',
      durationGameSeconds: foodWaitMinutes * 60,
    );
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: journal,
      message: '${item.name} siparişi verildi (${formatMoney(item.priceKurus, whole: true)}). ~$foodWaitMinutes dk içinde hazır olacak.',
    );
  }

  static CommandOutcome buyGrocery({
    required GameState base,
    required GameContent content,
    required String poiName,
    required String itemId,
    String paymentMethod = payCash,
    String? cardId,
  }) {
    final item = itemById(groceryItems, itemId);
    if (item == null) throw const GameException('Ürün bulunamadı.');
    final (state, journal) = _charge(
      base: base,
      content: content,
      priceKurus: item.priceKurus,
      paymentMethod: paymentMethod,
      cardId: cardId,
      txKind: 'grocery_purchase',
      description: '$poiName: ${item.name}',
    );
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: journal,
      message: '${item.name} alındı (${formatMoney(item.priceKurus, whole: true)}).',
    );
  }

  static (GameState, List<LedgerTx>) _charge({
    required GameState base,
    required GameContent content,
    required int priceKurus,
    required String paymentMethod,
    required String? cardId,
    required String txKind,
    required String description,
  }) {
    if (paymentMethod == payBankCard) {
      final active = base.banking.cards.where((c) => c.isActive).toList();
      final chosenId = cardId ?? (active.isEmpty ? null : active.first.id);
      if (chosenId == null) throw const GameException('Aktif banka kartın yok.');
      final out = CardCommands.spendWithCard(
        base: base,
        content: content,
        cardId: chosenId,
        amountKurus: priceKurus,
        description: description,
        debitAccount: Accounts.other,
      );
      return (out.state, out.journal);
    }
    final state = nextRevisionState(base);
    final ledger = LedgerWriter(
      state,
      txDay: state.currentDayNumber,
      maxRecentTransactions: content.balance.maxRecentTransactions,
    );
    if (!ledger.canAfford(priceKurus)) {
      throw GameException('Yeterli likit yok. Gereken: ${formatMoney(priceKurus, whole: true)}.');
    }
    ledger.post(txKind, description, (tx) {
      tx.debit(Accounts.other, priceKurus);
      tx.credit(Accounts.cash, priceKurus);
    });
    return (state, List.unmodifiable(ledger.journal));
  }
}
