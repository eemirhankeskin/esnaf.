import '../content/content_models.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../finance/ledger.dart';
import 'message_sink.dart';

/// Yerel fırın her sabah ekmek stoğunu hedef adede tamamlar.
/// Bedel fırına borç (diğer ödenecekler) olarak yazılır; ödeme gününde kasadan ödenir.
abstract final class BakeryEngine {
  static int run({
    required GameState state,
    required GameContent content,
    required int targetDay,
    required LedgerWriter ledger,
  }) {
    final bakery = content.bakery;
    final product = content.productsById[bakery.productId];
    final ps = state.products[bakery.productId];
    if (product == null || ps == null) return 0;

    final missing = bakery.dailyTargetStock - ps.stockUnits;
    if (missing <= 0) return 0;
    final room = state.store.capacityUnits - state.reservedCapacityUnits;
    final quantity = missing < room ? missing : room;
    if (quantity <= 0) return 0;

    final cost = quantity * bakery.unitPriceKurus;
    ps.stockUnits += quantity;
    ps.totalCostKurus += cost;
    ledger.post('bakery_delivery', '${bakery.name} günlük ekmek teslimatı ($quantity adet)', (tx) {
      tx.debit(Accounts.inventory, cost);
      tx.credit(Accounts.otherPayable, cost);
    });

    if (targetDay == 1) {
      pushMessage(
        state,
        maxInbox: content.balance.maxInbox,
        day: targetDay,
        category: 'tedarik',
        severity: 'info',
        title: '${bakery.name} ekmek getirmeye başladı',
        body: '${bakery.name} her sabah ekmek stoğunu ${bakery.dailyTargetStock} adede tamamlar. '
            '${product.name} artık tedarikçi siparişiyle değil, fırından günlük gelir.',
        target: 'market',
      );
    }
    return cost;
  }
}
