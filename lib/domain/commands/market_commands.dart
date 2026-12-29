import '../../core/game_exception.dart';
import '../../core/money.dart';
import '../content/content_models.dart';
import '../engine/market_math.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../entities/operations.dart';
import '../finance/ledger.dart';
import '../social/npc_events.dart';
import 'command_outcome.dart';

/// Fiyat, tedarik siparişi ve stok komutları.
abstract final class MarketCommands {
  static CommandOutcome setPrice({
    required GameState base,
    required GameContent content,
    required String productId,
    required int priceKurus,
  }) {
    final product = content.productsById[productId];
    if (product == null) throw const GameException('Ürün bulunamadı.');
    final b = content.balance;
    if (priceKurus < b.priceMinKurus || priceKurus > b.priceMaxKurus) {
      throw GameException(
        'Fiyat ${formatMoney(b.priceMinKurus, whole: true)} ile ${formatMoney(b.priceMaxKurus, whole: true)} arasında olmalı.',
      );
    }
    final state = nextRevisionState(base);
    state.products[productId]!.priceKurus = priceKurus;
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${product.name} fiyatı ${formatMoney(priceKurus)} olarak güncellendi.',
    );
  }

  static CommandOutcome placeOrder({
    required GameState base,
    required GameContent content,
    required String offerId,
    required int quantity,
  }) {
    final offer = content.offersById[offerId];
    if (offer == null) throw const GameException('Tedarikçi teklifi bulunamadı.');
    final b = content.balance;
    if (quantity < offer.minOrderQty) {
      throw GameException('Minimum sipariş miktarı ${offer.minOrderQty} adet.');
    }
    if (quantity > b.maxOrderQty) {
      throw GameException('Tek siparişte en fazla ${b.maxOrderQty} adet alınabilir.');
    }
    final state = nextRevisionState(base);
    final ledger = LedgerWriter(state, txDay: state.currentDayNumber, maxRecentTransactions: b.maxRecentTransactions);
    _createOrder(state, content, ledger, offer, quantity);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '${content.productName(offer.productId)} siparişi oluşturuldu.',
    );
  }

  /// Rafları hedef stok seviyesine (2 × minimum stok) çıkarmak için en ucuz tekliflerden sipariş verir.
  static CommandOutcome quickOrder({required GameState base, required GameContent content}) {
    final b = content.balance;
    final state = nextRevisionState(base);
    final ledger = LedgerWriter(state, txDay: state.currentDayNumber, maxRecentTransactions: b.maxRecentTransactions);

    var created = 0;
    var spent = 0;
    for (final product in content.products) {
      final ps = state.products[product.id]!;
      final incoming = state.orders.where((o) => o.productId == product.id).fold<int>(0, (a, o) => a + o.quantity);
      final target = ps.minStock * 2;
      final needed = target - (ps.stockUnits + incoming);
      if (needed <= 0) continue;

      final offers = content.offersByProduct[product.id];
      if (offers == null || offers.isEmpty) continue;
      // Hızlı sipariş önce teslim süresine, eşitlikte birim fiyata bakar.
      // Daha ucuz ama yavaş teklifler ürün kartından elle seçilebilir.
      final sortedOffers = [...offers]..sort((a, b) {
          final byLead = a.leadTimeDays.compareTo(b.leadTimeDays);
          return byLead != 0 ? byLead : a.baseUnitPriceKurus.compareTo(b.baseUnitPriceKurus);
        });
      final offer = sortedOffers.first;
      final quantity = needed > offer.minOrderQty ? needed : offer.minOrderQty;
      if (quantity > b.maxOrderQty) continue;
      if (state.reservedCapacityUnits + quantity > state.store.capacityUnits) continue;

      final price = MarketMath.offerPrice(state, offer);
      final total = price * quantity;
      if (!ledger.canAfford(total)) continue;

      _createOrder(state, content, ledger, offer, quantity);
      created++;
      spent += total;
    }

    if (created == 0) {
      throw const GameException('Uygun sipariş oluşturulamadı. Nakit, kapasite veya stok seviyeni kontrol et.');
    }
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: List.unmodifiable(ledger.journal),
      message: '$created ürün için sipariş oluşturuldu (${formatMoney(spent, whole: true)}).',
    );
  }

  static SupplierOrder _createOrder(
    GameState state,
    GameContent content,
    LedgerWriter ledger,
    SupplierOfferDef offer,
    int quantity,
  ) {
    final product = content.product(offer.productId);
    if (state.reservedCapacityUnits + quantity > state.store.capacityUnits) {
      throw const GameException('Depo kapasitesi yetersiz. Daha az sipariş verebilirsin.');
    }
    final unitPrice = MarketMath.offerPrice(state, offer);
    final total = unitPrice * quantity;
    if (!ledger.canAfford(total)) {
      throw GameException('Yeterli nakit yok. Gereken tutar: ${formatMoney(total, whole: true)}.');
    }

    final order = SupplierOrder(
      id: state.allocateId('ord'),
      supplierId: offer.supplierId,
      offerId: offer.id,
      productId: offer.productId,
      quantity: quantity,
      unitPriceKurus: unitPrice,
      totalCostKurus: total,
      orderedDay: state.day,
      arrivalDay: state.day + offer.leadTimeDays,
    );
    ledger.post('purchase_order', '${product.name} siparişi ($quantity adet, ${offer.supplierName})', (tx) {
      tx.debit(Accounts.goodsInTransit, total);
      tx.credit(Accounts.cash, total);
    }, relatedId: order.id);
    state.orders.add(order);
    NpcEvents.supplierOrdered(
      state: state,
      content: content,
      supplierId: offer.supplierId,
      productName: product.name,
      quantity: quantity,
    );
    return order;
  }
}
